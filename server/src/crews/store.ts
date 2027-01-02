import { createHash, randomBytes, randomUUID } from "node:crypto";
import { alienFromRow, type AlienColumns } from "../accounts.js";
import { ApiError, type Alien } from "../core.js";
import type { SQL } from "../db.js";
import { isPro } from "../billing.js";
import { crewSize, limitsFor, type CrewLimits } from "./limits.js";
import {
  INVITE_TTL_MS,
  RATE_LIMIT,
  RATE_WINDOW_MS,
  asInt,
  expireIntervals,
  horizonEnd,
  isQuarterHour,
  mergeIntervals,
  nextQuarter,
  parseTime,
  toIso,
  type Interval,
} from "./time.js";
import { coveringCount, displayedFreeCount, type MemberGrant } from "./slots.js";

export type Member = { id: string; handle: string; alien: Alien | null };
export type InviteInfo = { id: string; expiresAt: string };
export type PlanOption = { id: string; label: string; votes: number };
export type Plan = {
  id: string;
  crewId: string;
  start: string;
  end: string;
  state: "poll" | "confirmed";
  options: PlanOption[];
  myVoteId: string | null;
  selectedOptionId: string | null;
  myRsvp: string | null;
  goingCount: number;
  declinedCount: number;
  freeCount: number;
};
export type Crew = {
  id: string;
  name: string;
  ownerId: string;
  members: Member[];
  invites: InviteInfo[];
  plans: Plan[];
  pro: boolean;
  maxMembers: number;
};
export type Grant = { intervals: Interval[]; updatedAt: string | null };

type CrewRow = { id: string; name: string; ownerId: string };
type MemberRow = AlienColumns & { id: string; handle: string | null };
type InviteRow = { id: string; expiresAt: unknown };
type PlanRow = {
  id: string;
  crewId: string;
  start: unknown;
  end: unknown;
  state: string;
  selectedOptionId: string | null;
};
type OptionRow = { id: string; planId: string; label: string; position: number };
type VoteRow = { planId: string; userId: string; optionId: string };
type RsvpRow = { planId: string; userId: string; status: string };
type GrantRow = { userId: string; updatedAt: unknown };
type IntervalRow = { userId: string; start: unknown; end: unknown };
type InviteLookup = {
  id: string;
  crewId: string;
  expiresAt: unknown;
  revokedAt: unknown;
  consumedAt: unknown;
};

export function digestToken(token: string): string {
  return createHash("sha256").update(token).digest("hex");
}

export function mintInviteToken(): string {
  return randomBytes(32).toString("base64url");
}

export function notFound(message = "Not found"): never {
  throw new ApiError(404, "not_found", message);
}

export function forbidden(message = "Forbidden"): never {
  throw new ApiError(403, "forbidden", message);
}

export function blocked(): never {
  throw new ApiError(403, "blocked", "This action is blocked");
}

export function invalid(message: string): never {
  throw new ApiError(422, "invalid", message);
}

export function closed(message = "This plan is closed"): never {
  throw new ApiError(409, "closed", message);
}

export async function lockCrew(sql: SQL, crewId: string): Promise<CrewRow> {
  const rows = await sql.query<CrewRow>(
    `SELECT id AS id, name AS name, owner_id AS "ownerId"
     FROM crews WHERE id = $1 FOR UPDATE`,
    [crewId],
  );
  const crew = rows[0];
  if (!crew) notFound("Crew not found");
  return crew;
}

/**
 * Lock order: rate limit, then users (by id), then crews. It holds a person's limits still while
 * they are checked. NO KEY UPDATE leaves the foreign key checks of other writes free to run.
 */
export async function lockUsers(sql: SQL, userIds: string[]): Promise<void> {
  await sql.query(
    `SELECT id FROM users WHERE id = ANY($1::uuid[]) ORDER BY id ASC FOR NO KEY UPDATE`,
    [userIds],
  );
}

export async function requireMember(
  sql: SQL,
  crewId: string,
  userId: string,
): Promise<CrewRow> {
  const rows = await sql.query<CrewRow>(
    `SELECT c.id AS id, c.name AS name, c.owner_id AS "ownerId"
     FROM crews c
     INNER JOIN crew_members m ON m.crew_id = c.id
     WHERE c.id = $1 AND m.user_id = $2`,
    [crewId, userId],
  );
  const crew = rows[0];
  if (!crew) notFound("Crew not found");
  return crew;
}

