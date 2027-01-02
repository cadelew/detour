import { randomUUID } from "node:crypto";
import { afterEach, describe, expect, it } from "vitest";
import { placeKey } from "../src/badges.js";
import { api, json, makeUser, type Session } from "./crews/helpers.js";
import { setup } from "./harness.js";

// Friday 2027-01-15, in the week starting Monday the 11th.
const THIS_WEEK = "2027-01-12T10:00:00.000Z";
const LAST_WEEK = "2027-01-06T10:00:00.000Z";

type Badge = { id: string; kind: string; title: string; earnedAt: string | null; have: number; need: number };
type Race = {
  endsAt: string;
  standings: { id: string; handle: string; alien: unknown; score: number; categories: number; quests: number; you: boolean }[];
  champions: string[];
};

describe("place names", () => {
  it("are read loosely, and Anywhere is nowhere", () => {
    expect(placeKey("  Sather   GATE ")).toBe(placeKey("Sather Gate"));
    expect(placeKey(" anywhere ")).toBeNull();
    expect(placeKey("")).toBeNull();
  });
});

describe("badges and most adventurous", () => {
  let h: Awaited<ReturnType<typeof setup>>;
  afterEach(async () => {
    await h.db.close();
  });

  async function boot() {
    h = await setup();
    return h.login("alex");
  }

  const template = (quest: number) => `21000000-0000-4000-8000-${String(quest).padStart(12, "0")}`;

  /** A completion written straight to the database. `quest` picks which seeded quest it was. */
  async function done(who: Session, category: string, place: string, at = THIS_WEEK, xp = 50, quest = 1): Promise<void> {
    const session = randomUUID();
    const instance = "10000000-0000-4000-8000-000000000001";
    await h.db.query(
      `INSERT INTO quest_sessions (id, user_id, instance_id, snapshot, accepted_at, expires_at, status, idempotency_key)
       VALUES ($1, $2, $3, '{}'::jsonb, $4, $4, 'completed', $5)`,
      [session, who.id, instance, at, randomUUID()],
    );
    await h.db.query(
      `INSERT INTO quest_completions (id, user_id, session_id, instance_id, template_id, title, category, place,
         completed_at, xp_awarded, method)
       VALUES ($1, $2, $3, $4, $9, 'Quest', $5, $6, $7, $8, 'self')`,
      [randomUUID(), who.id, session, instance, category, place, at, xp, template(quest)],
    );
  }

  async function befriend(a: Session, b: Session): Promise<void> {
    await h.db.query(
      `INSERT INTO friendships (user_a, user_b, requester_id, accepted_at, created_at)
       VALUES (LEAST($1::uuid, $2::uuid), GREATEST($1::uuid, $2::uuid), $1, now(), now())`,
      [a.id, b.id],
    );
  }

  const badges = async (who: Session) => (await json<{ badges: Badge[] }>(await api(h.app, who, "GET", "/badges"))).badges;
  const race = async (who: Session) => json<Race>(await api(h.app, who, "GET", "/adventurous"));

  async function accept(who: Session, quest: string): Promise<string> {
    const response = await h.app.request(`/v1/quests/${quest}/accept`, {
      method: "POST",
      headers: { Authorization: `Bearer ${who.token}`, "Content-Type": "application/json", "Idempotency-Key": randomUUID() },
      body: "{}",
    });
    expect(response.status).toBe(200);
    return (await json<{ id: string }>(response)).id;
  }
  const complete = async (who: Session, session: string) =>
    json<{ newBadges: Badge[] }>(await api(h.app, who, "POST", `/sessions/${session}/complete`, { method: "self" }));

  it("lists every badge in order, earned by the completion that crossed the line", async () => {
    const alex = await boot();
    const fresh = await badges(alex);
    expect(fresh.map((badge) => badge.id)).toEqual([
      "food", "creative", "culture", "social", "sports", "outdoors",
      "quests-5", "quests-12", "quests-20",
      "places-3", "places-5", "places-10",
    ]);
    expect(fresh.every((badge) => badge.earnedAt === null && badge.have === 0)).toBe(true);

    await done(alex, "food", "Sather Gate", "2027-01-01T00:00:00.000Z");
    await done(alex, "food", "sather  gate", "2027-01-02T00:00:00.000Z");
    await done(alex, "food", "Anywhere", "2027-01-03T00:00:00.000Z");
    await done(alex, "food", "Faculty Glade", "2027-01-04T00:00:00.000Z");
    expect((await badges(alex))[9]).toMatchObject({ have: 2, need: 3, earnedAt: null });
    await done(alex, "social", "Telegraph Avenue", "2027-01-05T00:00:00.000Z");
    await done(alex, "social", "Addison Street", "2027-01-06T00:00:00.000Z");
    const earned = await badges(alex);
    expect(earned[0]).toMatchObject({ kind: "category", title: "Food", have: 1, earnedAt: "2027-01-01T00:00:00.000Z" });
    expect(earned[9]).toEqual({
      id: "places-3",
      kind: "places",
      title: "3 places",
      earnedAt: "2027-01-05T00:00:00.000Z",
      have: 3,
      need: 3,
    });
    expect(earned[10]).toMatchObject({ have: 4, need: 5, earnedAt: null });
  });

  it("reports new badges on the completion that earns them, not on a replay", async () => {
    const alex = await boot();
    await done(alex, "food", "Faculty Glade", LAST_WEEK);
    await done(alex, "food", "Addison Street", LAST_WEEK);
    const session = await accept(alex, "10000000-0000-4000-8000-000000000001");
    const first = await complete(alex, session);
    expect(first.newBadges.map((badge) => badge.id)).toEqual(["outdoors", "places-3"]);
    expect(first.newBadges[1]).toMatchObject({ have: 3, need: 3, earnedAt: "2027-01-15T18:00:00.000Z" });
    expect((await complete(alex, session)).newBadges).toEqual([]);
  });

  it("gives a racing completion's badge to only one of the two", async () => {
    const alex = await boot();
    const session = await accept(alex, "10000000-0000-4000-8000-000000000001");
    const both = await Promise.all([complete(alex, session), complete(alex, session)]);
    expect(both.flatMap((result) => result.newBadges.map((badge) => badge.id))).toEqual(["outdoors"]);
  });

  it("ranks friends by this week's variety, ties by handle", async () => {
    const alex = await boot();
    const zed = await makeUser(h.db, "zed");
    const bea = await makeUser(h.db, "bea");
    await befriend(alex, zed);
    await befriend(alex, bea);
    await done(zed, "food", "Sather Gate", THIS_WEEK, 50, 1);
    await done(zed, "social", "Anywhere", THIS_WEEK, 50, 2);
    // The same quest in two places is one quest.
    await done(bea, "food", "Sather Gate", THIS_WEEK, 50, 1);
    await done(bea, "food", "Faculty Glade", THIS_WEEK, 50, 1);
    await done(bea, "food", "Anywhere", THIS_WEEK, 50, 2);
    await done(bea, "food", "Anywhere", THIS_WEEK, 50, 3);
    // Paid nothing, so it counts for nothing.
    await done(bea, "sports", "Edwards Stadium", THIS_WEEK, 0, 4);

    const result = await race(alex);
    expect(result.endsAt).toBe("2027-01-18T00:00:00.000Z");
    expect(result.standings).toEqual([
      { id: bea.id, handle: "bea", alien: null, score: 4, categories: 1, quests: 3, you: false },
      { id: zed.id, handle: "zed", alien: null, score: 4, categories: 2, quests: 2, you: false },
      { id: alex.id, handle: "alex", alien: null, score: 0, categories: 0, quests: 0, you: true },
    ]);
    expect(result.champions).toEqual([]);
    expect(JSON.stringify(result)).not.toMatch(/Sather|Faculty|"Quest"|21000000-/);
  });

  it("crowns last week's best, shared on a tie, and splits weeks at Monday UTC", async () => {
    const alex = await boot();
    const bea = await makeUser(h.db, "bea");
    await befriend(alex, bea);
    await done(alex, "food", "Anywhere", "2027-01-04T00:00:00.000Z");
    await done(bea, "social", "Anywhere", "2027-01-10T23:59:59.999Z");
    await done(bea, "culture", "Anywhere", "2027-01-11T00:00:00.000Z");
    // Two weeks back counts for nobody.
    await done(alex, "sports", "Sather Gate", "2027-01-03T23:59:59.999Z");

    const result = await race(alex);
    expect(result.champions).toEqual([bea.id, alex.id]);
    expect(result.standings.map((row) => [row.handle, row.score])).toEqual([["bea", 2], ["alex", 0]]);

    h.setNow(new Date("2027-01-18T00:00:00.000Z"));
    // The old sign-in has run out by now.
    const next = await race(await h.login("alex"));
    expect(next.endsAt).toBe("2027-01-25T00:00:00.000Z");
    expect(next.champions).toEqual([bea.id]);
    expect(next.standings.every((row) => row.score === 0)).toBe(true);
  });

  it("lets someone who only does Anywhere quests score and earn quest badges", async () => {
    const alex = await boot();
    const categories = ["food", "creative", "social"];
    for (let quest = 1; quest <= 12; quest += 1) {
      await done(alex, categories[quest % 3]!, "Anywhere", `2027-01-12T10:${String(quest).padStart(2, "0")}:00.000Z`, 50, quest);
    }
    expect((await race(alex)).standings).toMatchObject([{ score: 15, categories: 3, quests: 12 }]);
    const earned = (await badges(alex)).filter((badge) => badge.earnedAt);
    expect(earned.map((badge) => badge.id)).toEqual(["food", "creative", "social", "quests-5", "quests-12"]);
    expect(earned[3]).toEqual({
      id: "quests-5",
      kind: "quests",
      title: "5 quests",
      earnedAt: "2027-01-12T10:05:00.000Z",
      have: 5,
      need: 5,
    });
  });

  it("leaves out strangers, requests and blocked people", async () => {
    const alex = await boot();
    const stranger = await makeUser(h.db, "stranger");
    const asked = await makeUser(h.db, "asked");
    const foe = await makeUser(h.db, "foe");
    await done(alex, "food", "Anywhere", LAST_WEEK);
    for (const who of [stranger, asked, foe]) {
      await done(who, "food", "Sather Gate", LAST_WEEK);
      await done(who, "food", "Sather Gate");
    }
    await api(h.app, alex, "POST", "/friends", { userId: asked.id });

    // Alone, there is no one to beat.
    expect(await race(alex)).toMatchObject({ standings: [{ id: alex.id, you: true }], champions: [] });

    await befriend(alex, foe);
    // A block wins even if a friendship row were left behind.
    await h.db.query(`INSERT INTO blocks (blocker_id, target_id, created_at) VALUES ($1, $2, now())`, [foe.id, alex.id]);
    expect(await race(alex)).toMatchObject({ standings: [{ id: alex.id }], champions: [] });
  });
});
