import { afterEach, describe, expect, it } from "vitest";
import { setup } from "../harness.js";
import { api, errorCode, grantPro, json, PLAN_START, WINDOW, type Session } from "./helpers.js";

type Crew = {
  id: string;
  name: string;
  ownerId: string;
  members: { id: string; handle: string }[];
  invites: { id: string; expiresAt: string }[];
  plans: Plan[];
};
type Plan = {
  id: string;
  crewId: string;
  start: string;
  end: string;
  state: "poll" | "confirmed";
  options: { id: string; label: string; votes: number }[];
  myVoteId: string | null;
  selectedOptionId: string | null;
  myRsvp: string | null;
  goingCount: number;
  declinedCount: number;
  freeCount: number;
};
type Grant = { intervals: { start: string; end: string }[]; updatedAt: string | null };
type Invite = { id: string; token: string; expiresAt: string };

describe("crew API", () => {
  let close: (() => Promise<void>) | undefined;

  afterEach(async () => {
    if (close) await close();
    close = undefined;
  });

  async function boot(now?: Date) {
    const harness = await setup(now);
    close = () => harness.db.close();
    return harness;
  }

  async function createCrew(app: Awaited<ReturnType<typeof setup>>["app"], owner: Session, name = "Trail") {
    const response = await api(app, owner, "POST", "/crews", { name });
    expect(response.status).toBe(200);
    return json<Crew>(response);
  }

  async function inviteAndJoin(
    app: Awaited<ReturnType<typeof setup>>["app"],
    owner: Session,
    guest: Session,
    crewId: string,
  ) {
    const created = await api(app, owner, "POST", `/crews/${crewId}/invites`, {});
    expect(created.status).toBe(200);
    const invite = await json<Invite>(created);
    const redeemed = await api(app, guest, "POST", "/invites/redeem", { token: invite.token });
    expect(redeemed.status).toBe(200);
    return { invite, crew: await json<Crew>(redeemed) };
  }

  it("isolates crews across identities and hides invites from non-owners", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const jo = await login("jo");
    const crew = await createCrew(app, alex, "  Night Walk  ");
    expect(crew.name).toBe("Night Walk");
    expect(crew.ownerId).toBe(alex.id);
    expect(crew.members.map((member) => member.id)).toEqual([alex.id]);
    expect(crew.invites).toEqual([]);

    const listed = await json<{ crews: Crew[] }>(await api(app, jo, "GET", "/crews"));
    expect(listed.crews).toEqual([]);
    expect((await api(app, jo, "GET", `/crews/${crew.id}`)).status).toBe(404);
    expect((await api(app, sam, "GET", `/crews/${crew.id}/availability`)).status).toBe(404);

    await inviteAndJoin(app, alex, sam, crew.id);
    const pending = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    const asSam = await json<Crew>(await api(app, sam, "GET", `/crews/${crew.id}`));
    expect(asSam.invites).toEqual([]);
    expect(asSam.members.map((member) => member.handle).sort()).toEqual(["alex", "sam"]);

    const asAlex = await json<Crew>(await api(app, alex, "GET", `/crews/${crew.id}`));
    expect(asAlex.invites).toEqual([{ id: pending.id, expiresAt: pending.expiresAt }]);
    expect((await api(app, jo, "GET", `/crews/${crew.id}`)).status).toBe(404);
  });

  it("rejects revoked, consumed, and expired invites", async () => {
    const { app, login, setNow } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const jo = await login("jo");
    const crew = await createCrew(app, alex);

    const revokedInvite = await json<Invite>(
      await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}),
    );
    expect((await api(app, alex, "DELETE", `/crews/${crew.id}/invites/${revokedInvite.id}`)).status).toBe(200);
    const revoked = await api(app, sam, "POST", "/invites/redeem", { token: revokedInvite.token });
    expect(revoked.status).toBe(410);
    expect(await errorCode(revoked)).toBe("invite_invalid");

    const live = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    expect((await api(app, sam, "POST", "/invites/redeem", { token: live.token })).status).toBe(200);
    const reused = await api(app, jo, "POST", "/invites/redeem", { token: live.token });
    expect(reused.status).toBe(410);
    expect(await errorCode(reused)).toBe("invite_invalid");

    const expiring = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    setNow(new Date("2027-01-16T18:00:01.000Z"));
    const joLater = await login("jo");
    const expired = await api(app, joLater, "POST", "/invites/redeem", { token: expiring.token });
    expect(expired.status).toBe(410);
    expect(await errorCode(expired)).toBe("invite_invalid");
  });

  it("keeps availability private, merges adjacent ranges, and drops stale consent", async () => {
    const { app, login, setNow } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);

    const empty = await json<Grant>(await api(app, alex, "GET", `/crews/${crew.id}/availability`));
    expect(empty).toEqual({ intervals: [], updatedAt: null });

    const saved = await json<Grant>(
      await api(app, alex, "PUT", `/crews/${crew.id}/availability`, {
        intervals: [
          { start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T19:00:00.000Z" },
          { start: "2027-01-16T19:00:00.000Z", end: "2027-01-16T21:00:00.000Z" },
        ],
      }),
    );
    expect(saved.intervals).toEqual([
      { start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T21:00:00.000Z" },
    ]);

    await api(app, sam, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    const samGrant = await json<Grant>(await api(app, sam, "GET", `/crews/${crew.id}/availability`));
    expect(samGrant.intervals).toEqual([WINDOW]);
    const alexGrant = await json<Grant>(await api(app, alex, "GET", `/crews/${crew.id}/availability`));
    expect(alexGrant.intervals).toEqual(saved.intervals);

    const suggestions = await json<{ memberCount: number; respondedCount: number; slots: { start: string; freeCount: number }[] }>(
      await api(app, alex, "POST", `/crews/${crew.id}/availability/suggestions`, { minutes: 60 }),
    );
    expect(suggestions.memberCount).toBe(2);
    expect(suggestions.respondedCount).toBe(2);
    expect(suggestions.slots.length).toBeGreaterThan(0);
    expect(suggestions.slots[0]?.freeCount).toBe(2);
    expect(JSON.stringify(suggestions)).not.toContain(alex.id);

    expect((await api(app, alex, "DELETE", `/crews/${crew.id}/availability`)).status).toBe(200);
    const revoked = await json<{ respondedCount: number; slots: unknown[] }>(
      await api(app, sam, "POST", `/crews/${crew.id}/availability/suggestions`, { minutes: 60 }),
    );
    expect(revoked.respondedCount).toBe(1);
    expect(revoked.slots).toEqual([]);

    await api(app, alex, "PUT", `/crews/${crew.id}/availability`, {
      intervals: [{ start: "2027-01-15T18:00:00.000Z", end: "2027-01-15T19:00:00.000Z" }],
    });
    setNow(new Date("2027-01-15T19:00:00.000Z"));
    const stale = await json<Grant>(await api(app, alex, "GET", `/crews/${crew.id}/availability`));
    expect(stale.intervals).toEqual([]);
  });

  it("blocks non-owner writes and conflicting confirmations", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);
    await api(app, alex, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    await api(app, sam, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });

    expect((await api(app, sam, "POST", `/crews/${crew.id}/invites`, {})).status).toBe(403);
    expect(
      (await api(app, sam, "POST", `/crews/${crew.id}/plans`, {
        start: PLAN_START,
        minutes: 60,
        options: ["Cafe", "Park"],
      })).status,
    ).toBe(403);

    const plan = await json<Plan>(
      await api(app, alex, "POST", `/crews/${crew.id}/plans`, {
        start: PLAN_START,
        minutes: 60,
        options: ["Cafe", "Park"],
      }),
    );
    expect(plan.state).toBe("poll");
    expect(plan.freeCount).toBe(2);
    expect(plan.options.map((option) => option.label)).toEqual(["Cafe", "Park"]);

    const voted = await json<Plan>(
      await api(app, sam, "PUT", `/plans/${plan.id}/vote`, { optionId: plan.options[1]!.id }),
    );
    expect(voted.myVoteId).toBe(plan.options[1]!.id);
    expect(voted.options[1]?.votes).toBe(1);

    expect(
      (await api(app, sam, "POST", `/plans/${plan.id}/confirm`, {
        optionId: plan.options[0]!.id,
        expectedFreeCount: 2,
      })).status,
    ).toBe(403);

    const confirmed = await json<Plan>(
      await api(app, alex, "POST", `/plans/${plan.id}/confirm`, {
        optionId: plan.options[0]!.id,
        expectedFreeCount: 2,
      }),
    );
    expect(confirmed.state).toBe("confirmed");
    expect(confirmed.selectedOptionId).toBe(plan.options[0]!.id);

    const replay = await api(app, alex, "POST", `/plans/${plan.id}/confirm`, {
      optionId: plan.options[0]!.id,
      expectedFreeCount: 2,
    });
    expect(replay.status).toBe(200);

    const conflict = await api(app, alex, "POST", `/plans/${plan.id}/confirm`, {
      optionId: plan.options[1]!.id,
      expectedFreeCount: 2,
    });
    expect(conflict.status).toBe(409);
    expect(await errorCode(conflict)).toBe("closed");

    const lateVote = await api(app, sam, "PUT", `/plans/${plan.id}/vote`, {
      optionId: plan.options[0]!.id,
    });
    expect(lateVote.status).toBe(409);
    expect(await errorCode(lateVote)).toBe("closed");

    const rsvp = await json<Plan>(
      await api(app, sam, "PUT", `/plans/${plan.id}/rsvp`, { status: "going" }),
    );
    expect(rsvp.myRsvp).toBe("going");
    expect(rsvp.goingCount).toBe(1);
    const alexView = await json<Crew>(await api(app, alex, "GET", `/crews/${crew.id}`));
    expect(alexView.plans[0]?.myRsvp).toBeNull();
    expect(alexView.plans[0]?.goingCount).toBe(1);
  });

  it("returns overlap_changed when consent is revoked before confirm", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);
    await api(app, alex, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    await api(app, sam, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    const plan = await json<Plan>(
      await api(app, alex, "POST", `/crews/${crew.id}/plans`, {
        start: PLAN_START,
        minutes: 60,
        options: ["Cafe", "Park"],
      }),
    );
    await api(app, sam, "DELETE", `/crews/${crew.id}/availability`);
    const changed = await api(app, alex, "POST", `/plans/${plan.id}/confirm`, {
      optionId: plan.options[0]!.id,
      expectedFreeCount: 2,
    });
    expect(changed.status).toBe(409);
    expect(await errorCode(changed)).toBe("overlap_changed");

    const manual = await api(app, alex, "POST", `/plans/${plan.id}/confirm`, {
      optionId: plan.options[0]!.id,
      expectedFreeCount: 0,
    });
    expect(manual.status).toBe(200);
  });

  it("counts overlap for the time grid without naming anyone", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const jo = await login("jo");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);
    const overlap = () => api(app, alex, "POST", `/crews/${crew.id}/availability/overlap`, { cells: [WINDOW] });

    await api(app, alex, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    expect(await json(await overlap())).toEqual({ respondedCount: 1, counts: [0] });
    await api(app, sam, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    expect(await json(await overlap())).toEqual({ respondedCount: 2, counts: [2] });
    const outsider = await api(app, jo, "POST", `/crews/${crew.id}/availability/overlap`, { cells: [WINDOW] });
    expect(outsider.status).toBe(404);
  });

  it("lets only the host remove a member", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);

    expect((await api(app, sam, "DELETE", `/crews/${crew.id}/members/${alex.id}`)).status).toBe(403);
    expect((await api(app, alex, "DELETE", `/crews/${crew.id}/members/${alex.id}`)).status).toBe(403);
    expect((await api(app, alex, "DELETE", `/crews/${crew.id}/members/${sam.id}`)).status).toBe(200);
    expect((await api(app, sam, "GET", `/crews/${crew.id}`)).status).toBe(404);
    expect((await api(app, alex, "DELETE", `/crews/${crew.id}/members/${sam.id}`)).status).toBe(404);
  });

  it("prevents blocked rejoin and purges shared membership", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);
    await api(app, sam, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });

    expect((await api(app, alex, "POST", "/reports", { userId: sam.id, reason: "  spam  " })).status).toBe(200);
    expect((await api(app, alex, "POST", "/blocks", { userId: sam.id })).status).toBe(200);
    expect((await api(app, alex, "POST", "/blocks", { userId: sam.id })).status).toBe(200);

    expect((await api(app, sam, "GET", `/crews/${crew.id}`)).status).toBe(404);
    const asAlex = await json<Crew>(await api(app, alex, "GET", `/crews/${crew.id}`));
    expect(asAlex.members.map((member) => member.id)).toEqual([alex.id]);

    const invite = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    const rejoin = await api(app, sam, "POST", "/invites/redeem", { token: invite.token });
    expect(rejoin.status).toBe(403);
    expect(await errorCode(rejoin)).toBe("blocked");
  });

  it("lets a non-owner leave and purges their grant, votes, and RSVP", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    await inviteAndJoin(app, alex, sam, crew.id);
    await api(app, alex, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    await api(app, sam, "PUT", `/crews/${crew.id}/availability`, { intervals: [WINDOW] });
    const plan = await json<Plan>(
      await api(app, alex, "POST", `/crews/${crew.id}/plans`, {
        start: PLAN_START,
        minutes: 60,
        options: ["Cafe", "Park"],
      }),
    );
    await api(app, sam, "PUT", `/plans/${plan.id}/vote`, { optionId: plan.options[0]!.id });
    expect((await api(app, sam, "DELETE", `/crews/${crew.id}/membership`)).status).toBe(200);
    expect((await api(app, sam, "GET", `/crews/${crew.id}`)).status).toBe(404);
    const remaining = await json<Crew>(await api(app, alex, "GET", `/crews/${crew.id}`));
    expect(remaining.members.map((member) => member.id)).toEqual([alex.id]);
    expect(remaining.plans[0]?.options[0]?.votes).toBe(0);
    expect((await api(app, alex, "DELETE", `/crews/${crew.id}/membership`)).status).toBe(403);
  });

  it("rejects already-member redeem and invalid availability", async () => {
    const { app, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    const crew = await createCrew(app, alex);
    const invite = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    expect((await api(app, sam, "POST", "/invites/redeem", { token: invite.token })).status).toBe(200);
    const again = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    const member = await api(app, sam, "POST", "/invites/redeem", { token: again.token });
    expect(member.status).toBe(409);
    expect(await errorCode(member)).toBe("already_member");

    const bad = await api(app, alex, "PUT", `/crews/${crew.id}/availability`, {
      intervals: [{ start: "2027-01-16T18:07:00.000Z", end: "2027-01-16T19:00:00.000Z" }],
    });
    expect(bad.status).toBe(422);
  });

  it("stores invite digests only and rate-limits invite creation", async () => {
    const { app, db, login } = await boot();
    const alex = await login("alex");
    const crew = await createCrew(app, alex);
    const first = await json<Invite>(await api(app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    expect(first.token.length).toBeGreaterThanOrEqual(42);
    const stored = await db.query<{ digest: string }>(
      `SELECT token_digest AS digest FROM crew_invites WHERE id = $1`,
      [first.id],
    );
    expect(stored[0]?.digest).toBeTruthy();
    expect(stored[0]?.digest).not.toBe(first.token);

    for (let i = 0; i < 9; i += 1) {
      expect((await api(app, alex, "POST", `/crews/${crew.id}/invites`, {})).status).toBe(200);
    }
    const limited = await api(app, alex, "POST", `/crews/${crew.id}/invites`, {});
    expect(limited.status).toBe(429);
    expect(await errorCode(limited)).toBe("rate_limited");
    expect(limited.headers.get("Retry-After")).toMatch(/^[0-9]+$/);
  });

  it("cascades owned crews and memberships when an account is deleted", async () => {
    const { app, db, login } = await boot();
    const alex = await login("alex");
    const sam = await login("sam");
    await grantPro(db, sam.id);
    const owned = await createCrew(app, alex, "Alex Crew");
    await inviteAndJoin(app, alex, sam, owned.id);
    const samCrew = await createCrew(app, sam, "Sam Crew");
    await inviteAndJoin(app, sam, alex, samCrew.id);

    expect((await api(app, alex, "DELETE", "/account")).status).toBe(200);
    const leftover = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM crews WHERE id = $1`,
      [owned.id],
    );
    expect(leftover[0]?.count).toBe(0);
    const samView = await json<Crew>(await api(app, sam, "GET", `/crews/${samCrew.id}`));
    expect(samView.members.map((member) => member.id)).toEqual([sam.id]);
  });
});
