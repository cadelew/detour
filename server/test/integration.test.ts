import { randomUUID } from "node:crypto";
import { afterEach, describe, expect, it } from "vitest";
import { PERSONA_HANDLES, setup } from "./harness.js";

const CAMPUS_QUEST = "10000000-0000-4000-8000-000000000001";
const WINDOW = {
  start: "2027-01-16T18:00:00.000Z",
  end: "2027-01-16T21:00:00.000Z",
};
const PLAN_START = "2027-01-16T19:00:00.000Z";

type Session = { token: string; id: string };

async function request(
  app: Awaited<ReturnType<typeof setup>>["app"],
  session: Session | null,
  method: string,
  path: string,
  body?: unknown,
  key?: string,
): Promise<{ status: number; body: any }> {
  const headers: Record<string, string> = {};
  if (session) headers.Authorization = `Bearer ${session.token}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  if (key) headers["Idempotency-Key"] = key;
  const response = await app.request(`/v1${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}

describe("cross-domain integration", () => {
  let close: (() => Promise<void>) | undefined;

  afterEach(async () => {
    if (close) await close();
    close = undefined;
  });

  it("replays completion, isolates journals, plans with two people, then revokes access and purges deletion", async () => {
    const harness = await setup();
    close = () => harness.db.close();
    const { app, db } = harness;

    const alex = await harness.login("alex");
    const sam = await harness.login("sam");
    const jo = await harness.login("jo");

    const joMe = await request(app, jo, "GET", "/me");
    expect(joMe.status).toBe(200);
    expect(joMe.body.profile.handle).toBe(PERSONA_HANDLES.jo);

    const accepted = await request(app, alex, "POST", `/quests/${CAMPUS_QUEST}/accept`, {}, randomUUID());
    expect(accepted.status).toBe(200);
    const first = await request(app, alex, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(first.status).toBe(200);
    expect(first.body.memory.xpAwarded).toBe(25);
    const replay = await request(app, alex, "POST", `/sessions/${accepted.body.id}/complete`, {
      method: "self",
    });
    expect(replay.status).toBe(200);
    expect(replay.body.memory.id).toBe(first.body.memory.id);
    expect(replay.body.totalXP).toBe(25);

    const alexMemories = await request(app, alex, "GET", "/memories");
    expect(alexMemories.body.memories).toHaveLength(1);
    const samMemories = await request(app, sam, "GET", "/memories");
    expect(samMemories.body.memories).toEqual([]);
    const joMemories = await request(app, jo, "GET", "/memories");
    expect(joMemories.body.memories).toEqual([]);
    const samRecap = await request(app, sam, "GET", "/recap");
    expect(samRecap.body).toMatchObject({ count: 0, xp: 0, topCategory: null });

    const created = await request(app, alex, "POST", "/crews", { name: "Campus crew" });
    expect(created.status).toBe(200);
    const crewId = created.body.id as string;
    const invite = await request(app, alex, "POST", `/crews/${crewId}/invites`, {});
    expect(invite.status).toBe(200);
    const joined = await request(app, sam, "POST", "/invites/redeem", { token: invite.body.token });
    expect(joined.status).toBe(200);
    expect(joined.body.members.map((member: { handle: string }) => member.handle).sort()).toEqual([
      "alex",
      "sam",
    ]);

    expect((await request(app, alex, "PUT", `/crews/${crewId}/availability`, { intervals: [WINDOW] })).status).toBe(
      200,
    );
    expect((await request(app, sam, "PUT", `/crews/${crewId}/availability`, { intervals: [WINDOW] })).status).toBe(
      200,
    );
    const suggestions = await request(app, alex, "POST", `/crews/${crewId}/availability/suggestions`, {
      minutes: 60,
    });
    expect(suggestions.status).toBe(200);
    expect(suggestions.body.memberCount).toBe(2);
    expect(suggestions.body.respondedCount).toBe(2);
    expect(suggestions.body.slots.length).toBeGreaterThan(0);
    expect(suggestions.body.slots[0].freeCount).toBe(2);
    expect(JSON.stringify(suggestions.body)).not.toContain(alex.id);
    expect(JSON.stringify(suggestions.body)).not.toContain(sam.id);

    const plan = await request(app, alex, "POST", `/crews/${crewId}/plans`, {
      start: PLAN_START,
      minutes: 60,
      options: ["Sather Gate", "Memorial Glade"],
    });
    expect(plan.status).toBe(200);
    const optionId = plan.body.options[0].id as string;
    const voted = await request(app, sam, "PUT", `/plans/${plan.body.id}/vote`, { optionId });
    expect(voted.status).toBe(200);
    expect(voted.body.myVoteId).toBe(optionId);
    const confirmed = await request(app, alex, "POST", `/plans/${plan.body.id}/confirm`, {
      optionId,
      expectedFreeCount: 2,
    });
    expect(confirmed.status).toBe(200);
    expect(confirmed.body.state).toBe("confirmed");
    const rsvp = await request(app, sam, "PUT", `/plans/${plan.body.id}/rsvp`, { status: "going" });
    expect(rsvp.status).toBe(200);
    expect(rsvp.body.myRsvp).toBe("going");
    expect(rsvp.body.goingCount).toBe(1);

    expect((await request(app, alex, "POST", "/blocks", { userId: sam.id })).status).toBe(200);
    expect((await request(app, sam, "GET", `/crews/${crewId}`)).status).toBe(404);
    expect((await request(app, sam, "GET", `/crews/${crewId}/availability`)).status).toBe(404);
    const alexCrew = await request(app, alex, "GET", `/crews/${crewId}`);
    expect(alexCrew.status).toBe(200);
    expect(alexCrew.body.members.map((member: { id: string }) => member.id)).toEqual([alex.id]);

    const samAfterBlock = await request(app, sam, "GET", "/memories");
    expect(samAfterBlock.body.memories).toEqual([]);
    const alexAfterBlock = await request(app, alex, "GET", "/memories");
    expect(alexAfterBlock.body.memories).toHaveLength(1);

    expect((await request(app, alex, "DELETE", "/account")).status).toBe(200);
    expect((await request(app, alex, "GET", "/me")).status).toBe(401);
    expect((await request(app, alex, "GET", "/memories")).status).toBe(401);
    expect((await request(app, alex, "GET", `/crews/${crewId}`)).status).toBe(401);

    const leftoverUsers = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM users WHERE id = $1`,
      [alex.id],
    );
    const leftoverTokens = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM auth_tokens WHERE user_id = $1`,
      [alex.id],
    );
    const leftoverMemories = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM quest_completions WHERE user_id = $1`,
      [alex.id],
    );
    const leftoverSessions = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM quest_sessions WHERE user_id = $1`,
      [alex.id],
    );
    const leftoverXp = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM xp_ledger WHERE user_id = $1`,
      [alex.id],
    );
    const leftoverCrews = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM crews WHERE id = $1`,
      [crewId],
    );
    expect(leftoverUsers[0]?.count).toBe(0);
    expect(leftoverTokens[0]?.count).toBe(0);
    expect(leftoverMemories[0]?.count).toBe(0);
    expect(leftoverSessions[0]?.count).toBe(0);
    expect(leftoverXp[0]?.count).toBe(0);
    expect(leftoverCrews[0]?.count).toBe(0);

    const samMe = await request(app, sam, "GET", "/me");
    expect(samMe.status).toBe(200);
    const joCrews = await request(app, jo, "GET", "/crews");
    expect(joCrews.body.crews).toEqual([]);
  });
});
