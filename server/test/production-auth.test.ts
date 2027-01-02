import { SignJWT, createLocalJWKSet, exportJWK, generateKeyPair, type JWK } from "jose";
import { afterEach, beforeAll, describe, expect, it, vi } from "vitest";
import { createApp } from "../src/app.js";
import { createSupabaseAuth } from "../src/auth.js";
import { openEmbeddedDatabase, withoutSslMode, type OpenedDatabase } from "../src/db.js";
import { migrate } from "../src/migrate.js";
import { allowDevLogin, assertMode, readProductionConfig } from "../src/mode.js";

const URL_BASE = "https://project.supabase.test";
const NOW = new Date("2027-01-15T18:00:00.000Z");
const ANA = "aaaaaaaa-0000-4000-8000-000000000001";
const BEN = "bbbbbbbb-0000-4000-8000-000000000002";
type Pair = Awaited<ReturnType<typeof generateKeyPair>>;

let good: Pair;
let stranger: Pair;
let jwk: JWK;
let db: OpenedDatabase | undefined;

beforeAll(async () => {
  good = await generateKeyPair("ES256");
  stranger = await generateKeyPair("ES256");
  jwk = { ...(await exportJWK(good.publicKey)), kid: "k1", alg: "ES256" };
});
afterEach(async () => {
  await db?.close();
  db = undefined;
});

function token(
  sub: string,
  o: { key?: Pair; iss?: string; aud?: string; exp?: number; claims?: Record<string, unknown> } = {},
): Promise<string> {
  const seconds = Math.floor(NOW.getTime() / 1000);
  return new SignJWT(o.claims ?? {})
    .setProtectedHeader({ alg: "ES256", kid: "k1" })
    .setSubject(sub)
    .setIssuer(o.iss ?? `${URL_BASE}/auth/v1`)
    .setAudience(o.aud ?? "authenticated")
    .setExpirationTime(o.exp ?? seconds + 3600)
    .sign((o.key ?? good).privateKey);
}

async function start(deleteStatus = 200) {
  const request = vi.fn(async () => new Response(null, { status: deleteStatus }));
  db = await openEmbeddedDatabase();
  await migrate(db);
  const auth = createSupabaseAuth({
    url: `${URL_BASE}/`,
    secretKey: "test-secret",
    keys: createLocalJWKSet({ keys: [jwk] }),
    fetch: request as unknown as typeof fetch,
  });
  const app = createApp(db, () => NOW, auth);
  const call = (method: string, path: string, bearer?: string, json?: unknown) =>
    app.request(`/v1${path}`, {
      method,
      headers: {
        ...(bearer ? { Authorization: `Bearer ${bearer}` } : {}),
        ...(json === undefined ? {} : { "Content-Type": "application/json" }),
      },
      ...(json === undefined ? {} : { body: JSON.stringify(json) }),
    });
  return { call, request };
}