export async function requireOwner(
  sql: SQL,
  crewId: string,
  userId: string,
): Promise<CrewRow> {
  const crew = await requireMember(sql, crewId, userId);
  if (crew.ownerId !== userId) forbidden("Only the crew owner can do that");
  return crew;
}

export async function isMember(
  sql: SQL,
  crewId: string,
  userId: string,
): Promise<boolean> {
  const rows = await sql.query<{ ok: number }>(
    `SELECT 1::int AS ok FROM crew_members WHERE crew_id = $1 AND user_id = $2`,
    [crewId, userId],
  );
  return rows.length > 0;
}

export async function eitherWayBlock(
  sql: SQL,
  a: string,
  b: string,
): Promise<boolean> {
  const rows = await sql.query<{ ok: number }>(
    `SELECT 1::int AS ok FROM blocks
     WHERE (blocker_id = $1 AND target_id = $2)
        OR (blocker_id = $2 AND target_id = $1)
     LIMIT 1`,
    [a, b],
  );
  return rows.length > 0;
}

export async function blockedWithAnyMember(
  sql: SQL,
  crewId: string,
  userId: string,
): Promise<boolean> {
  const rows = await sql.query<{ ok: number }>(
    `SELECT 1::int AS ok
     FROM crew_members m
     INNER JOIN blocks b
       ON (b.blocker_id = m.user_id AND b.target_id = $2)
       OR (b.blocker_id = $2 AND b.target_id = m.user_id)
     WHERE m.crew_id = $1
     LIMIT 1`,
    [crewId, userId],
  );
  return rows.length > 0;
}

export async function shareCrew(
  sql: SQL,
  a: string,
  b: string,
): Promise<boolean> {
  const rows = await sql.query<{ ok: number }>(
    `SELECT 1::int AS ok
     FROM crew_members x
     INNER JOIN crew_members y ON y.crew_id = x.crew_id
     WHERE x.user_id = $1 AND y.user_id = $2
     LIMIT 1`,
    [a, b],
  );
  return rows.length > 0;
}

export async function hitRateLimit(
  sql: SQL,
  userId: string,
  bucket: string,
  now: Date,
  limit = RATE_LIMIT,
): Promise<void> {
  const nowIso = now.toISOString();
  const rows = await sql.query<{ windowStart: unknown; hitCount: unknown }>(
    `SELECT window_start AS "windowStart", hit_count AS "hitCount"
     FROM crew_rate_limits
     WHERE user_id = $1 AND bucket = $2
     FOR UPDATE`,
    [userId, bucket],
  );
  const existing = rows[0];
  if (!existing) {
    await sql.query(
      `INSERT INTO crew_rate_limits (user_id, bucket, window_start, hit_count)
       VALUES ($1, $2, $3, 1)
       ON CONFLICT (user_id, bucket) DO UPDATE
         SET hit_count = crew_rate_limits.hit_count + 1`,
      [userId, bucket, nowIso],
    );
    return;
  }
  const windowStart = new Date(toIso(existing.windowStart));
  const elapsed = now.getTime() - windowStart.getTime();
  if (elapsed >= RATE_WINDOW_MS) {
    await sql.query(
      `UPDATE crew_rate_limits
       SET window_start = $3, hit_count = 1
       WHERE user_id = $1 AND bucket = $2`,
      [userId, bucket, nowIso],
    );
    return;
  }
  const hits = asInt(existing.hitCount);
  if (hits >= limit) {
    const retryAfter = Math.max(1, Math.ceil((RATE_WINDOW_MS - elapsed) / 1000));
    const error = new ApiError(429, "rate_limited", "Too many requests") as ApiError & {
      retryAfter: number;
    };
    error.retryAfter = retryAfter;
    throw error;
  }
  await sql.query(
    `UPDATE crew_rate_limits
     SET hit_count = hit_count + 1
     WHERE user_id = $1 AND bucket = $2`,
    [userId, bucket],
  );
}

