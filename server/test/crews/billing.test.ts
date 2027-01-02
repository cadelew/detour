import { afterEach, describe, expect, it, vi } from "vitest";
import type { BillingOptions } from "../../src/billing.js";
import { setup } from "../harness.js";
import { api, errorCode, json, type Session } from "./helpers.js";

const LATER = "2027-02-15T18:00:00.000Z";

describe("billing sync", () => {
  let harness: Awaited<ReturnType<typeof setup>>;

  afterEach(async () => {
    vi.restoreAllMocks();
    await harness.db.close();
  });

  async function boot(options?: BillingOptions) {
    harness = await setup(undefined, options);
    return { ...harness, alex: await harness.login("alex") };
  }

  async function sync(who: Session, claimedPro: boolean): Promise<boolean> {
    const response = await api(harness.app, who, "POST", "/billing/sync", { claimedPro });
    expect(response.status).toBe(200);
    return (await json<{ pro: boolean }>(response)).pro;
  }

  /** A RevenueCat that answers with whatever `entitlement` is at the time. */
  function revenueCat() {
    const state: { entitlement?: object; status: number; body?: string } = { status: 200 };
    const request = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) => {
      const entitlements = state.entitlement ? { detour_pro: state.entitlement } : {};
      return new Response(state.body ?? JSON.stringify({ subscriber: { entitlements } }), {
        status: state.status,
      });
    });
    const options: BillingOptions = {
      secretKey: "test-secret",
      mode: "production",
      fetch: request as typeof fetch,
    };
    return { state, request, options };
  }

  it("trusts a development claim for a day and clears it when withdrawn", async () => {
    const { alex, setNow } = await boot();
    expect(await sync(alex, true)).toBe(true);
    setNow(new Date("2027-01-16T18:00:01.000Z"));
    const rows = await harness.db.query(`SELECT 1 AS ok FROM pro_status WHERE active_until > $1`, [
      "2027-01-16T18:00:01.000Z",
    ]);
    expect(rows).toHaveLength(0);
    setNow(new Date("2027-01-15T18:00:00.000Z"));
    expect(await sync(alex, true)).toBe(true);
    expect(await sync(alex, false)).toBe(false);
  });

  it("ignores the claim in production and returns what is stored", async () => {
    const { alex, db } = await boot({ mode: "production" });
    expect(await sync(alex, true)).toBe(false);
    await db.query(
      `INSERT INTO pro_status (user_id, active_until, checked_at) VALUES ($1, $2, $2)`,
      [alex.id, LATER],
    );
    expect(await sync(alex, false)).toBe(true);
  });

  it("asks RevenueCat for this account and ignores the claim", async () => {
    const { state, request, options } = revenueCat();
    const { alex } = await boot(options);
    expect(await sync(alex, true)).toBe(false);
    expect(request.mock.calls[0]?.[0]).toBe(`https://api.revenuecat.com/v1/subscribers/${alex.id}`);
    expect(request.mock.calls[0]?.[1]?.headers).toEqual({ Authorization: "Bearer test-secret" });

    // A first-seen customer comes back as 201.
    state.status = 201;
    state.entitlement = { expires_date: "2027-02-15T18:00:00Z", grace_period_expires_date: null };
    expect(await sync(alex, false)).toBe(true);

    state.status = 200;
    state.entitlement = { expires_date: "2027-01-01T00:00:00Z", grace_period_expires_date: null };
    expect(await sync(alex, false)).toBe(false);
    // Still in the billing grace period.
    state.entitlement = { expires_date: "2027-01-01T00:00:00Z", grace_period_expires_date: "2027-02-01T00:00:00Z" };
    expect(await sync(alex, false)).toBe(true);
    // Lifetime.
    state.entitlement = { expires_date: null, grace_period_expires_date: null };
    expect(await sync(alex, false)).toBe(true);
    state.entitlement = undefined;
    expect(await sync(alex, false)).toBe(false);
  });

  it("keeps the stored answer when RevenueCat fails", async () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => undefined);
    const { state, request, options } = revenueCat();
    const { alex } = await boot(options);
    state.entitlement = { expires_date: LATER };
    expect(await sync(alex, false)).toBe(true);

    state.status = 500;
    expect(await sync(alex, false)).toBe(true);
    state.status = 200;
    for (const body of ["not json secret-body", "{}", '{"subscriber":{"entitlements":{"detour_pro":{}}}}']) {
      state.body = body;
      expect(await sync(alex, false)).toBe(true);
    }
    request.mockRejectedValueOnce(new Error("offline"));
    expect(await sync(alex, false)).toBe(true);
    expect(JSON.stringify(warn.mock.calls)).not.toContain("secret");
  });

  it("gives up on a slow RevenueCat", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => undefined);
    const hang = (_url: unknown, init?: RequestInit) =>
      new Promise<Response>((_resolve, reject) => {
        init?.signal?.addEventListener("abort", () => reject(init.signal!.reason));
      });
    const { alex } = await boot({ secretKey: "k", fetch: hang as typeof fetch, timeoutMs: 20 });
    expect(await sync(alex, true)).toBe(false);
  });

  it("requires a signed-in person and the claim field", async () => {
    const { app, alex } = await boot();
    expect((await api(app, null, "POST", "/billing/sync", { claimedPro: true })).status).toBe(401);
    const bad = await api(app, alex, "POST", "/billing/sync", {});
    expect(bad.status).toBe(422);
    expect(await errorCode(bad)).toBe("invalid");
  });
});
