import { randomUUID } from "node:crypto";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import {
  addDays,
  daysToFreeze,
  effectiveToday,
  friendStreak,
  localDay,
  summarize,
  type StreakDay,
} from "../../src/quests/streak.js";
import { setup } from "../harness.js";

const CAMPUS_QUEST = "10000000-0000-4000-8000-000000000001";
const NOW = new Date("2027-01-15T18:00:00.000Z");
const TODAY = "2027-01-15";

const quest = (day: string): StreakDay => ({ day, kind: "quest" });
const freeze = (day: string): StreakDay => ({ day, kind: "freeze" });

describe("friend streak", () => {
  const since = new Date("2027-01-01T12:00:00Z");
  const side = (today: string, ...days: StreakDay[]) => ({ today, days });

  it("lasts until both have run out of day", () => {
    const you = side("2027-01-12", quest("2027-01-10"), quest("2027-01-11"));
    // It is still the 11th for them.
    const them = side("2027-01-11", quest("2027-01-10"));
    expect(friendStreak(you, them, since)).toMatchObject({ current: 1, today: "2027-01-11" });
    expect(friendStreak(you, { ...them, today: "2027-01-12" }, since)).toMatchObject({ current: 0, longest: 1 });
  });

  it("holds on a freeze from either side and grows only when both go", () => {
    const you = side("2027-01-12", quest("2027-01-10"), freeze("2027-01-11"), quest("2027-01-12"));
    const them = side("2027-01-12", quest("2027-01-10"), quest("2027-01-11"), quest("2027-01-12"));
    expect(friendStreak(you, them, since)).toMatchObject({ current: 2, youDone: true, theyDone: true });
  });
});

describe("streak dates", () => {
  it("reads the day in the phone's zone, and UTC when the zone is no good", () => {
    const now = new Date("2027-01-16T05:30:00.000Z");
    expect(localDay(now, "America/Los_Angeles")).toBe("2027-01-15");
    expect(localDay(now, "Asia/Tokyo")).toBe("2027-01-16");
    for (const zone of [null, undefined, "", "Mars/Olympus", "x".repeat(500)]) {
      expect(localDay(now, zone)).toBe("2027-01-16");
    }
  });

  it("crosses months, years, leap days and clock changes", () => {
    expect(addDays("2027-01-31", 1)).toBe("2027-02-01");
    expect(addDays("2026-12-31", 1)).toBe("2027-01-01");
    expect(addDays("2028-02-28", 1)).toBe("2028-02-29");
    // US clocks spring forward on 2027-03-14 and fall back on 2027-11-07.
    expect(localDay(new Date("2027-03-14T07:59:00Z"), "America/Los_Angeles")).toBe("2027-03-13");
    expect(localDay(new Date("2027-03-15T07:00:00Z"), "America/Los_Angeles")).toBe("2027-03-15");
    for (const edge of ["2027-03-13", "2027-11-06", "2026-12-31"]) {
      const days = [quest(edge), quest(addDays(edge, 1)), quest(addDays(edge, 2))];
      expect(summarize(days, addDays(edge, 2)).current).toBe(3);
    }
  });

  it("stays alive through the next day and ends after that", () => {
    const days = [quest("2027-01-13"), quest("2027-01-14")];
    expect(summarize(days, "2027-01-14")).toEqual({ current: 2, longest: 2, doneToday: true });
    expect(summarize(days, "2027-01-15")).toEqual({ current: 2, longest: 2, doneToday: false });
    expect(summarize(days, "2027-01-16")).toEqual({ current: 0, longest: 2, doneToday: false });
    expect(summarize([], TODAY)).toEqual({ current: 0, longest: 0, doneToday: false });
  });

  it("keeps a run over frozen days without counting them, and remembers the longest", () => {
    const days = [
      quest("2027-01-01"),
      quest("2027-01-02"),
      freeze("2027-01-03"),
      quest("2027-01-04"),
      quest("2027-01-10"),
    ];
    expect(summarize(days, "2027-01-10")).toEqual({ current: 1, longest: 3, doneToday: true });
    expect(summarize(days.slice(0, 3), "2027-01-04")).toEqual({ current: 2, longest: 2, doneToday: false });
  });

  it("freezes a gap only when it can cover all of it", () => {
    const days = [quest("2026-12-30")];
    expect(daysToFreeze(days, 2, "2026-12-31")).toEqual([]);
    expect(daysToFreeze(days, 2, "2027-01-02")).toEqual(["2026-12-31", "2027-01-01"]);
    expect(daysToFreeze(days, 1, "2027-01-02")).toEqual([]);
    expect(daysToFreeze([], 2, TODAY)).toEqual([]);
  });

  it("treats a later stored day as today", () => {
    expect(effectiveToday([quest("2027-01-16")], TODAY)).toBe("2027-01-16");
    expect(effectiveToday([quest("2027-01-14")], TODAY)).toBe(TODAY);
  });
});

