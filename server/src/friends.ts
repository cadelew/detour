import { Hono, type Context } from "hono";
import { z } from "zod";
import { alienFromRow, type AlienColumns } from "./accounts.js";
import { ApiError, body, type Alien, type Env } from "./core.js";
import { hitRateLimit, lockUsers, shareCrew } from "./crews/store.js";
import { ID_RE } from "./crews/time.js";
import type { SQL } from "./db.js";
import { sumXp } from "./quests/catalog.js";
import { asInt } from "./quests/rows.js";
import { friendStreak, peekStreaks, summarize, type FriendStreak } from "./quests/streak.js";
import { toIso } from "./quests/time.js";

export const MAX_PENDING_REQUESTS = 50;
const SEARCH_RESULTS = 10;
const SEARCHES_PER_MINUTE = 30;
const REQUESTS_PER_MINUTE = 10;

const RequestBody = z.strictObject({ userId: z.string().regex(ID_RE) });

export type Person = {
  id: string;
  handle: string;
  alien: Alien | null;
  relation: "none" | "incoming" | "outgoing" | "friend";
  crewIds: string[];
  /** Only between friends. */
  friendStreak: FriendStreak | null;
};

/** Who is asking, and when it is for them. */
type Viewer = { id: string; now: Date; zone: string | null };

/** Someone who can be found by username: a finished profile and a name they picked. */
const SEARCHABLE = `u.handle IS NOT NULL AND u.handle NOT LIKE 'guest\\_%'
  AND u.interests IS NOT NULL AND u.origin IS NOT NULL AND u.minutes IS NOT NULL
  AND u.budget_cents IS NOT NULL AND u.radius_m IS NOT NULL AND u.step_free IS NOT NULL`;

/** True for user `u` when there is no block either way with $1. */
const UNBLOCKED = `NOT EXISTS (
  SELECT 1 FROM blocks b
  WHERE (b.blocker_id = $1 AND b.target_id = u.id) OR (b.blocker_id = u.id AND b.target_id = $1)
)`;

type Friendship = { otherId: string; requesterId: string; acceptedAt: unknown };

/** My friendship rows in any state, newest first. */
async function friendships(sql: SQL, userId: string): Promise<Friendship[]> {
  return sql.query<Friendship>(
    `SELECT CASE WHEN user_a = $1 THEN user_b ELSE user_a END AS "otherId",
            requester_id AS "requesterId", accepted_at AS "acceptedAt"
     FROM friendships
     WHERE user_a = $1 OR user_b = $1
     ORDER BY created_at DESC, user_a ASC, user_b ASC`,
    [userId],
  );
}

export async function hasFriendship(sql: SQL, a: string, b: string): Promise<boolean> {
  const rows = await sql.query(
    `SELECT 1 AS ok FROM friendships
     WHERE user_a = LEAST($1::uuid, $2::uuid) AND user_b = GREATEST($1::uuid, $2::uuid)`,
    [a, b],
  );
  return rows.length > 0;
}

export async function removeFriendship(sql: SQL, a: string, b: string): Promise<void> {
  await sql.query(
    `DELETE FROM friendships
     WHERE user_a = LEAST($1::uuid, $2::uuid) AND user_b = GREATEST($1::uuid, $2::uuid)`,
    [a, b],
  );
}

/** The crews I share with each crewmate. */
async function sharedCrews(sql: SQL, userId: string): Promise<Map<string, string[]>> {
  const rows = await sql.query<{ userId: string; crewId: string }>(
    `SELECT theirs.user_id AS "userId", theirs.crew_id AS "crewId"
     FROM crew_members mine
     INNER JOIN crew_members theirs ON theirs.crew_id = mine.crew_id AND theirs.user_id <> $1
     WHERE mine.user_id = $1
     ORDER BY theirs.crew_id ASC`,
    [userId],
  );
  const shared = new Map<string, string[]>();
  for (const row of rows) shared.set(row.userId, [...(shared.get(row.userId) ?? []), row.crewId]);
  return shared;
}

