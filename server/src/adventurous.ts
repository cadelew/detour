import { Hono } from "hono";
import { ALIEN_COLUMNS, alienFromRow, type AlienColumns } from "./accounts.js";
import type { Env } from "./core.js";
import type { SQL } from "./db.js";
import { UNBLOCKED } from "./friends.js";
import { toIso } from "./quests/time.js";

const WEEK_MS = 7 * 86_400_000;

/** Monday 00:00 UTC of the week `now` is in, the same for everyone. */
export function weekStart(now: Date): Date {
  const midnight = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  return new Date(midnight - ((now.getUTCDay() + 6) % 7) * 86_400_000);
}

type Tally = { categories: Set<string>; quests: Set<string> };

const score = (tally: Tally | undefined) => (tally ? tally.categories.size + tally.quests.size : 0);

/** You and your friends, this week and who won the last. Only counts leave the server, never which quests or where. */
async function race(sql: SQL, userId: string, now: Date) {
  const people = await sql.query<AlienColumns & { id: string; handle: string | null }>(
    `SELECT u.id AS id, u.handle AS handle, ${ALIEN_COLUMNS}
     FROM users u
     WHERE u.id = $1 OR (
       u.id IN (
         SELECT CASE WHEN user_a = $1 THEN user_b ELSE user_a END FROM friendships
         WHERE (user_a = $1 OR user_b = $1) AND accepted_at IS NOT NULL
       ) AND ${UNBLOCKED}
     )`,
    [userId],
  );
  const start = weekStart(now).getTime();
  const visits = await sql.query<{ userId: string; category: string; templateId: string; completedAt: unknown }>(
    `SELECT user_id AS "userId", category AS "category", template_id AS "templateId", completed_at AS "completedAt"
     FROM quest_completions
     WHERE user_id = ANY($1::uuid[]) AND xp_awarded > 0 AND completed_at >= $2 AND completed_at < $3`,
    [
      people.map((person) => person.id),
      new Date(start - WEEK_MS).toISOString(),
      new Date(start + WEEK_MS).toISOString(),
    ],
  );

  const thisWeek = new Map<string, Tally>();
  const lastWeek = new Map<string, Tally>();
  for (const visit of visits) {
    const week = Date.parse(toIso(visit.completedAt)) >= start ? thisWeek : lastWeek;
    const tally = week.get(visit.userId) ?? { categories: new Set(), quests: new Set() };
    week.set(visit.userId, tally);
    tally.categories.add(visit.category);
    tally.quests.add(visit.templateId);
  }

  const standings = people
    .map((person) => ({
      id: person.id,
      handle: person.handle ?? "",
      alien: alienFromRow(person),
      score: score(thisWeek.get(person.id)),
      categories: thisWeek.get(person.id)?.categories.size ?? 0,
      quests: thisWeek.get(person.id)?.quests.size ?? 0,
      you: person.id === userId,
    }))
    .sort((a, b) => b.score - a.score || (a.handle < b.handle ? -1 : a.handle > b.handle ? 1 : 0));

  const best = Math.max(0, ...people.map((person) => score(lastWeek.get(person.id))));
  // Nobody wins a race of one, or a week nobody ran.
  const champions =
    people.length > 1 && best > 0
      ? standings.filter((row) => score(lastWeek.get(row.id)) === best).map((row) => row.id)
      : [];

  return { endsAt: new Date(start + WEEK_MS).toISOString(), standings, champions };
}

export const adventurousRoutes = new Hono<Env>();

adventurousRoutes.get("/adventurous", async (c) => c.json(await race(c.var.db, c.var.userId, c.var.now)));