describe("streak API", () => {
  let ctx: Awaited<ReturnType<typeof setup>>;
  let user: { token: string; id: string };

  async function request(method: string, path: string, body?: unknown, zone?: string) {
    const response = await ctx.app.request(`/v1${path}`, {
      method,
      headers: {
        Authorization: `Bearer ${user.token}`,
        "Idempotency-Key": randomUUID(),
        ...(body === undefined ? {} : { "Content-Type": "application/json" }),
        ...(zone ? { "X-Detour-Timezone": zone } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: response.status, body: (await response.json()) as any };
  }

  const status = async (zone?: string) => (await request("GET", "/streak", undefined, zone)).body;
  const buy = (body: unknown = {}) => request("POST", "/shop/freeze/buy", body);

  async function complete(zone?: string) {
    const accepted = await request("POST", `/quests/${CAMPUS_QUEST}/accept`, {});
    const path = `/sessions/${accepted.body.id}/complete`;
    const done = await request("POST", path, { method: "self" }, zone);
    expect(done.status).toBe(200);
    return { ...done.body, replay: () => request("POST", path, { method: "self" }, zone) };
  }

  /** Quest days ending `ago` days before today. */
  async function seed(count: number, ago = 1) {
    for (let i = 0; i < count; i += 1) {
      await ctx.db.query(`INSERT INTO streak_days (user_id, day, kind) VALUES ($1, $2, 'quest')`, [
        user.id,
        addDays(TODAY, -ago - i),
      ]);
    }
  }

  const holdFreezes = (count: number) =>
    ctx.db.query(`UPDATE users SET streak_freezes = $2 WHERE id = $1`, [user.id, count]);

  async function ledger(reason: string) {
    const rows = await ctx.db.query<{ amount: number }>(
      `SELECT amount AS amount FROM coin_ledger WHERE user_id = $1 AND reason = $2`,
      [user.id, reason],
    );
    return rows.map((row) => row.amount);
  }

  const give = (coins: number) =>
    ctx.db.query(
      `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
       VALUES ($1, $2, $3, 'quest', '2027-01-01', now())`,
      [randomUUID(), user.id, coins],
    );

  beforeEach(async () => {
    ctx = await setup(NOW);
    user = await ctx.login("alex");
  });

  afterEach(async () => {
    await ctx.db.close();
  });

  it("starts on the first detour and counts a day once", async () => {
    expect(await status()).toEqual({
      current: 0,
      longest: 0,
      doneToday: false,
      today: TODAY,
      freezes: 1,
      maxFreezes: 2,
      freezePrice: 50,
      days: [],
      nextMilestone: { days: 3, coins: 20 },
    });

    const first = await complete();
    expect(first.streak).toEqual({ current: 1, extended: true, milestoneCoins: 0, freezeEarned: false });
    // The same quest again pays no XP but is still a completion.
    const second = await complete();
    expect(second.memory.xpAwarded).toBe(0);
    expect(second.streak).toEqual({ current: 1, extended: false, milestoneCoins: 0, freezeEarned: false });
    expect(await status()).toMatchObject({
      current: 1,
      longest: 1,
      doneToday: true,
      days: [{ day: TODAY, kind: "quest" }],
    });

    ctx.setNow(new Date("2027-01-16T10:00:00Z"));
    user = await ctx.login("alex");
    expect(await status()).toMatchObject({ current: 1, doneToday: false });
    expect((await complete()).streak).toMatchObject({ current: 2, extended: true });
  });

  it("uses the phone's day late in the evening, and keeps it after travelling west", async () => {
    ctx.setNow(new Date("2027-01-16T05:00:00Z"));
    user = await ctx.login("alex");
    await complete("America/Los_Angeles");
    expect(await status("America/Los_Angeles")).toMatchObject({ today: TODAY, doneToday: true });

    await complete("Asia/Tokyo");
    expect(await status("America/Los_Angeles")).toMatchObject({
      today: "2027-01-16",
      current: 2,
      doneToday: true,
    });
  });

  it("spends a freeze on a missed day", async () => {
    await seed(2, 2);
    expect(await status()).toMatchObject({ current: 2, freezes: 0, doneToday: false });
    expect((await status()).days.at(-1)).toEqual({ day: "2027-01-14", kind: "freeze" });
    expect((await complete()).streak).toMatchObject({ current: 3, milestoneCoins: 20 });
  });

  it("settles a missed day before recording a completion", async () => {
    await seed(1, 2);
    expect((await complete()).streak).toMatchObject({ current: 2, extended: true });
  });

  it("leaves freezes alone when the gap is too big", async () => {
    await seed(4, 4);
    await holdFreezes(2);
    expect(await status()).toMatchObject({ current: 0, longest: 4, freezes: 2 });
    expect((await complete()).streak).toMatchObject({ current: 1, extended: true });
    expect(await status()).toMatchObject({ current: 1, longest: 4, freezes: 2 });
  });

  it("pays a milestone once, and a replay changes nothing", async () => {
    await seed(2);
    const done = await complete();
    expect(done.streak).toEqual({ current: 3, extended: true, milestoneCoins: 20, freezeEarned: false });
    expect(done.coinsAwarded).toBe((await ledger("quest"))[0]);
    expect((await done.replay()).body.streak).toEqual({
      current: 3,
      extended: false,
      milestoneCoins: 0,
      freezeEarned: false,
    });
    await complete();
    expect(await ledger("streak")).toEqual([20]);
    expect((await status()).nextMilestone).toEqual({ days: 7, coins: 50 });
  });

  it("gives a freeze on the seventh day, up to two", async () => {
    await seed(6);
    expect((await complete()).streak).toEqual({
      current: 7,
      extended: true,
      milestoneCoins: 50,
      freezeEarned: true,
    });
    expect((await status()).freezes).toBe(2);
  });

  it("gives no freeze when already holding two", async () => {
    await seed(13);
    await holdFreezes(2);
    expect((await complete()).streak).toMatchObject({ current: 14, freezeEarned: false });
    expect((await status()).freezes).toBe(2);
  });

  it("returns only the last 120 days", async () => {
    await seed(125, 0);
    const result = await status();
    expect(result).toMatchObject({ current: 125, longest: 125 });
    expect(result.days).toHaveLength(120);
    expect(result.days.at(-1).day).toBe(TODAY);
  });

  it("sells a freeze for coins, up to two", async () => {
    expect((await buy()).body.error.code).toBe("not_enough_coins");
    expect((await buy({ extra: 1 })).status).toBe(422);
    await give(120);
    const bought = await buy();
    expect(bought.body).toMatchObject({ freezes: 2, freezePrice: 50 });
    const full = await buy();
    expect(full.status).toBe(409);
    expect(full.body.error.code).toBe("freezes_full");
    expect(await ledger("purchase")).toEqual([-50]);
  });

  it("says full before poor", async () => {
    await holdFreezes(2);
    expect((await buy()).body.error.code).toBe("freezes_full");
  });

  it("deletes streak days with the account", async () => {
    await seed(3);
    expect((await request("DELETE", "/account")).status).toBe(200);
    expect(await ctx.db.query(`SELECT 1 AS ok FROM streak_days`)).toEqual([]);
  });
});
