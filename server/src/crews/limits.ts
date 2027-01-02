import { isPro } from "../billing.js";
import { ApiError } from "../core.js";
import type { SQL } from "../db.js";

/** Crews a free person can be in, not counting Pro crews. */
export const FREE_CREWS = 1;
/** Crews anyone can be in. */
export const MAX_CREWS = 8;
export const FREE_CREW_SIZE = 6;
export const PRO_CREW_SIZE = 12;

export type CrewLimits = { pro: boolean; canCreate: boolean; total: number; maxTotal: number };

export function crewSize(pro: boolean): number {
  return pro ? PRO_CREW_SIZE : FREE_CREW_SIZE;
}

/** `crews` is every crew the person is in. A crew is Pro when any member is. */
export function limitsFor(pro: boolean, crews: { pro: boolean }[]): CrewLimits {
  const free = crews.filter((crew) => !crew.pro).length;
  return {
    pro,
    canCreate: crews.length < MAX_CREWS && (pro || free < FREE_CREWS),
    total: crews.length,
    maxTotal: MAX_CREWS,
  };
}

async function myCrews(sql: SQL, userId: string, now: Date): Promise<{ pro: boolean }[]> {
  return sql.query<{ pro: boolean }>(
    `SELECT EXISTS (
       SELECT 1 FROM crew_members m
       INNER JOIN pro_status p ON p.user_id = m.user_id
       WHERE m.crew_id = mine.crew_id AND p.active_until > $2
     ) AS pro
     FROM crew_members mine
     WHERE mine.user_id = $1`,
    [userId, now.toISOString()],
  );
}

function crewLimit(): never {
  throw new ApiError(403, "crew_limit", "Detour Pro lets you join more crews");
}

function crewMax(): never {
  throw new ApiError(409, "crew_max", `You can be in ${MAX_CREWS} crews at most`);
}

// Both checks need the caller's user row locked (lockUsers), or two requests could pass at once.
export async function requireRoomToCreate(sql: SQL, userId: string, now: Date): Promise<void> {
  const limits = limitsFor(await isPro(sql, userId, now), await myCrews(sql, userId, now));
  if (limits.total >= MAX_CREWS) crewMax();
  if (!limits.canCreate) crewLimit();
}

/** Also needs the crew locked, so two people can't take the last place. */
export async function requireRoomToJoin(
  sql: SQL,
  crewId: string,
  userId: string,
  now: Date,
): Promise<void> {
  const mine = await myCrews(sql, userId, now);
  if (mine.length >= MAX_CREWS) crewMax();
  const rows = await sql.query<{ size: number; pro: boolean }>(
    `SELECT COUNT(*)::int AS size, COALESCE(BOOL_OR(p.active_until > $2), false) AS pro
     FROM crew_members m
     LEFT JOIN pro_status p ON p.user_id = m.user_id
     WHERE m.crew_id = $1`,
    [crewId, now.toISOString()],
  );
  const crew = rows[0]!;
  const free = mine.filter((item) => !item.pro).length;
  const fits = (joinerPro: boolean) => {
    const pro = crew.pro || joinerPro;
    return crew.size < crewSize(pro) && (pro || free < FREE_CREWS);
  };
  const pro = await isPro(sql, userId, now);
  if (fits(pro)) return;
  if (!pro && fits(true)) crewLimit();
  throw new ApiError(409, "crew_full", "This crew is full");
}
