import { afterEach, describe, expect, it } from "vitest";
import { api, errorCode, json } from "./crews/helpers.js";
import { setup } from "./harness.js";

type Alien = { alien: string; coat: string; name: string };
const bare = { hat: null, glasses: null, neck: null };
type Crew = { id: string; members: { id: string; handle: string; alien: Alien | null }[] };
const pip: Alien = { alien: "noodle", coat: "grape", name: "Pip" };

describe("aliens", () => {
  let close: (() => Promise<void>) | undefined;
  afterEach(async () => {
    await close?.();
    close = undefined;
  });

  it("keeps an alien on the account and shows it to crewmates", async () => {
    const h = await setup();
    close = () => h.db.close();
    const alex = await h.login("alex");
    const sam = await h.login("sam");
    expect((await json<{ alien: unknown }>(await api(h.app, alex, "GET", "/me"))).alien).toBeNull();

    const saved = await api(h.app, alex, "PUT", "/me/alien", { ...pip, name: "  Sir   Pip " });
    expect(saved.status).toBe(200);
    expect(await json(saved)).toEqual({ ...pip, name: "Sir Pip", outfit: bare });
    expect((await json<{ alien: Alien }>(await api(h.app, alex, "GET", "/me"))).alien.name).toBe("Sir Pip");

    const crew = await json<Crew>(await api(h.app, alex, "POST", "/crews", { name: "Walkers" }));
    const invite = await json<{ token: string }>(await api(h.app, alex, "POST", `/crews/${crew.id}/invites`, {}));
    const joined = await json<Crew>(await api(h.app, sam, "POST", "/invites/redeem", { token: invite.token }));
    expect(joined.members.find((m) => m.id === alex.id)?.alien).toEqual({ ...pip, name: "Sir Pip", outfit: bare });
    expect(joined.members.find((m) => m.id === sam.id)?.alien).toBeNull();
  });

  it("can be saved before the profile and survives saving one", async () => {
    const h = await setup();
    close = () => h.db.close();
    const login = await h.app.request("/v1/dev/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ persona: "alex", adult: true }),
    });
    const { token, me } = await json<{ token: string; me: { id: string } }>(login);
    expect((await api(h.app, { token, id: me.id }, "PUT", "/me/alien", pip)).status).toBe(200);
    const alex = await h.login("alex");
    expect((await json<{ alien: Alien }>(await api(h.app, alex, "GET", "/me"))).alien).toEqual({ ...pip, outfit: bare });
  });

  it("refuses unknown looks and bad names", async () => {
    const h = await setup();
    close = () => h.db.close();
    const alex = await h.login("alex");
    for (const bad of [
      { ...pip, alien: "goblin" },
      { ...pip, coat: "plaid" },
      { ...pip, name: "   " },
      { ...pip, name: "x".repeat(15) },
      { ...pip, name: "P\u0000p" },
      { ...pip, extra: 1 },
    ]) {
      const response = await api(h.app, alex, "PUT", "/me/alien", bad);
      expect(response.status).toBe(422);
      expect(await errorCode(response)).toBe("invalid");
    }
    expect((await api(h.app, alex, "PUT", "/me/alien", { ...pip, name: "👨‍👩‍👧‍👦".repeat(14) })).status).toBe(200);
    expect((await api(h.app, null, "PUT", "/me/alien", pip)).status).toBe(401);
  });
});
