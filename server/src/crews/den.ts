import { ApiError } from "../core.js";
import type { SQL } from "../db.js";
import { hitRateLimit, lockCrew, notFound, forbidden, randomUUID, requireMember } from "./store.js";
import { stripJpegMetadata } from "./jpeg.js";
import { asInt, toIso } from "./time.js";

export const SHARE_POINTS = 20;
export const CANON_POINTS = 10;
export const KITCHEN_ENERGY = 100;
export const MAX_PHOTO_BASE64 = 1_600_000;
const MAX_VOTES_NEEDED = 2;
const LORE_LIMIT = 60;

export type Lore = {
  id: string;
  userId: string;
  handle: string;
  title: string;
  category: string;
  caption: string;
  createdAt: string;
  canon: boolean;
  votes: number;
  votesNeeded: number;
  voted: boolean;
  canRemove: boolean;
};

export type Den = {
  crewId: string;
  name: string;
  energy: number;
  goal: number;
  kitchen: boolean;
  lore: Lore[];
};

type LoreKey = { id: string; crewId: string; userId: string; completionId: string };

/** Everyone else votes, capped at two so big crews don't stall. Solo crews still need a friend. */
export function votesNeeded(memberCount: number): number {
  return Math.min(MAX_VOTES_NEEDED, Math.max(1, memberCount - 1));
}

async function countMembers(sql: SQL, crewId: string): Promise<number> {
  const rows = await sql.query<{ count: unknown }>(
    `SELECT COUNT(*)::int AS count FROM crew_members WHERE crew_id = $1`,
    [crewId],
  );
  return asInt(rows[0]?.count ?? 0);
}

async function awardEnergy(
  sql: SQL,
  crewId: string,
  completionId: string,
  kind: "share" | "canon",
  now: Date,
): Promise<void> {
  // Mirrors XP: repeats of the same quest on the same day earn nothing.
  await sql.query(
    `INSERT INTO den_energy (crew_id, completion_id, kind, points, created_at)
     SELECT $1, id, $3, $4, $5 FROM quest_completions WHERE id = $2 AND xp_awarded > 0
     ON CONFLICT (crew_id, completion_id, kind) DO NOTHING`,
    [crewId, completionId, kind, kind === "share" ? SHARE_POINTS : CANON_POINTS, now.toISOString()],
  );
}

export async function loadDen(sql: SQL, crewId: string, viewerId: string): Promise<Den> {
  const crew = await requireMember(sql, crewId, viewerId);
  const energyRows = await sql.query<{ energy: unknown }>(
    `SELECT COALESCE(SUM(points), 0)::int AS energy FROM den_energy WHERE crew_id = $1`,
    [crewId],
  );
  const energy = asInt(energyRows[0]?.energy ?? 0);
  const needed = votesNeeded(await countMembers(sql, crewId));
  const rows = await sql.query<{
    id: string;
    userId: string;
    handle: string | null;
    title: string;
    category: string;
    caption: string;
    createdAt: unknown;
    canonAt: unknown;
    votes: unknown;
    voted: unknown;
  }>(
    `SELECT l.id AS id, l.user_id AS "userId", u.handle AS handle, l.title AS title,
            l.category AS category, l.caption AS caption, l.created_at AS "createdAt",
            l.canon_at AS "canonAt",
            (SELECT COUNT(*)::int FROM den_votes v WHERE v.lore_id = l.id) AS votes,
            EXISTS (SELECT 1 FROM den_votes v WHERE v.lore_id = l.id AND v.user_id = $2) AS voted
     FROM den_lore l
     INNER JOIN users u ON u.id = l.user_id
     WHERE l.crew_id = $1
     ORDER BY l.created_at DESC, l.id DESC
     LIMIT ${LORE_LIMIT}`,
    [crewId, viewerId],
  );
  return {
    crewId,
    name: crew.name,
    energy,
    goal: KITCHEN_ENERGY,
    kitchen: energy >= KITCHEN_ENERGY,
    lore: rows.map((row) => {
      const votes = asInt(row.votes);
      return {
        id: row.id,
        userId: row.userId,
        handle: row.handle ?? "",
        title: row.title,
        category: row.category,
        caption: row.caption,
        createdAt: toIso(row.createdAt),
        // Votes already in still count if the crew shrinks and the bar drops.
        canon: row.canonAt != null || votes >= needed,
        votes,
        votesNeeded: needed,
        voted: row.voted === true,
        canRemove: row.userId === viewerId || crew.ownerId === viewerId,
      };
    }),
  };
}

