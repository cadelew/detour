import { randomUUID } from "node:crypto";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { setup } from "../harness.js";
import { ORIGINS, pointNorthOf } from "../../src/quests/geo.js";

const CAMPUS_QUEST = "10000000-0000-4000-8000-000000000001";
const DEFAULT_NOW = new Date("2027-01-15T18:00:00.000Z");

type Harness = Awaited<ReturnType<typeof setup>>;

let ctx: Harness;

async function json(
  token: string,
  method: string,
  path: string,
  body?: unknown,
  key?: string,
): Promise<{ status: number; body: any }> {
  const headers: Record<string, string> = {
    Authorization: `Bearer ${token}`,
  };
  if (body !== undefined) {
    headers["Content-Type"] = "application/json";
  }
  if (key) {
    headers["Idempotency-Key"] = key;
  }
  const response = await ctx.app.request(`/v1${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}

async function insertInstance(options: {
  id: string;
  templateId: string;
  lat: number;
  lng: number;
  minutes?: number;
  costCents?: number;
  category?: string;
  minParty?: number;
  maxParty?: number;
  stepFree?: boolean;
  safe?: boolean;
  visible?: boolean;
  validFrom?: string;
  validTo?: string | null;
  title?: string;
}): Promise<void> {
  await ctx.db.query(
    `INSERT INTO quest_templates (
       id, title, description, category, minutes, cost_cents, min_party, max_party, step_free, safety, xp
     ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)`,
    [
      options.templateId,
      options.title ?? "Fixture quest",
      "Fixture description for ranking tests.",
      options.category ?? "outdoors",
      options.minutes ?? 15,
      options.costCents ?? 0,
      options.minParty ?? 1,
      options.maxParty ?? 4,
      options.stepFree ?? true,
      "Stay on public paths.",
      50,
    ],
  );
  await ctx.db.query(
    `INSERT INTO quest_instances (
       id, template_id, place, lat, lng, safe, visible, valid_from, valid_to
     ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)`,
    [
      options.id,
      options.templateId,
      "Fixture place",
      options.lat,
      options.lng,
      options.safe ?? true,
      options.visible ?? true,
      options.validFrom ?? "2026-01-01T00:00:00.000Z",
      options.validTo ?? null,
    ],
  );
}

beforeEach(async () => {
  ctx = await setup(DEFAULT_NOW);
});

afterEach(async () => {
  await ctx.db.close();
});

describe("quest discovery", () => {
  it("returns at least three default Today options including the free campus seed", async () => {
    const alex = await ctx.login("alex");
    const today = await json(alex.token, "GET", "/today");
    expect(today.status).toBe(200);
    expect(today.body.quests.length).toBeGreaterThanOrEqual(3);
    expect(today.body.quests.length).toBeLessThanOrEqual(3);
    expect(today.body.active).toBeNull();
    expect(today.body.totalXP).toBe(0);
    expect(today.body.quests.some((quest: { costCents: number }) => quest.costCents === 0)).toBe(true);

    const catalog = await json(alex.token, "GET", "/quests");
    expect(catalog.status).toBe(200);
    expect(catalog.body.quests.length).toBeGreaterThanOrEqual(3);
    expect(catalog.body.quests.length).toBeLessThanOrEqual(50);
    expect(catalog.body.quests.some((quest: { id: string }) => quest.id === CAMPUS_QUEST)).toBe(true);
    const campus = catalog.body.quests.find((quest: { id: string }) => quest.id === CAMPUS_QUEST);
    expect(campus).toMatchObject({
      id: CAMPUS_QUEST,
      category: "outdoors",
      minutes: 15,
      xp: 25,
      costCents: 0,
      lat: ORIGINS.campus.lat,
      lng: ORIGINS.campus.lng,
      distanceM: 0,
    });

    const detail = await json(alex.token, "GET", `/quests/${CAMPUS_QUEST}`);
    expect(detail.status).toBe(200);
    expect(detail.body.id).toBe(CAMPUS_QUEST);
  });

  it("returns 409 when a visible quest is no longer eligible", async () => {
    const alex = await ctx.login("alex");
    const far = await json(alex.token, "GET", "/quests/10000000-0000-4000-8000-000000000017");
    expect(far.status).toBe(409);
    expect(far.body.error.code).toBe("unavailable");
  });

  it("applies the same Haversine radius boundary used by ranking", async () => {
    const alex = await ctx.login("alex");
    const me = await json(alex.token, "GET", "/me");
    const saved = await json(alex.token, "PUT", "/me", { ...me.body.profile, minutes: 120 });
    expect(saved.status).toBe(200);

    const inside = pointNorthOf(ORIGINS.campus.lat, ORIGINS.campus.lng, 1999);
    const outside = pointNorthOf(ORIGINS.campus.lat, ORIGINS.campus.lng, 2001);
    await insertInstance({
      id: "10000000-0000-4000-8000-000000000701",
      templateId: "20000000-0000-4000-8000-000000000701",
      lat: inside.lat,
      lng: inside.lng,
      minutes: 10,
    });
    await insertInstance({
      id: "10000000-0000-4000-8000-000000000702",
      templateId: "20000000-0000-4000-8000-000000000702",
      lat: outside.lat,
      lng: outside.lng,
      minutes: 10,
    });

    const catalog = await json(alex.token, "GET", "/quests");
    const ids = catalog.body.quests.map((quest: { id: string }) => quest.id);
    expect(ids).toContain("10000000-0000-4000-8000-000000000701");
    expect(ids).not.toContain("10000000-0000-4000-8000-000000000702");
  });
});

describe("sessions, ledger, and journal", () => {
  it("replays the same accept key and rejects a reused key for another quest", async () => {
    const alex = await ctx.login("alex");
    const key = randomUUID();
    const first = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, key);
    expect(first.status).toBe(200);
    const replay = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, key);
    expect(replay.status).toBe(200);
    expect(replay.body.id).toBe(first.body.id);

    const other = await json(
      alex.token,
      "POST",
      "/quests/10000000-0000-4000-8000-000000000002/accept",
      {},
      key,
    );
    expect(other.status).toBe(409);
    expect(other.body.error.code).toBe("key_reused");
  });

  it("allows only one active session and omits abandoned sessions from Today", async () => {
    const alex = await ctx.login("alex");
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    expect(accepted.status).toBe(200);

    const blocked = await json(
      alex.token,
      "POST",
      "/quests/10000000-0000-4000-8000-000000000002/accept",
      {},
      randomUUID(),
    );
    expect(blocked.status).toBe(409);
    expect(blocked.body.error.code).toBe("active_session");

    const today = await json(alex.token, "GET", "/today");
    expect(today.body.active.id).toBe(accepted.body.id);

    const abandoned = await json(alex.token, "DELETE", `/sessions/${accepted.body.id}`);
    expect(abandoned.status).toBe(200);
    const again = await json(alex.token, "DELETE", `/sessions/${accepted.body.id}`);
    expect(again.status).toBe(200);

    const after = await json(alex.token, "GET", "/today");
    expect(after.body.active).toBeNull();
  });

  it("completes once, awards XP once, and returns the same memory on retry", async () => {
    const alex = await ctx.login("alex");
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const first = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(first.status).toBe(200);
    expect(first.body.memory.xpAwarded).toBe(25);
    expect(first.body.totalXP).toBe(25);
    expect(first.body.memory.questId).toBe(CAMPUS_QUEST);

    const retry = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(retry.status).toBe(200);
    expect(retry.body.memory.id).toBe(first.body.memory.id);
    expect(retry.body.totalXP).toBe(25);

    const closed = await json(alex.token, "DELETE", `/sessions/${accepted.body.id}`);
    expect(closed.status).toBe(409);
    expect(closed.body.error.code).toBe("closed");

    const memories = await json(alex.token, "GET", "/memories");
    expect(memories.body.memories).toHaveLength(1);
    const recap = await json(alex.token, "GET", "/recap");
    expect(recap.body).toMatchObject({
      month: "2027-01",
      count: 1,
      xp: 25,
      topCategory: "outdoors",
    });
  });

  it("caps XP for the same instance on one Berkeley day and resets after midnight", async () => {
    const alex = await ctx.login("alex");
    ctx.setNow(new Date("2027-01-16T07:50:00.000Z"));
    const first = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const firstDone = await json(alex.token, "POST", `/sessions/${first.body.id}/complete`, {
      method: "self",
    });
    expect(firstDone.body.memory.xpAwarded).toBe(25);

    ctx.setNow(new Date("2027-01-16T07:55:00.000Z"));
    const second = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const secondDone = await json(alex.token, "POST", `/sessions/${second.body.id}/complete`, {
      method: "self",
    });
    expect(secondDone.body.memory.xpAwarded).toBe(0);
    expect(secondDone.body.totalXP).toBe(25);

    ctx.setNow(new Date("2027-01-16T08:00:00.000Z"));
    const third = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const thirdDone = await json(alex.token, "POST", `/sessions/${third.body.id}/complete`, {
      method: "self",
    });
    expect(thirdDone.body.memory.xpAwarded).toBe(25);
    expect(thirdDone.body.totalXP).toBe(50);
  });

  it("pays coins once, sells a coat once, and refuses coats you don't own", async () => {
    const alex = await ctx.login("alex");
    const wear = (coat: string) =>
      json(alex.token, "PUT", "/me/alien", { alien: "sunny", coat, name: "Pip" });
    expect((await wear("moss")).status).toBe(200);
    expect((await wear("grape")).body.error.code).toBe("not_owned");

    const poor = await json(alex.token, "POST", "/shop/coats/bubblegum/buy", {});
    expect(poor.body.error.code).toBe("not_enough_coins");

    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const path = `/sessions/${accepted.body.id}/complete`;
    const done = await json(alex.token, "POST", path, { method: "self" });
    // A first detour always covers the cheapest coat, plus nothing for the retry.
    expect(done.body.coinsAwarded).toBeGreaterThanOrEqual(60);
    expect((await json(alex.token, "POST", path, { method: "self" })).body.coinsAwarded).toBe(0);
    const coins = done.body.coinsAwarded;

    // Already wearing moss, so it is owned and buying it costs nothing.
    expect((await json(alex.token, "POST", "/shop/coats/moss/buy", {})).body.coins).toBe(coins);
    await ctx.db.query(
      `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
       VALUES ($1, $2, 100, 'quest', '2027-01-01', now())`,
      [randomUUID(), alex.id],
    );
    const bought = await json(alex.token, "POST", "/shop/coats/grape/buy", {});
    expect(bought.body.coins).toBe(coins + 100 - 120);
    expect(bought.body.ownedCoats).toEqual(["original", "grape", "moss"]);
    expect((await json(alex.token, "POST", "/shop/coats/grape/buy", {})).body.coins).toBe(coins + 100 - 120);
    expect((await wear("grape")).status).toBe(200);
  });

  it("rejects completing an expired session", async () => {
    const alex = await ctx.login("alex");
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    ctx.setNow(new Date(DEFAULT_NOW.getTime() + 2 * 60 * 60 * 1000 + 1000));
    const expired = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(expired.status).toBe(410);
    expect(expired.body.error.code).toBe("expired");
  });

  it("returns an existing memory even after the session expiry", async () => {
    const alex = await ctx.login("alex");
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const done = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    ctx.setNow(new Date(DEFAULT_NOW.getTime() + 3 * 60 * 60 * 1000));
    const replay = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(replay.status).toBe(200);
    expect(replay.body.memory.id).toBe(done.body.memory.id);
  });
});

describe("authorization and isolation", () => {
  it("conceals another user's session and recap", async () => {
    const alex = await ctx.login("alex");
    const sam = await ctx.login("sam");
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, { method: "self" });

    const stolenComplete = await json(sam.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(stolenComplete.status).toBe(404);
    const stolenAbandon = await json(sam.token, "DELETE", `/sessions/${accepted.body.id}`);
    expect(stolenAbandon.status).toBe(404);

    const samMemories = await json(sam.token, "GET", "/memories");
    expect(samMemories.body.memories).toEqual([]);
    const samRecap = await json(sam.token, "GET", "/recap");
    expect(samRecap.body).toEqual({
      month: "2027-01",
      count: 0,
      xp: 0,
      topCategory: null,
    });
    const alexRecap = await json(alex.token, "GET", "/recap");
    expect(alexRecap.body.count).toBe(1);
  });
});

describe("idempotency and concurrency", () => {
  it("serializes parallel accepts with the same key onto one session", async () => {
    const alex = await ctx.login("alex");
    const key = randomUUID();
    const [a, b] = await Promise.all([
      json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, key),
      json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, key),
    ]);
    expect(a.status).toBe(200);
    expect(b.status).toBe(200);
    expect(a.body.id).toBe(b.body.id);
  });

  it("lets only one of two parallel accepts with different keys succeed", async () => {
    const alex = await ctx.login("alex");
    const [a, b] = await Promise.all([
      json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID()),
      json(
        alex.token,
        "POST",
        "/quests/10000000-0000-4000-8000-000000000002/accept",
        {},
        randomUUID(),
      ),
    ]);
    const statuses = [a.status, b.status].sort();
    expect(statuses).toEqual([200, 409]);
    const conflict = a.status === 409 ? a : b;
    expect(conflict.body.error.code).toBe("active_session");
  });

  it("creates one memory and one award for parallel completion retries", async () => {
    const alex = await ctx.login("alex");
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    const [a, b] = await Promise.all([
      json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, { method: "self" }),
      json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, { method: "self" }),
    ]);
    expect(a.status).toBe(200);
    expect(b.status).toBe(200);
    expect(a.body.memory.id).toBe(b.body.memory.id);
    expect(a.body.totalXP).toBe(25);
    expect(b.body.totalXP).toBe(25);
    const memories = await json(alex.token, "GET", "/memories");
    expect(memories.body.memories).toHaveLength(1);
  });
});