export async function purgeMemberContributions(
  sql: SQL,
  crewId: string,
  userId: string,
): Promise<void> {
  await sql.query(
    `DELETE FROM availability_grants WHERE crew_id = $1 AND user_id = $2`,
    [crewId, userId],
  );
  await sql.query(
    `DELETE FROM plan_votes
     WHERE user_id = $2
       AND plan_id IN (SELECT id FROM plans WHERE crew_id = $1)`,
    [crewId, userId],
  );
  await sql.query(
    `DELETE FROM plan_rsvps
     WHERE user_id = $2
       AND plan_id IN (SELECT id FROM plans WHERE crew_id = $1)`,
    [crewId, userId],
  );
  await sql.query(
    `DELETE FROM den_votes
     WHERE user_id = $2
       AND lore_id IN (SELECT id FROM den_lore WHERE crew_id = $1)`,
    [crewId, userId],
  );
  // Photos cascade with their lore, so leaving a crew takes your pictures with you.
  await sql.query(
    `DELETE FROM den_lore WHERE crew_id = $1 AND user_id = $2`,
    [crewId, userId],
  );
  await sql.query(
    `DELETE FROM crew_members WHERE crew_id = $1 AND user_id = $2`,
    [crewId, userId],
  );
}

/** The members, and whether any of them makes this a Pro crew. */
async function loadMembers(
  sql: SQL,
  crewId: string,
  now: Date,
): Promise<{ members: Member[]; pro: boolean }> {
  const rows = await sql.query<MemberRow & { pro: boolean | null }>(
    `SELECT u.id AS id, u.handle AS handle, u.alien_kind AS "alienKind",
            u.alien_coat AS "alienCoat", u.alien_name AS "alienName",
            p.active_until > $2 AS pro
     FROM crew_members m
     INNER JOIN users u ON u.id = m.user_id
     LEFT JOIN pro_status p ON p.user_id = m.user_id
     WHERE m.crew_id = $1
     ORDER BY u.id ASC`,
    [crewId, now.toISOString()],
  );
  return {
    members: rows.map((row) => ({ id: row.id, handle: row.handle ?? "", alien: alienFromRow(row) })),
    pro: rows.some((row) => row.pro === true),
  };
}

async function loadInvites(
  sql: SQL,
  crewId: string,
  owner: boolean,
  now: Date,
): Promise<InviteInfo[]> {
  if (!owner) return [];
  const rows = await sql.query<InviteRow>(
    `SELECT id AS id, expires_at AS "expiresAt"
     FROM crew_invites
     WHERE crew_id = $1
       AND revoked_at IS NULL
       AND consumed_at IS NULL
       AND expires_at > $2
     ORDER BY id ASC`,
    [crewId, now.toISOString()],
  );
  return rows.map((row) => ({ id: row.id, expiresAt: toIso(row.expiresAt) }));
}

export async function loadMemberGrants(
  sql: SQL,
  crewId: string,
  now: Date,
): Promise<MemberGrant[]> {
  const members = await sql.query<{ userId: string }>(
    `SELECT user_id AS "userId" FROM crew_members WHERE crew_id = $1`,
    [crewId],
  );
  const grants = await sql.query<GrantRow>(
    `SELECT user_id AS "userId", updated_at AS "updatedAt"
     FROM availability_grants WHERE crew_id = $1`,
    [crewId],
  );
  const intervals = await sql.query<IntervalRow>(
    `SELECT user_id AS "userId", start_at AS start, end_at AS end
     FROM availability_intervals
     WHERE crew_id = $1
     ORDER BY user_id ASC, start_at ASC, end_at ASC`,
    [crewId],
  );
  const byUser = new Map<string, Interval[]>();
  for (const row of intervals) {
    const list = byUser.get(row.userId) ?? [];
    list.push({ start: toIso(row.start), end: toIso(row.end) });
    byUser.set(row.userId, list);
  }
  const grantUsers = new Set(grants.map((row) => row.userId));
  return members.map((member) => ({
    userId: member.userId,
    intervals: grantUsers.has(member.userId)
      ? expireIntervals(byUser.get(member.userId) ?? [], now)
      : [],
  }));
}

export async function loadCallerGrant(
  sql: SQL,
  crewId: string,
  userId: string,
  now: Date,
): Promise<Grant> {
  const grants = await sql.query<GrantRow>(
    `SELECT user_id AS "userId", updated_at AS "updatedAt"
     FROM availability_grants
     WHERE crew_id = $1 AND user_id = $2`,
    [crewId, userId],
  );
  const grant = grants[0];
  if (!grant) return { intervals: [], updatedAt: null };
  const rows = await sql.query<IntervalRow>(
    `SELECT user_id AS "userId", start_at AS start, end_at AS end
     FROM availability_intervals
     WHERE crew_id = $1 AND user_id = $2
     ORDER BY start_at ASC, end_at ASC`,
    [crewId, userId],
  );
  return {
    intervals: expireIntervals(
      rows.map((row) => ({ start: toIso(row.start), end: toIso(row.end) })),
      now,
    ),
    updatedAt: toIso(grant.updatedAt),
  };
}

