import { afterEach, describe, expect, it } from "vitest";
import { setup } from "../harness.js";
import { api, errorCode, grantPro, json, makeUser, type Session } from "../crews/helpers.js";

type Person = { id: string; handle: string; alien: unknown; relation: string; crewIds: string[]; friendStreak: any };
type Friends = { people: Person[]; incoming: Person[]; outgoing: Person[] };

describe("friends API", () => {
  let harness: Awaited<ReturnType<typeof setup>>;

  afterEach(async () => {
    await harness.db.close();
  });

  async function boot() {
    harness = await setup();
    return { ...harness, alex: await harness.login("alex"), sam: await harness.login("sam") };
  }

  const ask = (who: Session, target: { id: string }) =>
    api(harness.app, who, "POST", "/friends", { userId: target.id });
  const remove = (who: Session, target: { id: string }) =>
    api(harness.app, who, "DELETE", `/friends/${target.id}`);
  const friends = async (who: Session) => json<Friends>(await api(harness.app, who, "GET", "/friends"));
  const search = (who: Session, q: string) =>
    api(harness.app, who, "GET", `/people/search?q=${encodeURIComponent(q)}`);
  const found = async (who: Session, q: string) => {
    const response = await search(who, q);
    expect(response.status).toBe(200);
    return (await json<{ people: Person[] }>(response)).people;
  };
  const block = (who: Session, target: { id: string }) =>
    api(harness.app, who, "POST", "/blocks", { userId: target.id });
  const report = (who: Session, target: { id: string }) =>
    api(harness.app, who, "POST", "/reports", { userId: target.id, reason: "spam" });

  async function crewTogether(owner: Session, guest: Session): Promise<string> {
    const crew = await json<{ id: string }>(await api(harness.app, owner, "POST", "/crews", { name: "Trail" }));
    const invite = await json<{ token: string }>(
      await api(harness.app, owner, "POST", `/crews/${crew.id}/invites`, {}),
    );
    const joined = await api(harness.app, guest, "POST", "/invites/redeem", { token: invite.token });
    expect(joined.status).toBe(200);
    return crew.id;
  }

  async function expectError(response: Response, status: number, code: string) {
    expect(response.status).toBe(status);
    expect(await errorCode(response)).toBe(code);
  }

  it("requests, accepts, repeats, and removes", async () => {
    const { alex, sam } = await boot();
    const sent = await json<Person>(await ask(alex, sam));
    expect(sent).toEqual({ id: sam.id, handle: "sam", alien: null, relation: "outgoing", crewIds: [], friendStreak: null });
    expect((await json<Person>(await ask(alex, sam))).relation).toBe("outgoing");
    expect(await friends(alex)).toEqual({ people: [], incoming: [], outgoing: [sent] });
    expect((await friends(sam)).incoming).toMatchObject([{ id: alex.id, relation: "incoming" }]);

    expect((await json<Person>(await ask(sam, alex))).relation).toBe("friend");
    expect((await json<Person>(await ask(alex, sam))).relation).toBe("friend");
    expect(await friends(alex)).toMatchObject({
      people: [{ id: sam.id, relation: "friend" }],
      incoming: [],
      outgoing: [],
    });

    expect((await remove(sam, alex)).status).toBe(200);
    expect((await remove(sam, alex)).status).toBe(200);
    expect(await friends(alex)).toEqual({ people: [], incoming: [], outgoing: [] });
  });

  it("ends crossing requests as one friendship", async () => {
    const { db, alex, sam } = await boot();
    const responses = await Promise.all([ask(alex, sam), ask(sam, alex)]);
    expect(responses.map((response) => response.status)).toEqual([200, 200]);
    const rows = await db.query<{ accepted: boolean }>(
      `SELECT accepted_at IS NOT NULL AS accepted FROM friendships`,
    );
    expect(rows).toEqual([{ accepted: true }]);
  });

  it("refuses a second row for the same pair the other way round", async () => {
    const { db, alex, sam } = await boot();
    const [low, high] = [alex.id, sam.id].sort();
    const insert = (a: string, b: string) =>
      db.query(`INSERT INTO friendships (user_a, user_b, requester_id, created_at) VALUES ($1, $2, $1, now())`, [a, b]);
    await insert(low!, high!);
    await expect(insert(low!, high!)).rejects.toThrow();
    await expect(insert(high!, low!)).rejects.toThrow();
  });

  it("refuses yourself, strangers that do not exist, and hidden accounts alike", async () => {
    const { db, alex } = await boot();
    await expectError(await ask(alex, alex), 422, "invalid");
    await expectError(await ask(alex, { id: "00000000-0000-4000-8000-00000000dead" }), 404, "not_found");
    await expectError(await ask(alex, await makeUser(db, "guest_1a2b3c4d")), 404, "not_found");
    await expectError(await ask(alex, await makeUser(db, "halfway", false)), 404, "not_found");
    await expectError(await api(harness.app, alex, "POST", "/friends", { userId: "nope" }), 422, "invalid");
  });

  it("searches by prefix without guests, unfinished accounts, or yourself", async () => {
    const { db, alex } = await boot();
    await makeUser(db, "al_pine");
    await makeUser(db, "alxpine");
    await makeUser(db, "al_x");
    await makeUser(db, "guest_1a2b3c4d");
    await makeUser(db, "al_unfinished", false);

    // The underscore is a letter here, not a wildcard.
    expect((await found(alex, "al_")).map((person) => person.handle)).toEqual(["al_pine", "al_x"]);
    expect((await found(alex, " AL_X ")).map((person) => person.handle)).toEqual(["al_x"]);
    expect(await found(alex, "guest_")).toEqual([]);
    expect(await found(alex, "alex")).toEqual([]);

    for (let i = 0; i < 12; i += 1) await makeUser(db, `zed_${String(i).padStart(2, "0")}`);
    await makeUser(db, "zed");
    const many = await found(alex, "zed");
    expect(many).toHaveLength(10);
    expect(many[0]?.handle).toBe("zed");
    expect(many[1]?.handle).toBe("zed_00");

    for (const bad of ["al", "a".repeat(21), "al%", "al pine", ""]) {
      await expectError(await search(alex, bad), 422, "invalid");
    }
  });

  it("limits searches and requests on their own counters", async () => {
    const { alex, sam, setNow } = await boot();
    for (let i = 0; i < 30; i += 1) expect((await search(alex, "sam")).status).toBe(200);
    const limited = await search(alex, "sam");
    expect(limited.headers.get("Retry-After")).toMatch(/^[0-9]+$/);
    await expectError(limited, 429, "rate_limited");

    // Failed guesses count too.
    const nobody = { id: "00000000-0000-4000-8000-00000000dead" };
    for (let i = 0; i < 10; i += 1) expect((await ask(alex, nobody)).status).toBe(404);
    await expectError(await ask(alex, sam), 429, "rate_limited");
    setNow(new Date("2027-01-15T18:01:00.000Z"));
    expect((await ask(alex, sam)).status).toBe(200);
  });

  it("caps requests waiting for an answer at fifty", async () => {
    const { db, alex, sam } = await boot();
    const jo = await harness.login("jo");
    await ask(jo, alex);
    for (let i = 0; i < 50; i += 1) {
      const other = await makeUser(db, `waiting_${i}`);
      await db.query(
        `INSERT INTO friendships (user_a, user_b, requester_id, created_at)
         VALUES (LEAST($1::uuid, $2::uuid), GREATEST($1::uuid, $2::uuid), $1, now())`,
        [alex.id, other.id],
      );
    }
    await expectError(await ask(alex, sam), 409, "too_many_requests_pending");
    // Accepting is not a new request.
    expect((await json<Person>(await ask(alex, jo))).relation).toBe("friend");
  });

  it("lists crewmates and friends, most shared crews first", async () => {
    const { db, alex, sam } = await boot();
    const jo = await harness.login("jo");
    await grantPro(db, alex.id);
    await ask(alex, jo);
    await ask(jo, alex);
    const crews = [await crewTogether(alex, sam), await crewTogether(alex, sam)].sort();
    await ask(sam, alex);

    const mine = await friends(alex);
    expect(mine.people.map((person) => [person.handle, person.relation, person.crewIds])).toEqual([
      ["sam", "incoming", crews],
      ["jojo", "friend", []],
    ]);
    // A crewmate with a request waiting is in both.
    expect(mine.incoming).toMatchObject([{ id: sam.id, crewIds: crews }]);
    expect((await found(alex, "sam"))[0]).toMatchObject({ relation: "incoming", crewIds: crews });
  });

  it("shows a crewmate who has not picked a username yet", async () => {
    const { db, alex } = await boot();
    const guest = await makeUser(db, "guest_1a2b3c4d");
    await crewTogether(alex, guest);
    expect((await friends(alex)).people).toMatchObject([{ id: guest.id, relation: "none" }]);
    expect((await ask(alex, guest)).status).toBe(200);
  });

  it("puts newest requests first", async () => {
    const { alex, sam, setNow } = await boot();
    const jo = await harness.login("jo");
    await ask(sam, alex);
    setNow(new Date("2027-01-15T19:00:00.000Z"));
    await ask(jo, alex);
    expect((await friends(alex)).incoming.map((person) => person.handle)).toEqual(["jojo", "sam"]);
  });

  it("ends the friendship on a block and hides both ways without saying why", async () => {
    const { alex, sam } = await boot();
    await ask(alex, sam);
    await ask(sam, alex);
    expect((await block(alex, sam)).status).toBe(200);
    expect((await block(alex, sam)).status).toBe(200);

    for (const [me, them, handle] of [
      [alex, sam, "sam"],
      [sam, alex, "alex"],
    ] as const) {
      expect(await friends(me)).toEqual({ people: [], incoming: [], outgoing: [] });
      expect(await found(me, handle)).toEqual([]);
      await expectError(await ask(me, them), 404, "not_found");
    }
  });

  it("allows reporting and blocking someone who only sent a request", async () => {
    const { db, alex, sam } = await boot();
    const jo = await harness.login("jo");
    await expectError(await report(alex, sam), 403, "forbidden");
    await expectError(await block(alex, sam), 403, "forbidden");

    await ask(sam, alex);
    expect((await report(alex, sam)).status).toBe(200);
    expect((await block(alex, sam)).status).toBe(200);
    expect(await db.query(`SELECT 1 AS ok FROM friendships`)).toHaveLength(0);

    // Either side of the row can act on the other.
    await ask(alex, jo);
    expect((await report(alex, jo)).status).toBe(200);
    expect((await block(jo, alex)).status).toBe(200);
  });

  const quests = (who: { id: string }, ...days: string[]) =>
    harness.db.query(
      `INSERT INTO streak_days (user_id, day, kind) SELECT $1, day::date, 'quest' FROM unnest($2::text[]) AS day`,
      [who.id, days],
    );
  const look = (who: Session, target: { id: string }) => api(harness.app, who, "GET", `/people/${target.id}`);

  it("keeps a streak with a friend, the same from both sides", async () => {
    const { db, alex, sam } = await boot();
    await ask(alex, sam);
    await ask(sam, alex);
    await db.query(`UPDATE friendships SET accepted_at = '2027-01-12T18:00:00Z'`);
    await quests(alex, "2027-01-11", "2027-01-12", "2027-01-13", "2027-01-14", "2027-01-15");
    await quests(sam, "2027-01-11", "2027-01-12", "2027-01-14");
    await db.query(`INSERT INTO streak_days (user_id, day, kind) VALUES ($1, '2027-01-13', 'freeze')`, [sam.id]);

    // The day before they were friends doesn't count, and Sam's freeze holds the 13th.
    const mine = (await friends(alex)).people[0]!.friendStreak;
    expect(mine).toEqual({
      current: 2,
      longest: 2,
      youDone: true,
      theyDone: false,
      today: "2027-01-15",
      days: [
        { day: "2027-01-12", kind: "quest" },
        { day: "2027-01-13", kind: "freeze" },
        { day: "2027-01-14", kind: "quest" },
      ],
    });
    expect((await friends(sam)).people[0]!.friendStreak).toEqual({ ...mine, youDone: false, theyDone: true });
  });

  it("shows a friend's profile without spending their freeze", async () => {
    const { db, alex, sam } = await boot();
    await ask(alex, sam);
    await ask(sam, alex);
    await quests(sam, "2027-01-12", "2027-01-13");
    expect(await json(await look(alex, sam))).toMatchObject({
      id: sam.id,
      handle: "sam",
      relation: "friend",
      joinedAt: "2027-01-15T18:00:00.000Z",
      friendsSince: "2027-01-15T18:00:00.000Z",
      xp: 0,
      quests: 0,
      streak: { current: 2, longest: 2, doneToday: false },
      friendStreak: { current: 0 },
    });
    expect(
      await db.query(
        `SELECT streak_freezes AS freezes, (SELECT COUNT(*)::int FROM streak_days) AS days FROM users WHERE id = $1`,
        [sam.id],
      ),
    ).toEqual([{ freezes: 1, days: 2 }]);
  });

  it("shows profiles to friends and crewmates only", async () => {
    const { alex, sam } = await boot();
    const jo = await harness.login("jo");
    await expectError(await look(alex, sam), 404, "not_found");
    await ask(sam, alex);
    await expectError(await look(alex, sam), 404, "not_found");
    await expectError(await look(sam, alex), 404, "not_found");
    await expectError(await look(alex, { id: "nope" }), 404, "not_found");

    await crewTogether(alex, jo);
    expect(await json(await look(alex, jo))).toMatchObject({ relation: "none", friendsSince: null, friendStreak: null });
    await block(jo, alex);
    await expectError(await look(alex, jo), 404, "not_found");
  });

  it("goes by each friend's own clock", async () => {
    const { alex, sam, setNow } = await boot();
    await ask(alex, sam);
    await ask(sam, alex);
    // Sam's phone last said Los Angeles, where it is still the 15th.
    await harness.app.request("/v1/streak", {
      headers: { Authorization: `Bearer ${sam.token}`, "X-Detour-Timezone": "America/Los_Angeles" },
    });
    await quests(sam, "2027-01-15");
    setNow(new Date("2027-01-16T05:00:00.000Z"));
    expect((await friends(alex)).people[0]!.friendStreak).toMatchObject({ theyDone: true, today: "2027-01-15" });
  });

  it("forgets a deleted account", async () => {
    const { db, alex, sam } = await boot();
    await ask(alex, sam);
    await grantPro(db, alex.id);
    expect((await api(harness.app, alex, "DELETE", "/account")).status).toBe(200);
    expect(await db.query(`SELECT 1 AS ok FROM friendships`)).toHaveLength(0);
    expect(await db.query(`SELECT 1 AS ok FROM pro_status`)).toHaveLength(0);
    expect(await friends(sam)).toEqual({ people: [], incoming: [], outgoing: [] });
  });
});
