import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { z } from "zod";
import { ApiError, body, type Env } from "../core.js";
import type { SQL } from "../db.js";
import {
  blocked,
  blockedWithAnyMember,
  closed,
  digestToken,
  forbidden,
  hitRateLimit,
  inviteInactive,
  isMember,
  listCrews,
  loadCallerGrant,
  loadCrew,
  loadMemberGrants,
  loadPlanForViewer,
  lockCrew,
  lockPlan,
  lockUsers,
  lookupInvite,
  mintInviteToken,
  notFound,
  purgeMemberContributions,
  requireMember,
  requireOwner,
  shareCrew,
  validateIntervals,
  validatePlanStart,
  INVITE_TTL_MS,
  randomUUID,
} from "./store.js";
import {
  MAX_PHOTO_BASE64,
  loadDen,
  loadLorePhoto,
  removeLore,
  shareLore,
  voteCanon,
} from "./den.js";
import { hasFriendship, removeFriendship } from "../friends.js";
import { requireRoomToCreate, requireRoomToJoin } from "./limits.js";
import { coveringCount, displayedFreeCount, suggestSlots } from "./slots.js";
import { ID_RE, TIME_RE, toIso } from "./time.js";

const Id = z.string().regex(ID_RE);
const Time = z.string().regex(TIME_RE);
const IntervalSchema = z.strictObject({ start: Time, end: Time });
const Minutes = z.union([z.literal(30), z.literal(60), z.literal(90), z.literal(120)]);

const CreateCrewBody = z.strictObject({
  name: z.string(),
});
const EmptyBody = z.strictObject({});
const RedeemBody = z.strictObject({
  token: z.string().min(1).max(128),
});
const AvailabilityBody = z.strictObject({
  intervals: z.array(IntervalSchema).min(1).max(28),
});
const SuggestionsBody = z.strictObject({
  minutes: Minutes,
});
const OverlapBody = z.strictObject({
  cells: z.array(z.strictObject({ start: Time, end: Time })).min(1).max(168),
});
const CreatePlanBody = z.strictObject({
  start: Time,
  minutes: Minutes,
  options: z.array(z.string()).min(2).max(5),
});
const VoteBody = z.strictObject({
  optionId: Id,
});
const ConfirmBody = z.strictObject({
  optionId: Id,
  expectedFreeCount: z.number().int().min(0),
});
const RsvpBody = z.strictObject({
  status: z.enum(["going", "declined"]),
});
const ReportBody = z.strictObject({
  userId: Id,
  reason: z.string(),
});
const ShareLoreBody = z.strictObject({
  memoryId: Id,
  caption: z.string().max(500),
  photo: z.base64().min(1).max(MAX_PHOTO_BASE64),
});
const BlockBody = z.strictObject({
  userId: Id,
});

function requireId(value: string): string {
  if (!ID_RE.test(value)) notFound();
  return value;
}

function applyRateLimitHeader(c: { header: (name: string, value: string) => void }, error: unknown): void {
  if (error instanceof ApiError && (error.code === "rate_limited" || error.status === 429)) {
    const retryAfter = (error as ApiError & { retryAfter?: number }).retryAfter ?? 60;
    c.header("Retry-After", String(retryAfter));
  }
}

async function withRateLimit<T>(
  c: { header: (name: string, value: string) => void },
  fn: () => Promise<T>,
): Promise<T> {
  try {
    return await fn();
  } catch (error) {
    applyRateLimitHeader(c, error);
    throw error;
  }
}

function trimmedName(name: string): string {
  const trimmed = name.trim();
  if (trimmed.length < 1 || trimmed.length > 48) {
    throw new ApiError(422, "invalid", "Crew name must be 1 to 48 characters");
  }
  return trimmed;
}

function trimmedOptions(options: string[]): string[] {
  const labels = options.map((option) => option.trim());
  if (labels.some((label) => label.length < 1 || label.length > 100)) {
    throw new ApiError(422, "invalid", "Each option must be 1 to 100 characters");
  }
  if (new Set(labels).size !== labels.length) {
    throw new ApiError(422, "invalid", "Plan options must be distinct");
  }
  return labels;
}

/** Reporting and blocking reach crewmates, friends, and requests either way. */
async function canActOn(sql: SQL, userId: string, targetId: string): Promise<boolean> {
  return (await shareCrew(sql, userId, targetId)) || (await hasFriendship(sql, userId, targetId));
}

export const crewRoutes = new Hono<Env>();

crewRoutes.get("/crews", async (c) => {
  return c.json(await listCrews(c.var.db, c.var.userId, c.var.now));
});

