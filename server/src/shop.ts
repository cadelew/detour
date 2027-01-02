import { randomUUID } from "node:crypto";
import { Hono } from "hono";
import { ApiError, body, type Env } from "./core.js";
import type { Database, SQL } from "./db.js";
import { sumXp } from "./quests/catalog.js";
import { coinBalance, COAT_PRICES, ITEM_PRICES } from "./quests/rewards.js";
import { lockUser } from "./quests/sessions.js";
import { FREEZE_PRICE, MAX_FREEZES, settleStreak, streakStatus } from "./quests/streak.js";
import { utcDay } from "./quests/time.js";
import { z } from "zod";

const emptyBody = z.strictObject({});
const buyBody = z.strictObject({
  items: z
    .array(z.string())
    .min(1)
    .max(4)
    .refine((items) => new Set(items).size === items.length, "Pick each item once"),
});

/** Every coat and wearable for sale. */
const PRICES: Record<string, number> = { ...COAT_PRICES, ...ITEM_PRICES };

async function wallet(sql: SQL, userId: string) {
  const owned = await sql.query<{ coat: string }>(
    `SELECT coat AS "coat" FROM owned_coats WHERE user_id = $1 ORDER BY coat`,
    [userId],
  );
  const items = await sql.query<{ item: string }>(
    `SELECT item AS "item" FROM owned_items WHERE user_id = $1 ORDER BY item`,
    [userId],
  );
  return {
    coins: await coinBalance(sql, userId),
    xp: await sumXp(sql, userId),
    ownedCoats: ["original", ...owned.map((row) => row.coat).filter((coat) => coat !== "original")],
    coatPrices: COAT_PRICES,
    ownedItems: items.map((row) => row.item),
    itemPrices: ITEM_PRICES,
  };
}

export const shopRoutes = new Hono<Env>();

shopRoutes.get("/wallet", async (c) => c.json(await wallet(c.var.db, c.var.userId)));

/** Buys whatever isn't owned yet, all or nothing. Buying twice is the same as buying once. */
async function buy(db: Database, userId: string, now: Date, ids: string[]) {
  if (!ids.every((id) => Object.hasOwn(PRICES, id))) {
    throw new ApiError(404, "not_found", "That item isn't for sale");
  }
  return db.tx(async (sql) => {
    await lockUser(sql, userId);
    const before = await wallet(sql, userId);
    const owned = new Set([...before.ownedCoats, ...before.ownedItems]);
    const wanted = ids.filter((id) => !owned.has(id));
    if (before.coins < wanted.reduce((total, id) => total + PRICES[id]!, 0)) {
      throw new ApiError(409, "not_enough_coins", "Not enough coins yet");
    }
    for (const id of wanted) {
      await sql.query(
        `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
         VALUES ($1, $2, $3, 'purchase', $4, $5)`,
        [randomUUID(), userId, -PRICES[id]!, utcDay(now), now.toISOString()],
      );
      await sql.query(
        Object.hasOwn(COAT_PRICES, id)
          ? `INSERT INTO owned_coats (user_id, coat) VALUES ($1, $2)`
          : `INSERT INTO owned_items (user_id, item) VALUES ($1, $2)`,
        [userId, id],
      );
    }
    return wallet(sql, userId);
  });
}

shopRoutes.post("/shop/coats/:coat/buy", async (c) => {
  await body(c, emptyBody);
  const coat = c.req.param("coat");
  if (!Object.hasOwn(COAT_PRICES, coat)) {
    throw new ApiError(404, "not_found", "That item isn't for sale");
  }
  return c.json(await buy(c.var.db, c.var.userId, c.var.now, [coat]));
});

shopRoutes.post("/shop/buy", async (c) => {
  const { items } = await body(c, buyBody);
  return c.json(await buy(c.var.db, c.var.userId, c.var.now, items));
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