export async function shareLore(
  sql: SQL,
  crewId: string,
  userId: string,
  input: { memoryId: string; caption: string; photo: string },
  now: Date,
): Promise<Den> {
  const caption = input.caption.trim().replace(/\s+/g, " ");
  if ([...caption].length < 1 || [...caption].length > 70) {
    throw new ApiError(422, "invalid", "Caption must be 1 to 70 characters");
  }
  const jpeg = stripJpegMetadata(Buffer.from(input.photo, "base64")).toString("base64");

  await hitRateLimit(sql, userId, "den_share", now);
  await lockCrew(sql, crewId);
  await requireMember(sql, crewId, userId);
  const memories = await sql.query<{ title: string; category: string }>(
    `SELECT title AS title, category AS category
     FROM quest_completions WHERE id = $1 AND user_id = $2`,
    [input.memoryId, userId],
  );
  const memory = memories[0];
  if (!memory) notFound("Memory not found");

  const loreId = randomUUID();
  const inserted = await sql.query<{ id: string }>(
    `INSERT INTO den_lore (id, crew_id, user_id, completion_id, title, category, caption, created_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
     ON CONFLICT (crew_id, completion_id) DO NOTHING
     RETURNING id AS id`,
    [loreId, crewId, userId, input.memoryId, memory.title, memory.category, caption, now.toISOString()],
  );
  // A retry after a dropped response finds the first copy and changes nothing.
  if (inserted[0]) {
    await sql.query(`INSERT INTO den_photos (lore_id, jpeg_base64) VALUES ($1, $2)`, [loreId, jpeg]);
    await awardEnergy(sql, crewId, input.memoryId, "share", now);
  }
  return loadDen(sql, crewId, userId);
}

/** Finds lore, then takes the crew lock so membership can't change underneath the caller. */
async function lockLore(sql: SQL, loreId: string, userId: string): Promise<LoreKey & { ownerId: string }> {
  const query = `SELECT id AS id, crew_id AS "crewId", user_id AS "userId", completion_id AS "completionId"
     FROM den_lore WHERE id = $1`;
  const preview = (await sql.query<LoreKey>(query, [loreId]))[0];
  if (!preview) notFound("Lore not found");
  const crew = await lockCrew(sql, preview.crewId);
  await requireMember(sql, preview.crewId, userId);
  const lore = (await sql.query<LoreKey>(query, [loreId]))[0];
  if (!lore) notFound("Lore not found");
  return { ...lore, ownerId: crew.ownerId };
}

export async function voteCanon(sql: SQL, loreId: string, userId: string, now: Date): Promise<Den> {
  const lore = await lockLore(sql, loreId, userId);
  if (lore.userId === userId) forbidden("Your crew decides if your own lore is canon");
  await sql.query(
    `INSERT INTO den_votes (lore_id, user_id, created_at) VALUES ($1, $2, $3)
     ON CONFLICT (lore_id, user_id) DO NOTHING`,
    [loreId, userId, now.toISOString()],
  );
  const rows = await sql.query<{ votes: unknown }>(
    `SELECT COUNT(*)::int AS votes FROM den_votes WHERE lore_id = $1`,
    [loreId],
  );
  if (asInt(rows[0]?.votes ?? 0) >= votesNeeded(await countMembers(sql, lore.crewId))) {
    await sql.query(`UPDATE den_lore SET canon_at = COALESCE(canon_at, $2) WHERE id = $1`, [
      loreId,
      now.toISOString(),
    ]);
    await awardEnergy(sql, lore.crewId, lore.completionId, "canon", now);
  }
  return loadDen(sql, lore.crewId, userId);
}

/** The author can always take a photo down. The host can too, as the crew's moderator. */
export async function removeLore(sql: SQL, loreId: string, userId: string): Promise<Den> {
  const lore = await lockLore(sql, loreId, userId);
  if (lore.userId !== userId && lore.ownerId !== userId) {
    forbidden("Only the author or crew host can take this down");
  }
  await sql.query(`DELETE FROM den_lore WHERE id = $1`, [loreId]);
  return loadDen(sql, lore.crewId, userId);
}

export async function loadLorePhoto(sql: SQL, loreId: string, viewerId: string): Promise<string> {
  const rows = await sql.query<{ jpeg: string }>(
    `SELECT p.jpeg_base64 AS jpeg
     FROM den_photos p
     INNER JOIN den_lore l ON l.id = p.lore_id
     INNER JOIN crew_members m ON m.crew_id = l.crew_id AND m.user_id = $2
     WHERE p.lore_id = $1`,
    [loreId, viewerId],
  );
  const row = rows[0];
  if (!row) notFound("Photo not found");
  return row.jpeg;
}

/** Rooms opened by any crew the user is in. Quests use this to reveal room-locked activities. */
export async function unlockedRooms(sql: SQL, userId: string): Promise<string[]> {
  const rows = await sql.query<{ ok: number }>(
    `SELECT 1::int AS ok
     FROM den_energy e
     INNER JOIN crew_members m ON m.crew_id = e.crew_id AND m.user_id = $1
     GROUP BY e.crew_id
     HAVING SUM(e.points) >= $2
     LIMIT 1`,
    [userId, KITCHEN_ENERGY],
  );
  return rows.length > 0 ? ["kitchen"] : [];
}
