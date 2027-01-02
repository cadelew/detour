import { Hono } from "hono";
import { INTERESTS } from "./accounts.js";
import type { Env } from "./core.js";
import type { SQL } from "./db.js";
import { toIso } from "./quests/time.js";

export type Badge = {
  id: string;
  kind: "category" | "quests" | "places";
  title: string;
  earnedAt: string | null;
  have: number;
  need: number;
};

export type Visit = { id: string; templateId: string; category: string; place: string; completedAt: unknown };

const CATEGORIES = ["food", "creative", "culture", "social", "sports", "outdoors"] as const satisfies readonly (typeof INTERESTS)[number][];
const QUEST_COUNTS = [5, 12, 20];
const PLACE_COUNTS = [3, 5, 10];

/**
 * What makes two completions the same place: the name, whatever its case or spacing.
 * "Anywhere" quests happen nowhere in particular, so they are no place at all.
 */
export function placeKey(place: string): string | null {
  const key = place.replace(/\s+/g, " ").trim().toLowerCase();
  return key === "" || key === "anywhere" ? null : key;
}

/** `visits` must be oldest first. */
export function badgesFrom(visits: Visit[]): Badge[] {
  const categories = new Map<string, unknown>();
  const quests = new Map<string, unknown>();
  const places = new Map<string, unknown>();
  for (const { templateId, category, place, completedAt } of visits) {
    if (!categories.has(category)) categories.set(category, completedAt);
    if (!quests.has(templateId)) quests.set(templateId, completedAt);
    const key = placeKey(place);
    if (key && !places.has(key)) places.set(key, completedAt);
  }
  const badge = (id: string, kind: Badge["kind"], title: string, have: number, need: number, at: unknown): Badge => ({
    id,
    kind,
    title,
    earnedAt: at === undefined ? null : toIso(at),
    have: Math.min(have, need),
    need,
  });
  // `firsts` holds when each new one was first reached, so the nth entry is what crossed n.
  const counted = (kind: "quests" | "places", needs: number[], firsts: Map<string, unknown>) => {
    const reached = [...firsts.values()];
    return needs.map((need) =>
      badge(`${kind}-${need}`, kind, `${need} ${kind}`, reached.length, need, reached[need - 1]),
    );
  };
  return [
    ...CATEGORIES.map((id) =>
      badge(id, "category", id[0]!.toUpperCase() + id.slice(1), categories.has(id) ? 1 : 0, 1, categories.get(id)),
    ),
    ...counted("quests", QUEST_COUNTS, quests),
    ...counted("places", PLACE_COUNTS, places),
  ];
}

export async function loadVisits(sql: SQL, userId: string): Promise<Visit[]> {
  return sql.query<Visit>(
    `SELECT id AS "id", template_id AS "templateId", category AS "category", place AS "place", completed_at AS "completedAt"
     FROM quest_completions
     WHERE user_id = $1
     ORDER BY quest_completions.completed_at ASC, quest_completions.id ASC`,
    [userId],
  );
}

/** The badges one completion earned. Call it with the user locked, after the completion is written. */
export async function badgesEarnedBy(sql: SQL, userId: string, completionId: string): Promise<Badge[]> {
  const visits = await loadVisits(sql, userId);
  const had = new Set(
    badgesFrom(visits.filter((visit) => visit.id !== completionId))
      .filter((badge) => badge.earnedAt)
      .map((badge) => badge.id),
  );
  return badgesFrom(visits).filter((badge) => badge.earnedAt && !had.has(badge.id));
}

export const badgeRoutes = new Hono<Env>();

badgeRoutes.get("/badges", async (c) =>
  c.json({ badges: badgesFrom(await loadVisits(c.var.db, c.var.userId)) }),
);