crewRoutes.post("/crews", async (c) => {
  const input = await body(c, CreateCrewBody);
  const name = trimmedName(input.name);
  const crew = await c.var.db.tx(async (sql) => {
    const id = randomUUID();
    const now = c.var.now.toISOString();
    await lockUsers(sql, [c.var.userId]);
    await requireRoomToCreate(sql, c.var.userId, c.var.now);
    await sql.query(
      `INSERT INTO crews (id, name, owner_id, created_at) VALUES ($1, $2, $3, $4)`,
      [id, name, c.var.userId, now],
    );
    await sql.query(
      `INSERT INTO crew_members (crew_id, user_id, joined_at) VALUES ($1, $2, $3)`,
      [id, c.var.userId, now],
    );
    return loadCrew(sql, id, c.var.userId, c.var.now);
  });
  return c.json(crew);
});

crewRoutes.get("/crews/:id", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const crew = await loadCrew(c.var.db, crewId, c.var.userId, c.var.now);
  return c.json(crew);
});

crewRoutes.delete("/crews/:id/membership", async (c) => {
  const crewId = requireId(c.req.param("id"));
  await c.var.db.tx(async (sql) => {
    const crew = await lockCrew(sql, crewId);
    if (!(await isMember(sql, crewId, c.var.userId))) notFound("Crew not found");
    if (crew.ownerId === c.var.userId) {
      forbidden("The owner cannot leave the crew");
    }
    await purgeMemberContributions(sql, crewId, c.var.userId);
  });
  return c.json({ ok: true });
});

// The host can remove someone. It clears the same things as leaving.
crewRoutes.delete("/crews/:id/members/:userId", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const targetId = requireId(c.req.param("userId"));
  await c.var.db.tx(async (sql) => {
    await lockCrew(sql, crewId);
    await requireOwner(sql, crewId, c.var.userId);
    if (targetId === c.var.userId) forbidden("The owner cannot leave the crew");
    if (!(await isMember(sql, crewId, targetId))) notFound("Member not found");
    await purgeMemberContributions(sql, crewId, targetId);
  });
  return c.json({ ok: true });
});

crewRoutes.post("/crews/:id/invites", async (c) => {
  const crewId = requireId(c.req.param("id"));
  await body(c, EmptyBody);
  return withRateLimit(c, async () => {
    const invite = await c.var.db.tx(async (sql) => {
      await hitRateLimit(sql, c.var.userId, "invite_create", c.var.now);
      await lockCrew(sql, crewId);
      await requireOwner(sql, crewId, c.var.userId);
      const id = randomUUID();
      const token = mintInviteToken();
      const expiresAt = new Date(c.var.now.getTime() + INVITE_TTL_MS);
      await sql.query(
        `INSERT INTO crew_invites
           (id, crew_id, token_digest, expires_at, created_at)
         VALUES ($1, $2, $3, $4, $5)`,
        [id, crewId, digestToken(token), expiresAt.toISOString(), c.var.now.toISOString()],
      );
      return { id, token, expiresAt: expiresAt.toISOString() };
    });
    return c.json(invite);
  });
});

crewRoutes.delete("/crews/:id/invites/:inviteId", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const inviteId = requireId(c.req.param("inviteId"));
  await c.var.db.tx(async (sql) => {
    await lockCrew(sql, crewId);
    await requireOwner(sql, crewId, c.var.userId);
    const rows = await sql.query<{ id: string }>(
      `SELECT id AS id FROM crew_invites WHERE id = $1 AND crew_id = $2 FOR UPDATE`,
      [inviteId, crewId],
    );
    if (!rows[0]) notFound("Invite not found");
    await sql.query(
      `UPDATE crew_invites
       SET revoked_at = COALESCE(revoked_at, $3)
       WHERE id = $1 AND crew_id = $2`,
      [inviteId, crewId, c.var.now.toISOString()],
    );
  });
  return c.json({ ok: true });
});