/** People as the viewer sees them. Anyone blocked either way is left out. */
async function loadPeople(
  sql: SQL,
  viewer: Viewer,
  ids: string[],
  rows: Friendship[],
  shared: Map<string, string[]>,
): Promise<Map<string, Person>> {
  if (ids.length === 0) return new Map();
  const users = await sql.query<AlienColumns & { id: string; handle: string | null }>(
    `SELECT u.id AS id, u.handle AS handle, u.alien_kind AS "alienKind",
            u.alien_coat AS "alienCoat", u.alien_name AS "alienName"
     FROM users u
     WHERE u.id = ANY($2::uuid[]) AND ${UNBLOCKED}`,
    [viewer.id, ids],
  );
  const byOther = new Map(rows.map((row) => [row.otherId, row]));
  const friendIds = users.map((user) => user.id).filter((id) => byOther.get(id)?.acceptedAt != null);
  const streaks =
    friendIds.length > 0 ? await peekStreaks(sql, [viewer.id, ...friendIds], viewer.now, viewer) : new Map();
  const mine = streaks.get(viewer.id);
  return new Map(
    users.map((user) => {
      const row = byOther.get(user.id);
      const relation = !row
        ? "none"
        : row.acceptedAt != null
          ? "friend"
          : row.requesterId === viewer.id
            ? "outgoing"
            : "incoming";
      return [
        user.id,
        {
          id: user.id,
          handle: user.handle ?? "",
          alien: alienFromRow(user),
          relation,
          crewIds: shared.get(user.id) ?? [],
          friendStreak:
            mine && row?.acceptedAt != null
              ? friendStreak(mine, streaks.get(user.id)!, new Date(toIso(row.acceptedAt)))
              : null,
        },
      ];
    }),
  );
}

function present(ids: string[], people: Map<string, Person>): Person[] {
  return ids.flatMap((id) => people.get(id) ?? []);
}