async function loadPlans(
  sql: SQL,
  crewId: string,
  viewerId: string,
  now: Date,
): Promise<Plan[]> {
  const planRows = await sql.query<PlanRow>(
    `SELECT id AS id, crew_id AS "crewId", start_at AS start, end_at AS end,
            state AS state, selected_option_id AS "selectedOptionId"
     FROM plans
     WHERE crew_id = $1
     ORDER BY start_at ASC, id ASC`,
    [crewId],
  );
  if (planRows.length === 0) return [];
  const options = await sql.query<OptionRow>(
    `SELECT o.id AS id, o.plan_id AS "planId", o.label AS label, o.position AS position
     FROM plan_options o
     INNER JOIN plans p ON p.id = o.plan_id
     WHERE p.crew_id = $1
     ORDER BY o.plan_id ASC, o.position ASC`,
    [crewId],
  );
  const votes = await sql.query<VoteRow>(
    `SELECT v.plan_id AS "planId", v.user_id AS "userId", v.option_id AS "optionId"
     FROM plan_votes v
     INNER JOIN plans p ON p.id = v.plan_id
     WHERE p.crew_id = $1`,
    [crewId],
  );
  const rsvps = await sql.query<RsvpRow>(
    `SELECT r.plan_id AS "planId", r.user_id AS "userId", r.status AS status
     FROM plan_rsvps r
     INNER JOIN plans p ON p.id = r.plan_id
     WHERE p.crew_id = $1`,
    [crewId],
  );
  const grants = await loadMemberGrants(sql, crewId, now);
  return planRows.map((plan) =>
    assemblePlan(plan, options, votes, rsvps, grants, viewerId),
  );
}

function assemblePlan(
  plan: PlanRow,
  options: OptionRow[],
  votes: VoteRow[],
  rsvps: RsvpRow[],
  grants: MemberGrant[],
  viewerId: string,
): Plan {
  const start = toIso(plan.start);
  const end = toIso(plan.end);
  const planOptions = options
    .filter((option) => option.planId === plan.id)
    .sort((a, b) => a.position - b.position)
    .map((option) => ({
      id: option.id,
      label: option.label,
      votes: votes.filter((vote) => vote.planId === plan.id && vote.optionId === option.id)
        .length,
    }));
  const myVote = votes.find((vote) => vote.planId === plan.id && vote.userId === viewerId);
  const myRsvp = rsvps.find((row) => row.planId === plan.id && row.userId === viewerId);
  const goingCount = rsvps.filter((row) => row.planId === plan.id && row.status === "going").length;
  const declinedCount = rsvps.filter(
    (row) => row.planId === plan.id && row.status === "declined",
  ).length;
  return {
    id: plan.id,
    crewId: plan.crewId,
    start,
    end,
    state: plan.state === "confirmed" ? "confirmed" : "poll",
    options: planOptions,
    myVoteId: myVote?.optionId ?? null,
    selectedOptionId: plan.selectedOptionId,
    myRsvp: myRsvp?.status ?? null,
    goingCount,
    declinedCount,
    freeCount: displayedFreeCount(coveringCount(grants, start, end)),
  };
}

export async function loadPlanForViewer(
  sql: SQL,
  planId: string,
  viewerId: string,
  now: Date,
): Promise<Plan> {
  const rows = await sql.query<PlanRow>(
    `SELECT p.id AS id, p.crew_id AS "crewId", p.start_at AS start, p.end_at AS end,
            p.state AS state, p.selected_option_id AS "selectedOptionId"
     FROM plans p
     INNER JOIN crew_members m ON m.crew_id = p.crew_id
     WHERE p.id = $1 AND m.user_id = $2`,
    [planId, viewerId],
  );
  const plan = rows[0];
  if (!plan) notFound("Plan not found");
  const loaded = await loadPlans(sql, plan.crewId, viewerId, now);
  const match = loaded.find((item) => item.id === planId);
  if (!match) notFound("Plan not found");
  return match;
}

