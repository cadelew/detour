import { randomUUID } from "node:crypto";
import type { Database, SQL } from "../db.js";
import { ApiError, resolveCatalogMode, type CatalogMode } from "../core.js";
import { loadProfile } from "../accounts.js";
import { badgesEarnedBy, type Badge } from "../badges.js";
import { sumXp } from "./catalog.js";
import { awardCoins } from "./rewards.js";
import { asInt, asJson, asString } from "./rows.js";
import { lockUser, loadSession } from "./sessions.js";
import { localMonthRange, recordDay, settleStreak, summarize, type StreakResult } from "./streak.js";
import type { Quest } from "./rank.js";
import { berkeleyDay, berkeleyMonthRange, toIso, utcDay, utcMonthRange } from "./time.js";

export type Memory = {
  id: string;
  sessionId: string;
  questId: string;
  title: string;
  category: string;
  place: string;
  completedAt: string;
  xpAwarded: number;
  method: "self";
};

export type Recap = {
  month: string;
  count: number;
  xp: number;
  topCategory: string | null;
};

type CompletionRow = {
  id: string;
  sessionId: string;
  instanceId: string;
  title: string;
  category: string;
  place: string;
  completedAt: unknown;
  xpAwarded: unknown;
  method: string;
};

function mapMemory(row: CompletionRow): Memory {
  return {
    id: asString(row.id),
    sessionId: asString(row.sessionId),
    questId: asString(row.instanceId),
    title: asString(row.title),
    category: asString(row.category),
    place: asString(row.place),
    completedAt: toIso(row.completedAt),
    xpAwarded: asInt(row.xpAwarded),
    method: "self",
  };
}

async function loadMemoryBySession(sql: SQL, sessionId: string): Promise<Memory | null> {
  const rows = await sql.query<CompletionRow>(
    `SELECT
       id AS "id",
       session_id AS "sessionId",
       instance_id AS "instanceId",
       title AS "title",
       category AS "category",
       place AS "place",
       completed_at AS "completedAt",
       xp_awarded AS "xpAwarded",
       method AS "method"
     FROM quest_completions
     WHERE session_id = $1`,
    [sessionId],
  );
  const row = rows[0];
  return row ? mapMemory(row) : null;
}