crewRoutes.post("/invites/redeem", async (c) => {
  const input = await body(c, RedeemBody);
  return withRateLimit(c, async () => {
    const crew = await c.var.db.tx(async (sql) => {
      await hitRateLimit(sql, c.var.userId, "invite_redeem", c.var.now);
      await lockUsers(sql, [c.var.userId]);
      const digest = digestToken(input.token);
      const preview = await lookupInvite(sql, digest);
      if (!preview || inviteInactive(preview, c.var.now)) {
        throw new ApiError(410, "invite_invalid", "Invite is invalid");
      }
      await lockCrew(sql, preview.crewId);
      const invite = await lookupInvite(sql, digest);
      if (!invite || invite.crewId !== preview.crewId || inviteInactive(invite, c.var.now)) {
        throw new ApiError(410, "invite_invalid", "Invite is invalid");
      }
      if (await isMember(sql, invite.crewId, c.var.userId)) {
        throw new ApiError(409, "already_member", "Already a member of this crew");
      }
      if (await blockedWithAnyMember(sql, invite.crewId, c.var.userId)) blocked();
      await requireRoomToJoin(sql, invite.crewId, c.var.userId, c.var.now);
      const consumed = await sql.query<{ id: string }>(
        `UPDATE crew_invites
         SET consumed_at = $2, consumed_by = $3
         WHERE id = $1
           AND consumed_at IS NULL
           AND revoked_at IS NULL
           AND expires_at > $2
         RETURNING id AS id`,
        [invite.id, c.var.now.toISOString(), c.var.userId],
      );
      if (!consumed[0]) {
        throw new ApiError(410, "invite_invalid", "Invite is invalid");
      }
      await sql.query(
        `INSERT INTO crew_members (crew_id, user_id, joined_at) VALUES ($1, $2, $3)`,
        [invite.crewId, c.var.userId, c.var.now.toISOString()],
      );
      return loadCrew(sql, invite.crewId, c.var.userId, c.var.now);
    });
    return c.json(crew);
  });
});

crewRoutes.get("/crews/:id/availability", async (c) => {
  const crewId = requireId(c.req.param("id"));
  await requireMember(c.var.db, crewId, c.var.userId);
  const grant = await loadCallerGrant(c.var.db, crewId, c.var.userId, c.var.now);
  return c.json(grant);
});

crewRoutes.put("/crews/:id/availability", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const input = await body(c, AvailabilityBody);
  const grant = await c.var.db.tx(async (sql) => {
    await lockCrew(sql, crewId);
    await requireMember(sql, crewId, c.var.userId);
    const intervals = validateIntervals(input.intervals, c.var.now);
    const now = c.var.now.toISOString();
    await sql.query(
      `INSERT INTO availability_grants (crew_id, user_id, updated_at)
       VALUES ($1, $2, $3)
       ON CONFLICT (crew_id, user_id)
       DO UPDATE SET updated_at = EXCLUDED.updated_at`,
      [crewId, c.var.userId, now],
    );
    await sql.query(
      `DELETE FROM availability_intervals WHERE crew_id = $1 AND user_id = $2`,
      [crewId, c.var.userId],
    );
    for (const interval of intervals) {
      await sql.query(
        `INSERT INTO availability_intervals (crew_id, user_id, start_at, end_at)
         VALUES ($1, $2, $3, $4)`,
        [crewId, c.var.userId, interval.start, interval.end],
      );
    }
    return loadCallerGrant(sql, crewId, c.var.userId, c.var.now);
  });
  return c.json(grant);
});

crewRoutes.delete("/crews/:id/availability", async (c) => {
  const crewId = requireId(c.req.param("id"));
  await c.var.db.tx(async (sql) => {
    await lockCrew(sql, crewId);
    await requireMember(sql, crewId, c.var.userId);
    await sql.query(
      `DELETE FROM availability_grants WHERE crew_id = $1 AND user_id = $2`,
      [crewId, c.var.userId],
    );
  });
  return c.json({ ok: true });
});

// Counts for the "Find a time" grid. Same rule as suggestions: never names, and a
// count below two reads as zero so one person's hours aren't singled out.
crewRoutes.post("/crews/:id/availability/overlap", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const input = await body(c, OverlapBody);
  await requireMember(c.var.db, crewId, c.var.userId);
  const grants = await loadMemberGrants(c.var.db, crewId, c.var.now);
  return c.json({
    respondedCount: grants.filter((grant) => grant.intervals.length > 0).length,
    counts: input.cells.map((cell) => displayedFreeCount(coveringCount(grants, cell.start, cell.end))),
  });
});

crewRoutes.post("/crews/:id/availability/suggestions", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const input = await body(c, SuggestionsBody);
  await requireMember(c.var.db, crewId, c.var.userId);
  const grants = await loadMemberGrants(c.var.db, crewId, c.var.now);
  const members = await c.var.db.query<{ count: unknown }>(
    `SELECT COUNT(*)::int AS count FROM crew_members WHERE crew_id = $1`,
    [crewId],
  );
  const respondedCount = grants.filter((grant) => grant.intervals.length > 0).length;
  return c.json({
    memberCount: Number(members[0]?.count ?? 0),
    respondedCount,
    slots: suggestSlots(grants, input.minutes, c.var.now),
  });
});