async function requestFriend(sql: SQL, viewer: Viewer, targetId: string): Promise<Person> {
  const { id: userId, now } = viewer;
  // Serializes with blocking this person, and with my other requests for the pending cap.
  await lockUsers(sql, [userId, targetId]);
  const existing = await hasFriendship(sql, userId, targetId);
  // A hidden account answers like a missing one unless we already know each other.
  const found = await sql.query(
    `SELECT 1 AS ok FROM users u WHERE u.id = $2 AND ${UNBLOCKED} AND ($3 OR (${SEARCHABLE}))`,
    [userId, targetId, existing || (await shareCrew(sql, userId, targetId))],
  );
  if (found.length === 0) throw new ApiError(404, "not_found", "Person not found");

  if (!existing) {
    const pending = await sql.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM friendships WHERE requester_id = $1 AND accepted_at IS NULL`,
      [userId],
    );
    if (pending[0]!.count >= MAX_PENDING_REQUESTS) {
      throw new ApiError(409, "too_many_requests_pending", "Too many requests are waiting for an answer");
    }
  }
  // One statement, so requests crossing in flight end as one friendship.
  await sql.query(
    `INSERT INTO friendships (user_a, user_b, requester_id, created_at)
     VALUES (LEAST($1::uuid, $2::uuid), GREATEST($1::uuid, $2::uuid), $1::uuid, $3)
     ON CONFLICT (user_a, user_b) DO UPDATE SET accepted_at = EXCLUDED.created_at
       WHERE friendships.accepted_at IS NULL AND friendships.requester_id <> EXCLUDED.requester_id`,
    [userId, targetId, now.toISOString()],
  );
  const people = await loadPeople(
    sql,
    viewer,
    [targetId],
    await friendships(sql, userId),
    await sharedCrews(sql, userId),
  );
  return people.get(targetId)!;
}

type Profile = Person & {
  joinedAt: string;
  friendsSince: string | null;
  xp: number;
  quests: number;
  streak: { current: number; longest: number; doneToday: boolean };
};

/** A friend or crewmate up close. Anyone else answers like a missing account. */
async function loadProfile(sql: SQL, viewer: Viewer, targetId: string): Promise<Profile> {
  const rows = (await friendships(sql, viewer.id)).filter((row) => row.otherId === targetId);
  const person = (await loadPeople(sql, viewer, [targetId], rows, await sharedCrews(sql, viewer.id))).get(targetId);
  if (!person || (person.relation !== "friend" && person.crewIds.length === 0)) {
    throw new ApiError(404, "not_found", "Person not found");
  }
  const facts = await sql.query<{ joinedAt: unknown; quests: number }>(
    `SELECT u.created_at AS "joinedAt",
            (SELECT COUNT(*)::int FROM quest_completions WHERE user_id = u.id) AS "quests"
     FROM users u WHERE u.id = $1`,
    [targetId],
  );
  const { days, today } = (await peekStreaks(sql, [targetId], viewer.now, viewer)).get(targetId)!;
  return {
    ...person,
    joinedAt: toIso(facts[0]!.joinedAt),
    friendsSince: person.relation === "friend" ? toIso(rows[0]!.acceptedAt) : null,
    xp: await sumXp(sql, targetId),
    quests: asInt(facts[0]!.quests),
    streak: summarize(days, today),
  };
}

function viewerOf(c: Context<Env>): Viewer {
  return { id: c.var.userId, now: c.var.now, zone: c.req.header("x-detour-timezone") ?? null };
}

export const friendRoutes = new Hono<Env>();

friendRoutes.get("/friends", async (c) => {
  const { db, userId } = c.var;
  const rows = await friendships(db, userId);
  const shared = await sharedCrews(db, userId);
  const people = await loadPeople(
    db,
    viewerOf(c),
    [...new Set([...rows.map((row) => row.otherId), ...shared.keys()])],
    rows,
    shared,
  );
  const known = [...people.values()]
    .filter((person) => person.relation === "friend" || person.crewIds.length > 0)
    .sort((a, b) => b.crewIds.length - a.crewIds.length || (a.handle < b.handle ? -1 : 1));
  const pending = present(rows.map((row) => row.otherId), people);
  return c.json({
    people: known,
    incoming: pending.filter((person) => person.relation === "incoming"),
    outgoing: pending.filter((person) => person.relation === "outgoing"),
  });
});

friendRoutes.get("/people/search", async (c) => {
  const { db, userId, now } = c.var;
  const q = (c.req.query("q") ?? "").trim().toLowerCase();
  if (!/^[a-z0-9_]{3,20}$/.test(q)) {
    throw new ApiError(422, "invalid", "Search with 3 to 20 characters of a-z, 0-9, or underscore");
  }
  await db.tx((sql) => hitRateLimit(sql, userId, "people_search", now, SEARCHES_PER_MINUTE));
  // Underscore is a LIKE wildcard, so it has to be escaped.
  const prefix = `${q.replaceAll("_", "\\_")}%`;
  const found = await db.query<{ id: string }>(
    `SELECT u.id AS id FROM users u
     WHERE u.handle LIKE $2 AND u.id <> $1 AND ${SEARCHABLE} AND ${UNBLOCKED}
     ORDER BY (u.handle = $3) DESC, u.handle ASC
     LIMIT ${SEARCH_RESULTS}`,
    [userId, prefix, q],
  );
  const ids = found.map((row) => row.id);
  const people = await loadPeople(db, viewerOf(c), ids, await friendships(db, userId), await sharedCrews(db, userId));
  return c.json({ people: present(ids, people) });
});

friendRoutes.get("/people/:userId", async (c) => {
  const targetId = c.req.param("userId");
  if (!ID_RE.test(targetId)) throw new ApiError(404, "not_found", "Person not found");
  return c.json(await loadProfile(c.var.db, viewerOf(c), targetId));
});

friendRoutes.post("/friends", async (c) => {
  const { userId: targetId } = await body(c, RequestBody);
  const { db, userId, now } = c.var;
  if (targetId === userId) throw new ApiError(422, "invalid", "Cannot add yourself");
  // Counted on its own, so failed guesses still count.
  await db.tx((sql) => hitRateLimit(sql, userId, "friend_request", now, REQUESTS_PER_MINUTE));
  return c.json(await db.tx((sql) => requestFriend(sql, viewerOf(c), targetId)));
});

friendRoutes.delete("/friends/:userId", async (c) => {
  const targetId = c.req.param("userId");
  if (!ID_RE.test(targetId)) throw new ApiError(404, "not_found", "Person not found");
  await removeFriendship(c.var.db, c.var.userId, targetId);
  return c.json({ ok: true });
});
