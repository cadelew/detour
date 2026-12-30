import { randomUUID } from "node:crypto";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { setup } from "../harness.js";

const CAMPUS_QUEST = "10000000-0000-4000-8000-000000000001";
const SHAPES_QUEST = "11000000-0000-4000-8000-000000000001";
const OUTING_IDS = [
  "11000000-0000-4000-8000-000000000022",
  "11000000-0000-4000-8000-000000000023",
  "11000000-0000-4000-8000-000000000024",
  "11000000-0000-4000-8000-000000000025",
  "11000000-0000-4000-8000-000000000026",
  "11000000-0000-4000-8000-000000000027",
  "11000000-0000-4000-8000-000000000028",
] as const;
const OUTING_TITLES = [
  "Album-cover photo walk",
  "Borrow a new view",
  "Pocket picnic",
  "Window-seat sketch",
  "Pocket field guide",
  "Same sidewalk, new rules",
  "Three outdoor sits",
] as const;
const DEFAULT_NOW = new Date("2027-01-15T18:00:00.000Z");
const CATEGORIES = ["outdoors", "culture", "creative", "food", "social", "sports"] as const;

type Harness = Awaited<ReturnType<typeof setup>>;
type QuestWire = {
  id: string;
  title: string;
  category: string;
  place: string;
  lat: number | null;
  lng: number | null;
  minutes: number;
  totalMinutes: number;
  distanceM: number | null;
  costCents: number;
  stepFree: boolean;
};

let ctx: Harness;