crewRoutes.post("/crews/:id/plans", async (c) => {
  const crewId = requireId(c.req.param("id"));
  const input = await body(c, CreatePlanBody);
  const labels = trimmedOptions(input.options);
  const { start, end } = validatePlanStart(input.start, input.minutes, c.var.now);
  const plan = await c.var.db.tx(async (sql) => {
    await lockCrew(sql, crewId);
    await requireOwner(sql, crewId, c.var.userId);
    const planId = randomUUID();
    await sql.query(
      `INSERT INTO plans (id, crew_id, start_at, end_at, state, selected_option_id, created_at)
       VALUES ($1, $2, $3, $4, 'poll', NULL, $5)`,
      [planId, crewId, start.toISOString(), end.toISOString(), c.var.now.toISOString()],
    );
    for (const [position, label] of labels.entries()) {
      await sql.query(
        `INSERT INTO plan_options (id, plan_id, label, position) VALUES ($1, $2, $3, $4)`,
        [randomUUID(), planId, label, position],
      );
    }
    return loadPlanForViewer(sql, planId, c.var.userId, c.var.now);
  });
  return c.json(plan);
});

crewRoutes.put("/plans/:id/vote", async (c) => {
  const planId = requireId(c.req.param("id"));
  const input = await body(c, VoteBody);
  const plan = await c.var.db.tx(async (sql) => {
    const locked = await lockPlan(sql, planId);
    if (!(await isMember(sql, locked.crewId, c.var.userId))) notFound("Plan not found");
    if (locked.state !== "poll" || new Date(toIso(locked.start)).getTime() <= c.var.now.getTime()) {
      closed();
    }
    const option = await sql.query<{ id: string }>(
      `SELECT id AS id FROM plan_options WHERE id = $1 AND plan_id = $2`,
      [input.optionId, planId],
    );
    if (!option[0]) throw new ApiError(422, "invalid", "Option does not belong to this plan");
    await sql.query(
      `INSERT INTO plan_votes (plan_id, user_id, option_id)
       VALUES ($1, $2, $3)
       ON CONFLICT (plan_id, user_id)
       DO UPDATE SET option_id = EXCLUDED.option_id`,
      [planId, c.var.userId, input.optionId],
    );
    return loadPlanForViewer(sql, planId, c.var.userId, c.var.now);
  });
  return c.json(plan);
});

crewRoutes.post("/plans/:id/confirm", async (c) => {
  const planId = requireId(c.req.param("id"));
  const input = await body(c, ConfirmBody);
  const plan = await c.var.db.tx(async (sql) => {
    const locked = await lockPlan(sql, planId);
    if (!(await isMember(sql, locked.crewId, c.var.userId))) notFound("Plan not found");
    if (locked.ownerId !== c.var.userId) forbidden("Only the crew owner can confirm");
    if (locked.state === "confirmed") {
      if (locked.selectedOptionId === input.optionId) {
        return loadPlanForViewer(sql, planId, c.var.userId, c.var.now);
      }
      closed();
    }
    if (new Date(toIso(locked.start)).getTime() <= c.var.now.getTime()) closed();
    const option = await sql.query<{ id: string }>(
      `SELECT id AS id FROM plan_options WHERE id = $1 AND plan_id = $2`,
      [input.optionId, planId],
    );
    if (!option[0]) throw new ApiError(422, "invalid", "Option does not belong to this plan");
    const grants = await loadMemberGrants(sql, locked.crewId, c.var.now);
    const live = displayedFreeCount(
      coveringCount(grants, toIso(locked.start), toIso(locked.end)),
    );
    if (live !== input.expectedFreeCount) {
      throw new ApiError(409, "overlap_changed", "Availability overlap changed");
    }
    await sql.query(
      `UPDATE plans
       SET state = 'confirmed', selected_option_id = $2
       WHERE id = $1`,
      [planId, input.optionId],
    );
    return loadPlanForViewer(sql, planId, c.var.userId, c.var.now);
  });
  return c.json(plan);
});

crewRoutes.put("/plans/:id/rsvp", async (c) => {
  const planId = requireId(c.req.param("id"));
  const input = await body(c, RsvpBody);
  const plan = await c.var.db.tx(async (sql) => {
    const locked = await lockPlan(sql, planId);
    if (!(await isMember(sql, locked.crewId, c.var.userId))) notFound("Plan not found");
    if (locked.state !== "confirmed") closed("RSVP opens after confirmation");
    if (new Date(toIso(locked.start)).getTime() <= c.var.now.getTime()) closed();
    await sql.query(
      `INSERT INTO plan_rsvps (plan_id, user_id, status)
       VALUES ($1, $2, $3)
       ON CONFLICT (plan_id, user_id)
       DO UPDATE SET status = EXCLUDED.status`,
      [planId, c.var.userId, input.status],
    );
    return loadPlanForViewer(sql, planId, c.var.userId, c.var.now);
  });
  return c.json(plan);
});