describe("Supabase sign-in", () => {
  it("creates one account per Supabase user and keeps people apart", async () => {
    const { call } = await start();
    const ana = await token(ANA);
    expect((await call("GET", "/me", ana)).status).toBe(401);
    for (let i = 0; i < 2; i += 1) {
      const response = await call("POST", "/auth/session", ana, { adult: true });
      expect(response.status).toBe(200);
      expect(await response.json()).toEqual({ id: ANA, profile: null, alien: null });
    }
    await call("POST", "/auth/session", await token(BEN), { adult: true });
    const me = (await (await call("GET", "/me", await token(BEN))).json()) as { id: string };
    expect(me.id).toBe(BEN);
    expect(await db!.query(`SELECT id FROM users`)).toHaveLength(2);
  });

  it("creates nothing without the adult affirmation", async () => {
    const { call } = await start();
    expect((await call("POST", "/auth/session", await token(ANA), { adult: false })).status).toBe(403);
    expect(await db!.query(`SELECT id FROM users`)).toHaveLength(0);
  });

  it("rejects tokens that are forged, expired, anonymous or meant for something else", async () => {
    const { call } = await start();
    await call("POST", "/auth/session", await token(ANA), { adult: true });
    const past = Math.floor(NOW.getTime() / 1000) - 60;
    const bad = [
      await token(ANA, { key: stranger }),
      await token(ANA, { exp: past }),
      await token(ANA, { iss: "https://other.supabase.test/auth/v1" }),
      await token(ANA, { aud: "anon" }),
      await token(ANA, { claims: { is_anonymous: true } }),
      "nonsense",
    ];
    for (const bearer of bad) {
      expect((await call("GET", "/me", bearer)).status).toBe(401);
      expect((await call("POST", "/auth/session", bearer, { adult: true })).status).toBe(401);
    }
  });

  it("reports a key outage as 503, not as a signed-out session", async () => {
    const auth = createSupabaseAuth({
      url: URL_BASE,
      secretKey: "test-secret",
      keys: async () => {
        throw new TypeError("fetch failed");
      },
    });
    await expect(auth.verify(await token(ANA), NOW)).rejects.toMatchObject({ status: 503 });
  });

  it("has no persona login", async () => {
    const { call } = await start();
    const response = await call("POST", "/dev/login", undefined, { persona: "alex", adult: true });
    expect(response.status).toBe(404);
    expect(allowDevLogin("production")).toBe(false);
  });

  it.each([200, 404])("deletes the sign-in and the rows (Supabase says %i)", async (status) => {
    const { call, request } = await start(status);
    const ana = await token(ANA);
    await call("POST", "/auth/session", ana, { adult: true });
    expect((await call("DELETE", "/account", ana)).status).toBe(200);
    expect(request).toHaveBeenCalledWith(
      `${URL_BASE}/auth/v1/admin/users/${ANA}`,
      expect.objectContaining({ method: "DELETE" }),
    );
    expect((await call("GET", "/me", ana)).status).toBe(401);
  });

  it("keeps the account when Supabase can't delete the sign-in", async () => {
    const { call } = await start(500);
    const ana = await token(ANA);
    await call("POST", "/auth/session", ana, { adult: true });
    expect((await call("DELETE", "/account", ana)).status).toBe(503);
    expect((await call("GET", "/me", ana)).status).toBe(200);
  });
});

describe("production database and settings", () => {
  it("locks every table, including on a later start", async () => {
    db = await openEmbeddedDatabase();
    await migrate(db);
    await db.exec(`CREATE TABLE added_later (id int)`);
    await migrate(db);
    const open = await db.query(
      `SELECT relname FROM pg_class
       WHERE relnamespace = 'public'::regnamespace AND relkind = 'r' AND NOT relrowsecurity`,
    );
    expect(open).toEqual([]);
  });

  it("shows nothing to a role that isn't the server", async () => {
    const { call } = await start();
    await call("POST", "/auth/session", await token(ANA), { adult: true });
    await db!.exec(`CREATE ROLE anon; GRANT SELECT ON users TO anon; SET ROLE anon;`);
    expect(await db!.query(`SELECT id FROM users`)).toEqual([]);
    await db!.exec(`RESET ROLE`);
    expect(await db!.query(`SELECT id FROM users`)).toHaveLength(1);
  });

  it("refuses to start half configured", () => {
    expect(() => assertMode(undefined)).toThrow();
    expect(() => assertMode("prod")).toThrow();
    expect(() => readProductionConfig({ SUPABASE_URL: URL_BASE })).toThrow(
      "Production needs DATABASE_URL, DATABASE_CA_CERT, SUPABASE_SECRET_KEY",
    );
  });

  it("lets the certificate settings win over the URL", () => {
    expect(withoutSslMode("postgres://u:p@h:5432/db?sslmode=require&a=1")).toBe(
      "postgres://u:p@h:5432/db?a=1",
    );
  });
});
