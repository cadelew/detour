import { randomUUID } from "node:crypto";
import type { Database, SQL } from "../db.js";
import { ApiError, resolveCatalogMode, type CatalogMode, type Profile } from "../core.js";
import { loadProfile } from "../accounts.js";
import { unlockedRooms } from "../crews/den.js";
import { loadCandidateById, loadCandidates, loadRecentTemplateIds } from "./catalog.js";
import { findRankedQuest, rankQuests, type Quest } from "./rank.js";
import { asJson, asString } from "./rows.js";
import { toIso } from "./time.js";

export type QuestSession = {
  id: string;
  quest: Quest;
  acceptedAt: string;
  expiresAt: string;
};

type SessionRow = {
  id: string;
  userId: string;
  instanceId: string;
  snapshot: unknown;
  acceptedAt: unknown;
  expiresAt: unknown;
  status: string;
  idempotencyKey: string;
};

function mapSession(row: SessionRow): QuestSession {
  return {
    id: asString(row.id),
    quest: asJson<Quest>(row.snapshot),
    acceptedAt: toIso(row.acceptedAt),
    expiresAt: toIso(row.expiresAt),
  };
}

async function lockUser(sql: SQL, userId: string): Promise<void> {
  const rows = await sql.query<{ id: string }>(
    `SELECT id AS "id" FROM users WHERE id = $1 FOR UPDATE`,
    [userId],
  );
  if (rows.length === 0) {
    throw new ApiError(401, "unauthorized", "Sign in required");
  }
}

async function loadSession(sql: SQL, sessionId: string): Promise<SessionRow | null> {
  const rows = await sql.query<SessionRow>(
    `SELECT
       id AS "id",
       user_id AS "userId",
       instance_id AS "instanceId",
       snapshot AS "snapshot",
       accepted_at AS "acceptedAt",
       expires_at AS "expiresAt",
       status AS "status",
       idempotency_key AS "idempotencyKey"
     FROM quest_sessions
     WHERE id = $1
     FOR UPDATE`,
    [sessionId],
  );
  return rows[0] ?? null;
}

export async function loadActiveSession(
  sql: SQL,
  userId: string,
  now: Date,
): Promise<QuestSession | null> {
  const rows = await sql.query<SessionRow>(
    `SELECT
       id AS "id",
       user_id AS "userId",
       instance_id AS "instanceId",
       snapshot AS "snapshot",
       accepted_at AS "acceptedAt",
       expires_at AS "expiresAt",
       status AS "status",
       idempotency_key AS "idempotencyKey"
     FROM quest_sessions
     WHERE user_id = $1 AND status = 'active' AND expires_at > $2
     ORDER BY accepted_at DESC, id DESC
     LIMIT 1`,
    [userId, now.toISOString()],
  );
  const row = rows[0];
  return row ? mapSession(row) : null;
}

export async function rankedEligible(
  sql: SQL,
  userId: string,
  profile: Profile,
  now: Date,
  catalogMode?: CatalogMode,
): Promise<Quest[]> {
  const rooms = await unlockedRooms(sql, userId);
  const candidates = await loadCandidates(sql, profile, catalogMode, rooms);
  const recentTemplateIds = await loadRecentTemplateIds(sql, userId, now);
  return rankQuests({ profile, now, candidates, recentTemplateIds, catalogMode });
}

export async function acceptQuest(
  db: Database,
  userId: string,
  profile: Profile,
  now: Date,
  instanceId: string,
  idempotencyKey: string,
  catalogHeader: string | null = null,
): Promise<QuestSession> {
  return db.tx(async (sql) => {
    await lockUser(sql, userId);

    const existing = await sql.query<SessionRow>(
      `SELECT
         id AS "id",
         user_id AS "userId",
         instance_id AS "instanceId",
         snapshot AS "snapshot",
         accepted_at AS "acceptedAt",
         expires_at AS "expiresAt",
         status AS "status",
         idempotency_key AS "idempotencyKey"
       FROM quest_sessions
       WHERE user_id = $1 AND idempotency_key = $2`,
      [userId, idempotencyKey],
    );
    const replay = existing[0];
    if (replay) {
      if (asString(replay.instanceId) !== instanceId) {
        throw new ApiError(409, "key_reused", "That idempotency key was already used for another quest");
      }
      return mapSession(replay);
    }

    const candidate = await loadCandidateById(sql, instanceId);
    if (!candidate || !candidate.visible) {
      throw new ApiError(404, "not_found", "Quest not found");
    }

    const reloaded = (await loadProfile(sql, userId)) ?? profile;
    const catalogMode = resolveCatalogMode(catalogHeader, reloaded.origin);
    const ranked = await rankedEligible(sql, userId, reloaded, now, catalogMode);
    const quest = findRankedQuest(ranked, instanceId);
    if (!quest) {
      throw new ApiError(409, "unavailable", "That quest is no longer eligible");
    }

    const active = await loadActiveSession(sql, userId, now);
    if (active) {
      throw new ApiError(409, "active_session", "Finish or abandon the current quest first");
    }

    const sessionId = randomUUID();
    const acceptedAt = now.toISOString();
    const expiresAt = new Date(now.getTime() + 2 * 60 * 60 * 1000).toISOString();
    await sql.query(
      `INSERT INTO quest_sessions (
         id, user_id, instance_id, snapshot, accepted_at, expires_at, status, idempotency_key
       ) VALUES ($1, $2, $3, $4::jsonb, $5, $6, 'active', $7)`,
      [sessionId, userId, instanceId, JSON.stringify(quest), acceptedAt, expiresAt, idempotencyKey],
    );

    return {
      id: sessionId,
      quest,
      acceptedAt,
      expiresAt,
    };
  });
}

export async function abandonSession(
  db: Database,
  userId: string,
  sessionId: string,
): Promise<void> {
  await db.tx(async (sql) => {
    await lockUser(sql, userId);
    const session = await loadSession(sql, sessionId);
    if (!session || asString(session.userId) !== userId) {
      throw new ApiError(404, "not_found", "Session not found");
    }
    if (session.status === "completed") {
      throw new ApiError(409, "closed", "That quest is already complete");
    }
    if (session.status === "abandoned") {
      return;
    }
    await sql.query(
      `UPDATE quest_sessions SET status = 'abandoned' WHERE id = $1 AND user_id = $2`,
      [sessionId, userId],
    );
  });
}

export async function requireOwnedSession(
  sql: SQL,
  userId: string,
  sessionId: string,
): Promise<SessionRow> {
  const session = await loadSession(sql, sessionId);
  if (!session || asString(session.userId) !== userId) {
    throw new ApiError(404, "not_found", "Session not found");
  }
  return session;
}

export { lockUser, loadSession, mapSession };
export type { SessionRow };