crewRoutes.get("/crews/:id/den", async (c) => {
  const crewId = requireId(c.req.param("id"));
  return c.json(await loadDen(c.var.db, crewId, c.var.userId));
});

crewRoutes.post(
  "/crews/:id/den/lore",
  bodyLimit({
    maxSize: MAX_PHOTO_BASE64 + 4096,
    onError: () => {
      throw new ApiError(422, "invalid", "That photo is too large to share");
    },
  }),
  async (c) => {
    const crewId = requireId(c.req.param("id"));
    const input = await body(c, ShareLoreBody);
    return withRateLimit(c, async () =>
      c.json(
        await c.var.db.tx((sql) => shareLore(sql, crewId, c.var.userId, input, c.var.now)),
      ),
    );
  },
);

crewRoutes.put("/lore/:id/vote", async (c) => {
  const loreId = requireId(c.req.param("id"));
  await body(c, EmptyBody);
  return c.json(await c.var.db.tx((sql) => voteCanon(sql, loreId, c.var.userId, c.var.now)));
});

crewRoutes.delete("/lore/:id", async (c) => {
  const loreId = requireId(c.req.param("id"));
  return c.json(await c.var.db.tx((sql) => removeLore(sql, loreId, c.var.userId)));
});

crewRoutes.get("/lore/:id/photo", async (c) => {
  const loreId = requireId(c.req.param("id"));
  c.header("Cache-Control", "no-store");
  return c.json({ jpeg: await loadLorePhoto(c.var.db, loreId, c.var.userId) });
});

crewRoutes.post("/reports", async (c) => {
  const input = await body(c, ReportBody);
  const reason = input.reason.trim();
  if (reason.length < 1 || reason.length > 500) {
    throw new ApiError(422, "invalid", "Reason must be 1 to 500 characters");
  }
  if (input.userId === c.var.userId) {
    throw new ApiError(422, "invalid", "Cannot report yourself");
  }
  await c.var.db.tx(async (sql) => {
    if (!(await canActOn(sql, c.var.userId, input.userId))) {
      forbidden("You can't report this person");
    }
    await sql.query(
      `INSERT INTO reports (id, reporter_id, target_id, reason, created_at)
       VALUES ($1, $2, $3, $4, $5)`,
      [randomUUID(), c.var.userId, input.userId, reason, c.var.now.toISOString()],
    );
  });
  return c.json({ ok: true });
});

crewRoutes.post("/blocks", async (c) => {
  const input = await body(c, BlockBody);
  if (input.userId === c.var.userId) {
    throw new ApiError(422, "invalid", "Cannot block yourself");
  }
  await c.var.db.tx(async (sql) => {
    // Before the crew locks, so a request or join between these two can't slip past the block.
    await lockUsers(sql, [c.var.userId, input.userId]);
    const existing = await sql.query<{ ok: number }>(
      `SELECT 1::int AS ok FROM blocks WHERE blocker_id = $1 AND target_id = $2`,
      [c.var.userId, input.userId],
    );
    const repeat = existing.length > 0;
    if (!repeat && !(await canActOn(sql, c.var.userId, input.userId))) {
      forbidden("You can't block this person");
    }
    const shared = await sql.query<{ crewId: string; ownerId: string }>(
      `SELECT c.id AS "crewId", c.owner_id AS "ownerId"
       FROM crews c
       INNER JOIN crew_members a ON a.crew_id = c.id AND a.user_id = $1
       INNER JOIN crew_members b ON b.crew_id = c.id AND b.user_id = $2
       ORDER BY c.id ASC`,
      [c.var.userId, input.userId],
    );
    for (const row of shared) await lockCrew(sql, row.crewId);
    if (!repeat) {
      await sql.query(
        `INSERT INTO blocks (blocker_id, target_id, created_at)
         VALUES ($1, $2, $3)
         ON CONFLICT (blocker_id, target_id) DO NOTHING`,
        [c.var.userId, input.userId, c.var.now.toISOString()],
      );
    }
    await removeFriendship(sql, c.var.userId, input.userId);
    for (const row of shared) {
      if (row.ownerId === c.var.userId) {
        await purgeMemberContributions(sql, row.crewId, input.userId);
      } else {
        await purgeMemberContributions(sql, row.crewId, c.var.userId);
      }
    }
  });
  return c.json({ ok: true });
});
