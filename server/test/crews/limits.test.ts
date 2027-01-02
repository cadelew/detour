import { afterEach, describe, expect, it } from "vitest";
import { setup } from "../harness.js";
import { api, errorCode, grantPro, json, makeUser, type Session } from "./helpers.js";

type Crew = { id: string; pro: boolean; maxMembers: number; members: { id: string }[] };
type List = {
  crews: Crew[];
  limits: { pro: boolean; canCreate: boolean; total: number; maxTotal: number };
};

describe("crew limits", () => {
  let harness: Awaited<ReturnType<typeof setup>>;

  afterEach(async () => {
    await harness.db.close();
  });

  async function boot() {
    harness = await setup();
    return harness;
  }

  const create = (who: Session, name = "Trail") => api(harness.app, who, "POST", "/crews", { name });
  const list = async (who: Session) => json<List>(await api(harness.app, who, "GET", "/crews"));

  async function made(who: Session): Promise<Crew> {
    const response = await create(who);
    expect(response.status).toBe(200);
    return json<Crew>(response);
  }

  async function invite(owner: Session, crewId: string): Promise<string> {
    const response = await api(harness.app, owner, "POST", `/crews/${crewId}/invites`, {});
    expect(response.status).toBe(200);
    return (await json<{ token: string }>(response)).token;
  }

  const redeem = (who: Session, token: string) =>
    api(harness.app, who, "POST", "/invites/redeem", { token });

  /** Fills a crew to `size` members directly, which skips the limits on purpose. */
  async function fill(crewId: string, size: number) {
    const now = "2027-01-15T18:00:00.000Z";
    for (let i = 1; i < size; i += 1) {
      const user = await makeUser(harness.db, `extra_${crewId.slice(0, 6)}_${i}`);
      await harness.db.query(
        `INSERT INTO crew_members (crew_id, user_id, joined_at) VALUES ($1, $2, $3)`,
        [crewId, user.id, now],
      );
    }
  }

  async function expectError(response: Response, status: number, code: string) {
    expect(response.status).toBe(status);
    expect(await errorCode(response)).toBe(code);
  }

  it("gives a free person one crew and reports it", async () => {
    const { login } = await boot();
    const alex = await login("alex");
    expect((await list(alex)).limits).toEqual({ pro: false, canCreate: true, total: 0, maxTotal: 8 });

    const crew = await made(alex);
    expect(crew).toMatchObject({ pro: false, maxMembers: 6 });
    await expectError(await create(alex), 403, "crew_limit");
    expect((await list(alex)).limits).toEqual({ pro: false, canCreate: false, total: 1, maxTotal: 8 });
  });

  it("lets Pro create up to eight, then nobody more", async () => {
    const { db, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const other = await made(sam);
    await grantPro(db, alex.id);
    for (let i = 0; i < 8; i += 1) {
      expect(await made(alex)).toMatchObject({ pro: true, maxMembers: 12 });
    }
    expect((await list(alex)).limits).toEqual({ pro: true, canCreate: false, total: 8, maxTotal: 8 });
    await expectError(await create(alex), 409, "crew_max");
    await expectError(await redeem(alex, await invite(sam, other.id)), 409, "crew_max");
  });

  it("keeps every crew when Pro lapses and only stops new ones", async () => {
    const { db, login, setNow } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const theirs = await made(sam);
    await grantPro(db, alex.id, "2027-01-15T19:00:00.000Z");
    const first = await made(alex);
    await made(alex);
    await made(alex);
    await fill(first.id, 8);

    setNow(new Date("2027-01-15T20:00:00.000Z"));
    const after = await list(alex);
    expect(after.crews).toHaveLength(3);
    expect(after.crews.every((crew) => !crew.pro && crew.maxMembers === 6)).toBe(true);
    expect(after.crews.find((crew) => crew.id === first.id)?.members).toHaveLength(8);
    expect(after.limits).toEqual({ pro: false, canCreate: false, total: 3, maxTotal: 8 });
    await expectError(await create(alex), 403, "crew_limit");
    await expectError(await redeem(alex, await invite(sam, theirs.id)), 403, "crew_limit");
  });

  it("makes a crew Pro for everyone when one member has Pro", async () => {
    const { db, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    await made(alex);
    const proCrew = await made(sam);
    await grantPro(db, sam.id);

    // Alex already has their free crew, yet a Pro crew is always open.
    const joined = await redeem(alex, await invite(sam, proCrew.id));
    expect(joined.status).toBe(200);
    expect(await json<Crew>(joined)).toMatchObject({ pro: true, maxMembers: 12 });
    // And it uses nobody's free spot.
    expect((await list(alex)).limits).toMatchObject({ pro: false, total: 2, canCreate: false });
  });

  it("does not use up the invite on a limit error", async () => {
    const { db, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    await made(alex);
    const crew = await made(sam);
    const token = await invite(sam, crew.id);

    await expectError(await redeem(alex, token), 403, "crew_limit");
    await grantPro(db, alex.id);
    const joined = await redeem(alex, token);
    expect(joined.status).toBe(200);
    expect(await json<Crew>(joined)).toMatchObject({ pro: true, maxMembers: 12 });
  });

  it("holds six in a free crew, and a Pro joiner takes it past that", async () => {
    const { db, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await made(alex);
    await fill(crew.id, 6);
    const token = await invite(alex, crew.id);

    // Pro would let them in, so it is the Pro error.
    await expectError(await redeem(sam, token), 403, "crew_limit");
    await grantPro(db, sam.id);
    const joined = await redeem(sam, token);
    expect(joined.status).toBe(200);
    expect((await json<Crew>(joined)).members).toHaveLength(7);
  });

  it("holds twelve in a Pro crew", async () => {
    const { db, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const jo = await login("jo");
    await grantPro(db, alex.id);
    const crew = await made(alex);
    await fill(crew.id, 12);
    const token = await invite(alex, crew.id);

    await expectError(await redeem(sam, token), 409, "crew_full");
    await grantPro(db, jo.id);
    await expectError(await redeem(jo, token), 409, "crew_full");
  });

  it("keeps the earlier errors ahead of the limits", async () => {
    const { login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await made(alex);
    await expectError(await redeem(alex, await invite(alex, crew.id)), 409, "already_member");
    await made(sam);
    await expectError(await redeem(sam, "not-a-token"), 410, "invite_invalid");
    await api(harness.app, alex, "POST", `/crews/${crew.id}/invites`, {});
  });

  it("lets only one of two creates through at once", async () => {
    const { login } = await boot();
    const alex = await login("alex");
    const statuses = (await Promise.all([create(alex), create(alex)])).map((r) => r.status).sort();
    expect(statuses).toEqual([200, 403]);
  });

  it("lets only one of two joins through at once", async () => {
    const { login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const jo = await login("jo");
    const first = await invite(alex, (await made(alex)).id);
    const second = await invite(sam, (await made(sam)).id);
    const statuses = (await Promise.all([redeem(jo, first), redeem(jo, second)]))
      .map((r) => r.status)
      .sort();
    expect(statuses).toEqual([200, 403]);
  });
});