export async function completeSession(
  db: Database,
  userId: string,
  now: Date,
  sessionId: string,
  catalogMode: CatalogMode = "legacy",
  catalogHeader: string | null = null,
  zone: string | null = null,
): Promise<{ memory: Memory; totalXP: number; coinsAwarded: number; streak: StreakResult; newBadges: Badge[] }> {
  return db.tx(async (sql) => {
    await lockUser(sql, userId);
    const session = await loadSession(sql, sessionId);
    if (!session || asString(session.userId) !== userId) {
      throw new ApiError(404, "not_found", "Session not found");
    }

    const settled = await settleStreak(sql, userId, now, zone);
    const existing = await loadMemoryBySession(sql, sessionId);
    if (existing) {
      const { current } = summarize(settled.days, settled.today);
      return {
        memory: existing,
        totalXP: await sumXp(sql, userId),
        coinsAwarded: 0,
        streak: { current, extended: false, milestoneCoins: 0, freezeEarned: false },
        newBadges: [],
      };
    }

    if (session.status === "abandoned") {
      throw new ApiError(409, "closed", "That quest was abandoned");
    }
    if (new Date(toIso(session.expiresAt)).getTime() <= now.getTime()) {
      throw new ApiError(410, "expired", "That quest session has expired");
    }
    if (session.status !== "active") {
      throw new ApiError(409, "closed", "That quest session is closed");
    }

    const quest = asJson<Quest>(session.snapshot);
    const instanceRows = await sql.query<{ templateId: string }>(
      `SELECT template_id AS "templateId" FROM quest_instances WHERE id = $1`,
      [session.instanceId],
    );
    const templateId = instanceRows[0]?.templateId;
    if (!templateId) {
      throw new ApiError(404, "not_found", "Quest not found");
    }

    const reloaded = await loadProfile(sql, userId);
    const mode = reloaded
      ? resolveCatalogMode(catalogHeader, reloaded.origin)
      : catalogMode;
    const day = mode === "portable" ? utcDay(now) : berkeleyDay(now);
    const priorAward = await sql.query<{ id: string }>(
      `SELECT id AS "id"
       FROM xp_ledger
       WHERE user_id = $1 AND instance_id = $2 AND berkeley_day = $3 AND points > 0
       LIMIT 1`,
      [userId, session.instanceId, day],
    );
    const xpAwarded = priorAward.length > 0 ? 0 : quest.xp;
    const memoryId = randomUUID();
    const completedAt = now.toISOString();
    // Coins follow XP: the same quest twice in a day pays once.
    const coinsAwarded =
      priorAward.length > 0
        ? 0
        : await awardCoins(sql, userId, {
            minutes: quest.minutes,
            category: quest.category,
            day,
            now: completedAt,
          });

    await sql.query(
      `INSERT INTO quest_completions (
         id, user_id, session_id, instance_id, template_id, title, category, place,
         completed_at, xp_awarded, method
       ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 'self')`,
      [
        memoryId,
        userId,
        sessionId,
        session.instanceId,
        templateId,
        quest.title,
        quest.category,
        quest.place,
        completedAt,
        xpAwarded,
      ],
    );
    await sql.query(
      `INSERT INTO xp_ledger (
         id, user_id, completion_id, instance_id, berkeley_day, points, rule_version, created_at
       ) VALUES ($1, $2, $3, $4, $5, $6, 'v1', $7)`,
      [randomUUID(), userId, memoryId, session.instanceId, day, xpAwarded, completedAt],
    );
    await sql.query(
      `UPDATE quest_sessions SET status = 'completed' WHERE id = $1 AND user_id = $2`,
      [sessionId, userId],
    );
    const streak = await recordDay(sql, userId, settled.today, now);

    return {
      memory: {
        id: memoryId,
        sessionId,
        questId: asString(session.instanceId),
        title: quest.title,
        category: quest.category,
        place: quest.place,
        completedAt,
        xpAwarded,
        method: "self",
      },
      totalXP: await sumXp(sql, userId),
      coinsAwarded,
      streak,
      newBadges: await badgesEarnedBy(sql, userId, memoryId),
    };
  });
}

export async function listMemories(sql: SQL, userId: string): Promise<Memory[]> {
  const rows = await sql.query<CompletionRow>(
    `SELECT
       id AS "id",
       session_id AS "sessionId",
       instance_id AS "instanceId",
       title AS "title",
       category AS "category",
       place AS "place",
       completed_at AS "completedAt",
       xp_awarded AS "xpAwarded",
       method AS "method"
     FROM quest_completions
     WHERE user_id = $1
     ORDER BY completed_at DESC, id DESC
     LIMIT 100`,
    [userId],
  );
  return rows.map(mapMemory);
}

export async function loadRecap(
  sql: SQL,
  userId: string,
  now: Date,
  catalogMode: CatalogMode = "legacy",
  zone: string | null = null,
): Promise<Recap> {
  const range = zone
    ? localMonthRange(now, zone)
    : catalogMode === "portable"
      ? utcMonthRange(now)
      : berkeleyMonthRange(now);
  const start = range.start.toISOString();
  const end = range.end.toISOString();
  const totals = await sql.query<{ count: number; xp: number }>(
    `SELECT COUNT(*)::int AS "count", COALESCE(SUM(xp_awarded), 0)::int AS "xp"
     FROM quest_completions
     WHERE user_id = $1 AND completed_at >= $2 AND completed_at < $3`,
    [userId, start, end],
  );
  const top = await sql.query<{ category: string }>(
    `SELECT category AS "category"
     FROM quest_completions
     WHERE user_id = $1 AND completed_at >= $2 AND completed_at < $3
     GROUP BY category
     ORDER BY COUNT(*) DESC, category ASC
     LIMIT 1`,
    [userId, start, end],
  );

  return {
    month: range.month,
    count: asInt(totals[0]?.count ?? 0),
    xp: asInt(totals[0]?.xp ?? 0),
    topCategory: top[0] ? asString(top[0].category) : null,
  };
}
