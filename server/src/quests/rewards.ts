import { randomUUID } from "node:crypto";
import type { SQL } from "../db.js";
import { asInt } from "./rows.js";

/** Coins are earned from detours and never sold. */
export const DAILY_PAID_QUESTS = 3;
export const NEW_CATEGORY_BONUS = 20;
export const COAT_PRICES = { moss: 60, bubblegum: 80, mint: 100, grape: 120 } as const;
/** Things to wear, one per slot. Ids are unique across slots and coats. */
export const WEARABLES = {
  hat: { beanie: 40, cap: 60, flower: 80, crown: 240 },
  glasses: { round: 40, shades: 80, hearts: 100, stars: 140 },
  neck: { scarf: 50, bow: 60, bandana: 70, medal: 160 },
} as const;
export const ITEM_PRICES = { ...WEARABLES.hat, ...WEARABLES.glasses, ...WEARABLES.neck };
/** The first detour always pays for at least the cheapest coat. */
const FIRST_QUEST_MINIMUM = Math.min(...Object.values(COAT_PRICES));

export function coinsFor(minutes: number): number {
  if (minutes <= 15) return 10;
  if (minutes <= 30) return 20;
  if (minutes <= 60) return 40;
  return 70;
}

export async function coinBalance(sql: SQL, userId: string): Promise<number> {
  const rows = await sql.query<{ coins: number }>(
    `SELECT COALESCE(SUM(amount), 0)::int AS "coins" FROM coin_ledger WHERE user_id = $1`,
    [userId],
  );
  return asInt(rows[0]?.coins ?? 0);
}

/** Pays for one completion. Call it before the completion row is written, with the user locked. */
export async function awardCoins(
  sql: SQL,
  userId: string,
  input: { minutes: number; category: string; day: string; now: string },
): Promise<number> {
  const paidToday = await sql.query<{ count: number }>(
    `SELECT COUNT(*)::int AS "count" FROM coin_ledger WHERE user_id = $1 AND day = $2 AND reason = 'quest'`,
    [userId, input.day],
  );
  if (asInt(paidToday[0]?.count ?? 0) >= DAILY_PAID_QUESTS) return 0;

  const history = await sql.query<{ total: number; sameCategory: number }>(
    `SELECT COUNT(*)::int AS "total",
            COUNT(*) FILTER (WHERE category = $2)::int AS "sameCategory"
     FROM quest_completions WHERE user_id = $1`,
    [userId, input.category],
  );
  let amount = coinsFor(input.minutes);
  if (asInt(history[0]?.sameCategory ?? 0) === 0) amount += NEW_CATEGORY_BONUS;
  if (asInt(history[0]?.total ?? 0) === 0) amount = Math.max(amount, FIRST_QUEST_MINIMUM);

  await sql.query(
    `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
     VALUES ($1, $2, $3, 'quest', $4, $5)`,
    [randomUUID(), userId, amount, input.day, input.now],
  );
  return amount;
}
