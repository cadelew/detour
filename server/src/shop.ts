import { randomUUID } from "node:crypto";
import { Hono } from "hono";
import { ApiError, body, type Env } from "./core.js";
import type { SQL } from "./db.js";
import { sumXp } from "./quests/catalog.js";
import { coinBalance, COAT_PRICES } from "./quests/rewards.js";
import { lockUser } from "./quests/sessions.js";
import { FREEZE_PRICE, MAX_FREEZES, settleStreak, streakStatus } from "./quests/streak.js";
import { utcDay } from "./quests/time.js";
import { z } from "zod";

const emptyBody = z.strictObject({});

async function wallet(sql: SQL, userId: string) {
  const owned = await sql.query<{ coat: string }>(
    `SELECT coat AS "coat" FROM owned_coats WHERE user_id = $1 ORDER BY coat`,
    [userId],
  );
  return {
    coins: await coinBalance(sql, userId),
    xp: await sumXp(sql, userId),
    ownedCoats: ["original", ...owned.map((row) => row.coat).filter((coat) => coat !== "original")],
    coatPrices: COAT_PRICES,
  };
}

export const shopRoutes = new Hono<Env>();

shopRoutes.get("/wallet", async (c) => c.json(await wallet(c.var.db, c.var.userId)));

shopRoutes.post("/shop/coats/:coat/buy", async (c) => {
  await body(c, emptyBody);
  const coat = c.req.param("coat");
  if (!Object.hasOwn(COAT_PRICES, coat)) {
    throw new ApiError(404, "not_found", "That item isn't for sale");
  }
  const price = COAT_PRICES[coat as keyof typeof COAT_PRICES];
  const result = await c.var.db.tx(async (sql) => {
    await lockUser(sql, c.var.userId);
    const owned = await sql.query(`SELECT 1 AS ok FROM owned_coats WHERE user_id = $1 AND coat = $2`, [
      c.var.userId,
      coat,
    ]);
    // Buying twice is the same as buying once.
    if (owned.length === 0) {
      if ((await coinBalance(sql, c.var.userId)) < price) {
        throw new ApiError(409, "not_enough_coins", "Not enough coins yet");
      }
      await sql.query(
        `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
         VALUES ($1, $2, $3, 'purchase', $4, $5)`,
        [randomUUID(), c.var.userId, -price, utcDay(c.var.now), c.var.now.toISOString()],
      );
      await sql.query(`INSERT INTO owned_coats (user_id, coat) VALUES ($1, $2)`, [c.var.userId, coat]);
    }
    return wallet(sql, c.var.userId);
  });
  return c.json(result);
});

shopRoutes.post("/shop/freeze/buy", async (c) => {
  await body(c, emptyBody);
  const zone = c.req.header("x-detour-timezone") ?? null;
  const result = await c.var.db.tx(async (sql) => {
    await lockUser(sql, c.var.userId);
    const { freezes } = await settleStreak(sql, c.var.userId, c.var.now, zone);
    if (freezes >= MAX_FREEZES) {
      throw new ApiError(409, "freezes_full", "You're holding as many freezes as you can");
    }
    if ((await coinBalance(sql, c.var.userId)) < FREEZE_PRICE) {
      throw new ApiError(409, "not_enough_coins", "Not enough coins yet");
    }
    await sql.query(
      `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
       VALUES ($1, $2, $3, 'purchase', $4, $5)`,
      [randomUUID(), c.var.userId, -FREEZE_PRICE, utcDay(c.var.now), c.var.now.toISOString()],
    );
    await sql.query(`UPDATE users SET streak_freezes = streak_freezes + 1 WHERE id = $1`, [c.var.userId]);
    return streakStatus(sql, c.var.userId, c.var.now, zone);
  });
  return c.json(result);
});