export async function loadCrew(
  sql: SQL,
  crewId: string,
  viewerId: string,
  now: Date,
): Promise<Crew> {
  const crew = await requireMember(sql, crewId, viewerId);
  const { members, pro } = await loadMembers(sql, crewId, now);
  return {
    id: crew.id,
    name: crew.name,
    ownerId: crew.ownerId,
    members,
    invites: await loadInvites(sql, crewId, crew.ownerId === viewerId, now),
    plans: await loadPlans(sql, crewId, viewerId, now),
    pro,
    maxMembers: crewSize(pro),
  };
}

export async function listCrews(
  sql: SQL,
  viewerId: string,
  now: Date,
): Promise<{ crews: Crew[]; limits: CrewLimits }> {
  const rows = await sql.query<{ id: string }>(
    `SELECT c.id AS id
     FROM crews c
     INNER JOIN crew_members m ON m.crew_id = c.id
     WHERE m.user_id = $1
     ORDER BY c.id ASC`,
    [viewerId],
  );
  const crews: Crew[] = [];
  for (const row of rows) crews.push(await loadCrew(sql, row.id, viewerId, now));
  return { crews, limits: limitsFor(await isPro(sql, viewerId, now), crews) };
}

export function validateIntervals(raw: Interval[], now: Date): Interval[] {
  if (raw.length < 1 || raw.length > 28) {
    invalid("Provide between 1 and 28 intervals");
  }
  const floor = nextQuarter(now);
  const cap = horizonEnd(now);
  const parsed: Interval[] = [];
  for (const interval of raw) {
    const start = parseTime(interval.start);
    const end = parseTime(interval.end);
    if (!start || !end) invalid("Intervals must use UTC timestamps");
    if (!isQuarterHour(start) || !isQuarterHour(end)) {
      invalid("Intervals must fall on UTC quarter hours");
    }
    if (end.getTime() <= start.getTime()) invalid("Intervals must be positive");
    if (start.getTime() < floor.getTime() || end.getTime() > cap.getTime()) {
      invalid("Intervals must sit inside the planning horizon");
    }
    parsed.push({ start: start.toISOString(), end: end.toISOString() });
  }
  return mergeIntervals(parsed);
}

export function validatePlanStart(startRaw: string, minutes: number, now: Date): {
  start: Date;
  end: Date;
} {
  const start = parseTime(startRaw);
  if (!start) invalid("Plan start must be a UTC timestamp");
  if (!isQuarterHour(start)) invalid("Plan start must fall on a UTC quarter hour");
  const floor = nextQuarter(now);
  const cap = horizonEnd(now);
  const end = new Date(start.getTime() + minutes * 60 * 1000);
  if (start.getTime() < floor.getTime() || end.getTime() > cap.getTime()) {
    invalid("Plan start must sit inside the planning horizon");
  }
  return { start, end };
}

export async function lockPlan(
  sql: SQL,
  planId: string,
): Promise<PlanRow & { ownerId: string }> {
  const rows = await sql.query<PlanRow & { ownerId: string }>(
    `SELECT p.id AS id, p.crew_id AS "crewId", p.start_at AS start, p.end_at AS end,
            p.state AS state, p.selected_option_id AS "selectedOptionId",
            c.owner_id AS "ownerId"
     FROM plans p
     INNER JOIN crews c ON c.id = p.crew_id
     WHERE p.id = $1
     FOR UPDATE OF p`,
    [planId],
  );
  const plan = rows[0];
  if (!plan) notFound("Plan not found");
  return plan;
}

export async function lookupInvite(
  sql: SQL,
  digest: string,
): Promise<InviteLookup | null> {
  const rows = await sql.query<InviteLookup>(
    `SELECT id AS id, crew_id AS "crewId", expires_at AS "expiresAt",
            revoked_at AS "revokedAt", consumed_at AS "consumedAt"
     FROM crew_invites
     WHERE token_digest = $1`,
    [digest],
  );
  return rows[0] ?? null;
}

export function inviteInactive(invite: InviteLookup, now: Date): boolean {
  return (
    invite.revokedAt != null ||
    invite.consumedAt != null ||
    new Date(toIso(invite.expiresAt)).getTime() <= now.getTime()
  );
}

export { randomUUID, INVITE_TTL_MS };
