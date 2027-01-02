import { randomUUID } from "node:crypto";
import { afterEach, describe, expect, it } from "vitest";
import { api, errorCode, json, type Session } from "./crews/helpers.js";
import { setup } from "./harness.js";

const pip = { alien: "noodle", coat: "original", name: "Pip" };
const bare = { hat: null, glasses: null, neck: null };
type Wallet = { coins: number; ownedCoats: string[]; ownedItems: string[]; itemPrices: Record<string, number> };

describe("outfits", () => {
  let h: Awaited<ReturnType<typeof setup>>;
  afterEach(async () => {
    await h.db.close();
  });

  async function boot(coins = 0) {
    h = await setup();
    const alex = await h.login("alex");
    await api(h.app, alex, "PUT", "/me/alien", pip);
    if (coins > 0) {
      await h.db.query(
        `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
         VALUES ($1, $2, $3, 'quest', '2027-01-01', now())`,
        [randomUUID(), alex.id, coins],
      );
    }
    return alex;
  }

  const buy = (who: Session, items: unknown) => api(h.app, who, "POST", "/shop/buy", { items });
  const wallet = async (who: Session) => json<Wallet>(await api(h.app, who, "GET", "/wallet"));
  const wear = (who: Session, outfit?: unknown) =>
    api(h.app, who, "PUT", "/me/alien", outfit === undefined ? pip : { ...pip, outfit });
  const worn = async (who: Session) =>
    (await json<{ alien: { outfit: unknown } }>(await api(h.app, who, "GET", "/me"))).alien.outfit;
  const spent = () =>
    h.db.query<{ amount: number }>(`SELECT amount AS amount FROM coin_ledger WHERE reason = 'purchase' ORDER BY amount`);

  async function expectError(response: Response, status: number, code: string) {
    expect(response.status).toBe(status);
    expect(await errorCode(response)).toBe(code);
  }

  it("buys coats and wearables together, once", async () => {
    const alex = await boot(200);
    expect((await wallet(alex)).itemPrices).toMatchObject({ beanie: 40, crown: 240, medal: 160 });
    expect((await wallet(alex)).itemPrices).not.toHaveProperty("moss");

    const bought = await json<Wallet>(await buy(alex, ["moss", "beanie", "round"]));
    expect(bought).toMatchObject({ coins: 60, ownedCoats: ["original", "moss"], ownedItems: ["beanie", "round"] });
    expect(await json(await buy(alex, ["moss", "beanie", "round"]))).toEqual(bought);
    expect(await spent()).toEqual([{ amount: -60 }, { amount: -40 }, { amount: -40 }]);
    // Owned ids are free, so only the new one is paid for.
    expect(await json<Wallet>(await buy(alex, ["beanie", "scarf"]))).toMatchObject({ coins: 10 });
  });

  it("charges once when the same purchase races", async () => {
    const alex = await boot(100);
    const responses = await Promise.all([buy(alex, ["cap"]), buy(alex, ["cap"])]);
    expect(responses.map((response) => response.status)).toEqual([200, 200]);
    expect((await wallet(alex)).coins).toBe(40);
  });

  it("buys nothing when short", async () => {
    const alex = await boot(79);
    await expectError(await buy(alex, ["beanie", "round"]), 409, "not_enough_coins");
    expect(await wallet(alex)).toMatchObject({ coins: 79, ownedItems: [] });
    expect(await spent()).toEqual([]);
  });

  it("refuses unknown ids and bad lists", async () => {
    const alex = await boot(1000);
    await expectError(await buy(alex, ["beanie", "monocle"]), 404, "not_found");
    await expectError(await buy(alex, ["original"]), 404, "not_found");
    await expectError(await buy(alex, ["toString"]), 404, "not_found");
    for (const bad of [[], ["cap", "cap"], ["cap", "bow", "round", "moss", "mint"], "cap"]) {
      await expectError(await buy(alex, bad), 422, "invalid");
    }
    expect((await wallet(alex)).coins).toBe(1000);
  });

  it("wears what is owned, and an app without outfits leaves it alone", async () => {
    const alex = await boot(200);
    await buy(alex, ["beanie", "shades", "bow"]);
    const outfit = { hat: "beanie", glasses: "shades", neck: "bow" };
    expect(await json(await wear(alex, outfit))).toEqual({ ...pip, outfit });
    expect(await worn(alex)).toEqual(outfit);

    expect(await json(await wear(alex))).toEqual({ ...pip, outfit });
    expect(await worn(alex)).toEqual(outfit);

    expect(await json(await wear(alex, { hat: "beanie", glasses: null }))).toEqual({
      ...pip,
      outfit: { ...bare, hat: "beanie" },
    });
    await wear(alex, {});
    expect(await worn(alex)).toEqual(bare);
  });

  it("refuses the wrong slot, unknown ids and things not owned", async () => {
    const alex = await boot(100);
    await buy(alex, ["beanie"]);
    await wear(alex, { hat: "beanie" });
    for (const bad of [{ neck: "beanie" }, { hat: "fez" }, { feet: null }, null]) {
      await expectError(await wear(alex, bad), 422, "invalid");
    }
    await expectError(await wear(alex, { hat: "crown" }), 403, "not_owned");
    await expectError(await wear(alex, { hat: "beanie", neck: "bow" }), 403, "not_owned");
    expect(await worn(alex)).toEqual({ ...bare, hat: "beanie" });
  });

  it("shows the outfit to friends and deletes items with the account", async () => {
    const alex = await boot(100);
    const sam = await h.login("sam");
    await buy(alex, ["cap"]);
    await wear(alex, { hat: "cap" });
    await api(h.app, alex, "POST", "/friends", { userId: sam.id });
    await api(h.app, sam, "POST", "/friends", { userId: alex.id });
    const alien = { ...pip, outfit: { ...bare, hat: "cap" } };
    expect(await json(await api(h.app, sam, "GET", "/friends"))).toMatchObject({ people: [{ alien }] });
    expect(await json(await api(h.app, sam, "GET", `/people/${alex.id}`))).toMatchObject({ alien });

    const secured = await h.db.query<{ on: boolean }>(
      `SELECT relrowsecurity AS on FROM pg_class WHERE oid = 'owned_items'::regclass`,
    );
    expect(secured).toEqual([{ on: true }]);
    expect((await api(h.app, alex, "DELETE", "/account")).status).toBe(200);
    expect(await h.db.query(`SELECT 1 AS ok FROM owned_items`)).toEqual([]);
  });
});