async function json(
  token: string,
  method: string,
  path: string,
  body?: unknown,
  key?: string,
  catalog?: string,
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
  if (catalog) {
    headers["X-Detour-Catalog"] = catalog;
  }
  const response = await ctx.app.request(`/v1${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}

async function saveAnywhere(
  token: string,
  overrides: Record<string, unknown> = {},
): Promise<void> {
  const me = await json(token, "GET", "/me");
  const saved = await json(token, "PUT", "/me", {
    ...me.body.profile,
    origin: "anywhere",
    interests: ["outdoors", "culture", "creative", "food", "social"],
    minutes: 60,
    budgetCents: 1500,
    radiusM: 2000,
    stepFree: false,
    ...overrides,
  });
  expect(saved.status).toBe(200);
}

beforeEach(async () => {
  ctx = await setup(DEFAULT_NOW);
});

afterEach(async () => {
  await ctx.db.close();
});

describe("portable catalog", () => {
  it("returns three default choices including Find three shapes", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token, { interests: ["outdoors", "culture", "creative"] });

    const today = await json(alex.token, "GET", "/today");
    expect(today.status).toBe(200);
    expect(today.body.quests).toHaveLength(3);
    expect(today.body.quests.every((quest: QuestWire) => quest.costCents === 0)).toBe(true);
    expect(today.body.quests.every((quest: QuestWire) => quest.lat === null)).toBe(true);
    expect(today.body.quests.every((quest: QuestWire) => quest.lng === null)).toBe(true);
    expect(today.body.quests.every((quest: QuestWire) => quest.distanceM === null)).toBe(true);
    expect(today.body.quests.every((quest: QuestWire) => quest.place === "Anywhere")).toBe(true);

    const catalog = await json(alex.token, "GET", "/quests");
    expect(catalog.status).toBe(200);
    expect(catalog.body.quests.length).toBeGreaterThanOrEqual(3);
    expect(catalog.body.quests.length).toBeLessThanOrEqual(50);
    const shapes = catalog.body.quests.find((quest: QuestWire) => quest.id === SHAPES_QUEST);
    expect(shapes).toMatchObject({
      id: SHAPES_QUEST,
      title: "Find three shapes",
      category: "creative",
      place: "Anywhere",
      lat: null,
      lng: null,
      distanceM: null,
      minutes: 15,
      totalMinutes: 15,
      costCents: 0,
      stepFree: true,
    });
    expect(catalog.body.quests.some((quest: QuestWire) => quest.id === CAMPUS_QUEST)).toBe(false);
    expect(today.body.quests.some((quest: QuestWire) => OUTING_TITLES.includes(quest.title as (typeof OUTING_TITLES)[number]))).toBe(
      true,
    );
  });

  it("adds memorable portable outings without dropping 15-minute choices", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token, {
      interests: ["outdoors", "culture", "creative", "food", "social"],
      minutes: 120,
    });

    const catalog = await json(alex.token, "GET", "/quests");
    const quests = catalog.body.quests as QuestWire[];
    expect(quests.length).toBe(28);
    for (const [index, id] of OUTING_IDS.entries()) {
      const outing = quests.find((quest) => quest.id === id);
      expect(outing).toMatchObject({
        id,
        title: OUTING_TITLES[index],
        place: "Anywhere",
        lat: null,
        lng: null,
        distanceM: null,
        costCents: 0,
      });
      expect(outing?.minutes).toBeGreaterThanOrEqual(30);
    }
    expect(quests.some((quest) => quest.id === SHAPES_QUEST && quest.minutes === 15)).toBe(true);
    expect(quests.filter((quest) => quest.minutes <= 15).length).toBeGreaterThanOrEqual(3);
  });

  it("seeds at least two solo activities per category and options for every window", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token, {
      interests: ["outdoors", "culture", "creative", "food", "social"],
      minutes: 120,
    });

    const catalog = await json(alex.token, "GET", "/quests");
    const quests = catalog.body.quests as QuestWire[];
    for (const category of CATEGORIES) {
      expect(quests.filter((quest) => quest.category === category).length).toBeGreaterThanOrEqual(2);
    }
    expect(quests.some((quest) => quest.costCents === 0 && quest.stepFree && quest.minutes <= 15)).toBe(
      true,
    );

    for (const minutes of [15, 30, 60, 120]) {
      await saveAnywhere(alex.token, { minutes, interests: ["outdoors", "culture", "creative"] });
      const windowed = await json(alex.token, "GET", "/quests");
      expect(windowed.body.quests.length).toBeGreaterThanOrEqual(3);
      expect(
        windowed.body.quests.every((quest: QuestWire) => quest.totalMinutes <= minutes),
      ).toBe(true);
    }
  });

  it("uses portable mode when the catalog header is anywhere", async () => {
    const alex = await ctx.login("alex");
    const catalog = await json(alex.token, "GET", "/quests", undefined, undefined, "anywhere");
    expect(catalog.status).toBe(200);
    expect(catalog.body.quests.some((quest: QuestWire) => quest.id === SHAPES_QUEST)).toBe(true);
    expect(catalog.body.quests.some((quest: QuestWire) => quest.id === CAMPUS_QUEST)).toBe(false);
    expect(catalog.body.quests[0].lat).toBeNull();

    const me = await json(alex.token, "GET", "/me");
    expect(me.body.profile.origin).toBe("campus");
  });

  it("keeps headerless campus origin on the legacy catalog", async () => {
    const alex = await ctx.login("alex");
    const catalog = await json(alex.token, "GET", "/quests");
    expect(catalog.body.quests.some((quest: QuestWire) => quest.id === CAMPUS_QUEST)).toBe(true);
    expect(catalog.body.quests.some((quest: QuestWire) => quest.id === SHAPES_QUEST)).toBe(false);
    const campus = catalog.body.quests.find((quest: QuestWire) => quest.id === CAMPUS_QUEST);
    expect(campus.lat).toBeTypeOf("number");
    expect(campus.distanceM).toBeTypeOf("number");
  });

  it("ignores radius in portable mode and rejects ineligible ids", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token, { radiusM: 100 });
    const tight = await json(alex.token, "GET", "/quests");
    await saveAnywhere(alex.token, { radiusM: 5000 });
    const wide = await json(alex.token, "GET", "/quests");
    expect(tight.body.quests.map((quest: QuestWire) => quest.id)).toEqual(
      wide.body.quests.map((quest: QuestWire) => quest.id),
    );

    const campus = await json(alex.token, "GET", `/quests/${CAMPUS_QUEST}`);
    expect(campus.status).toBe(409);
    expect(campus.body.error.code).toBe("unavailable");

    const missing = await json(alex.token, "GET", "/quests/11000000-0000-4000-8000-000000009999");
    expect(missing.status).toBe(404);
  });
});

describe("portable sessions, XP, and recap", () => {
  it("carries null coordinates through accept, replay, and completion", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token);
    const key = randomUUID();
    const accepted = await json(alex.token, "POST", `/quests/${SHAPES_QUEST}/accept`, {}, key);
    expect(accepted.status).toBe(200);
    expect(accepted.body.quest).toMatchObject({
      id: SHAPES_QUEST,
      lat: null,
      lng: null,
      distanceM: null,
      place: "Anywhere",
      totalMinutes: 15,
    });

    const replay = await json(alex.token, "POST", `/quests/${SHAPES_QUEST}/accept`, {}, key);
    expect(replay.status).toBe(200);
    expect(replay.body.id).toBe(accepted.body.id);
    expect(replay.body.quest.lat).toBeNull();

    const done = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(done.status).toBe(200);
    expect(done.body.memory.place).toBe("Anywhere");
    expect(done.body.memory.xpAwarded).toBe(50);
    expect(done.body.memory.questId).toBe(SHAPES_QUEST);

    const recap = await json(alex.token, "GET", "/recap");
    expect(recap.body).toMatchObject({
      month: "2027-01",
      count: 1,
      xp: 50,
      topCategory: "creative",
    });
  });

  it("caps portable XP on the UTC day and resets at midnight Z", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token);

    ctx.setNow(new Date("2027-01-15T23:50:00.000Z"));
    const first = await json(alex.token, "POST", `/quests/${SHAPES_QUEST}/accept`, {}, randomUUID());
    const firstDone = await json(alex.token, "POST", `/sessions/${first.body.id}/complete`, {
      method: "self",
    });
    expect(firstDone.body.memory.xpAwarded).toBe(50);

    ctx.setNow(new Date("2027-01-15T23:55:00.000Z"));
    const second = await json(alex.token, "POST", `/quests/${SHAPES_QUEST}/accept`, {}, randomUUID());
    const secondDone = await json(alex.token, "POST", `/sessions/${second.body.id}/complete`, {
      method: "self",
    });
    expect(secondDone.body.memory.xpAwarded).toBe(0);
    expect(secondDone.body.totalXP).toBe(50);

    ctx.setNow(new Date("2027-01-16T00:00:00.000Z"));
    const third = await json(alex.token, "POST", `/quests/${SHAPES_QUEST}/accept`, {}, randomUUID());
    const thirdDone = await json(alex.token, "POST", `/sessions/${third.body.id}/complete`, {
      method: "self",
    });
    expect(thirdDone.body.memory.xpAwarded).toBe(50);
    expect(thirdDone.body.totalXP).toBe(100);

    const days = await ctx.db.query<{ day: string }>(
      `SELECT berkeley_day::text AS day FROM xp_ledger WHERE user_id = $1 ORDER BY created_at ASC`,
      [alex.id],
    );
    expect(days.map((row) => row.day.slice(0, 10))).toEqual([
      "2027-01-15",
      "2027-01-15",
      "2027-01-16",
    ]);
  });

  it("groups portable recap by the UTC month", async () => {
    const alex = await ctx.login("alex");
    await saveAnywhere(alex.token);
    ctx.setNow(new Date("2027-02-01T07:00:00.000Z"));
    const renewed = await ctx.login("alex");
    await saveAnywhere(renewed.token);

    const accepted = await json(renewed.token, "POST", `/quests/${SHAPES_QUEST}/accept`, {}, randomUUID());
    await json(renewed.token, "POST", `/sessions/${accepted.body.id}/complete`, { method: "self" });

    const portable = await json(renewed.token, "GET", "/recap");
    expect(portable.body).toMatchObject({ month: "2027-02", count: 1, xp: 50 });

    const me = await json(renewed.token, "GET", "/me");
    await json(renewed.token, "PUT", "/me", { ...me.body.profile, origin: "campus" });
    const legacy = await json(renewed.token, "GET", "/recap");
    expect(legacy.body.month).toBe("2027-01");
    expect(legacy.body.count).toBe(1);
  });

  it("keeps an old campus session after switching to portable mode", async () => {
    const alex = await ctx.login("alex");
    const key = randomUUID();
    const accepted = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, key);
    expect(accepted.status).toBe(200);
    expect(accepted.body.quest.lat).toBeTypeOf("number");

    await saveAnywhere(alex.token);
    const today = await json(alex.token, "GET", "/today");
    expect(today.body.active.id).toBe(accepted.body.id);
    expect(today.body.active.quest.id).toBe(CAMPUS_QUEST);
    expect(today.body.active.quest.lat).toBeTypeOf("number");
    expect(today.body.quests.every((quest: QuestWire) => quest.lat === null)).toBe(true);

    const replay = await json(alex.token, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, key);
    expect(replay.status).toBe(200);
    expect(replay.body.id).toBe(accepted.body.id);

    const blocked = await json(
      alex.token,
      "POST",
      `/quests/${SHAPES_QUEST}/accept`,
      {},
      randomUUID(),
    );
    expect(blocked.status).toBe(409);
    expect(blocked.body.error.code).toBe("active_session");

    const done = await json(alex.token, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(done.status).toBe(200);
    expect(done.body.memory.questId).toBe(CAMPUS_QUEST);
    expect(done.body.totalXP).toBe(50);

    const memories = await json(alex.token, "GET", "/memories");
    expect(memories.body.memories).toHaveLength(1);
  });
});
