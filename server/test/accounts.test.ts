import { afterEach, describe, expect, it } from "vitest";
import { digestToken } from "../src/accounts.js";
import { createApp } from "../src/app.js";
import { openEmbeddedDatabase } from "../src/db.js";
import { migrate } from "../src/migrate.js";
import { assertLocalOrTest } from "../src/mode.js";
import { setup } from "./harness.js";

type ErrorBody = { error: { code: string; message: string } };

async function readError(response: Response): Promise<ErrorBody> {
  return (await response.json()) as ErrorBody;
}

describe("accounts platform", () => {
  let close: (() => Promise<void>) | undefined;

  afterEach(async () => {
    if (close) await close();
    close = undefined;
  });

  it("returns embedded health after migrate", async () => {
    const harness = await setup();
    close = () => harness.db.close();
    const response = await harness.app.request("/v1/health");
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true, database: "embedded" });
  });

  it("rejects missing and expired credentials", async () => {
    const harness = await setup();
    close = () => harness.db.close();

    const missing = await harness.app.request("/v1/me");
    expect(missing.status).toBe(401);
    expect((await readError(missing)).error.code).toBe("unauthorized");

    const session = await harness.login("alex");
    harness.setNow(new Date("2027-01-16T18:00:00.001Z"));
    const expired = await harness.app.request("/v1/me", {
      headers: { Authorization: `Bearer ${session.token}` },
    });
    expect(expired.status).toBe(401);
    expect((await readError(expired)).error.code).toBe("unauthorized");
  });

  it("enforces the age gate before creating a persona", async () => {
    const harness = await setup();
    close = () => harness.db.close();

    const denied = await harness.app.request("/v1/dev/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ persona: "alex", adult: false }),
    });
    expect(denied.status).toBe(403);
    expect((await readError(denied)).error.code).toBe("age_required");

    const users = await harness.db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM users`,
    );
    expect(users[0]?.count).toBe(0);

    const tokens = await harness.db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM auth_tokens`,
    );
    expect(tokens[0]?.count).toBe(0);
  });

  it("recovers the same persona id until deletion", async () => {
    const harness = await setup();
    close = () => harness.db.close();

    const first = await harness.login("alex");
    const secondLogin = await harness.app.request("/v1/dev/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ persona: "alex", adult: true }),
    });
    const second = (await secondLogin.json()) as { me: { id: string }; token: string };
    expect(second.me.id).toBe(first.id);

    const stored = await harness.db.query<{ digest: string }>(
      `SELECT digest AS digest FROM auth_tokens`,
    );
    expect(stored.some((row) => row.digest === first.token)).toBe(false);
    expect(stored.some((row) => row.digest === digestToken(first.token))).toBe(true);

    const deleted = await harness.app.request("/v1/account", {
      method: "DELETE",
      headers: { Authorization: `Bearer ${first.token}` },
    });
    expect(deleted.status).toBe(200);

    const stale = await harness.app.request("/v1/me", {
      headers: { Authorization: `Bearer ${first.token}` },
    });
    expect(stale.status).toBe(401);

    const rejoined = await harness.login("alex");
    expect(rejoined.id).not.toBe(first.id);
  });

  it("rejects handle collisions after normalization", async () => {
    const harness = await setup();
    close = () => harness.db.close();
    await harness.login("alex");
    const sam = await harness.login("sam");

    const collision = await harness.app.request("/v1/me", {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${sam.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        handle: " Alex ",
        interests: ["outdoors", "culture", "creative"],
        origin: "campus",
        minutes: 60,
        budgetCents: 1500,
        radiusM: 2000,
        stepFree: false,
      }),
    });
    expect(collision.status).toBe(409);
    expect((await readError(collision)).error.code).toBe("handle_taken");
  });

  it("lets harness login complete a valid unique handle for every persona", async () => {
    const harness = await setup();
    close = () => harness.db.close();

    const alex = await harness.login("alex");
    const sam = await harness.login("sam");
    const jo = await harness.login("jo");

    const profiles = await Promise.all(
      [alex, sam, jo].map(async (session) => {
        const response = await harness.app.request("/v1/me", {
          headers: { Authorization: `Bearer ${session.token}` },
        });
        expect(response.status).toBe(200);
        return (await response.json()) as { id: string; profile: { handle: string } };
      }),
    );

    expect(profiles.map((row) => row.profile.handle)).toEqual(["alex", "sam", "jojo"]);
    expect(new Set(profiles.map((row) => row.profile.handle)).size).toBe(3);
    expect(jo.id).not.toBe(alex.id);
  });

  it("accepts origin anywhere and does not rewrite it on login", async () => {
    const harness = await setup();
    close = () => harness.db.close();
    const alex = await harness.login("alex");

    const saved = await harness.app.request("/v1/me", {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${alex.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        handle: "alex",
        interests: ["outdoors", "culture", "creative"],
        origin: "anywhere",
        minutes: 60,
        budgetCents: 1500,
        radiusM: 2000,
        stepFree: false,
      }),
    });
    expect(saved.status).toBe(200);
    expect(((await saved.json()) as { profile: { origin: string } }).profile.origin).toBe("anywhere");

    const again = await harness.app.request("/v1/dev/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ persona: "alex", adult: true }),
    });
    const session = (await again.json()) as { me: { profile: { origin: string } } };
    expect(session.me.profile.origin).toBe("anywhere");
  });

  it("requires a completed profile for feature routes", async () => {
    const harness = await setup();
    close = () => harness.db.close();

    const login = await harness.app.request("/v1/dev/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ persona: "jo", adult: true }),
    });
    const session = (await login.json()) as { token: string; me: { profile: unknown } };
    expect(session.me.profile).toBeNull();

    const today = await harness.app.request("/v1/today", {
      headers: { Authorization: `Bearer ${session.token}` },
    });
    expect(today.status).toBe(403);
    expect((await readError(today)).error.code).toBe("onboarding_required");
  });

  it("cascades account deletion through owned rows", async () => {
    const harness = await setup();
    close = () => harness.db.close();
    const alex = await harness.login("alex");

    const created = await harness.app.request("/v1/crews", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${alex.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name: "Trail" }),
    });
    expect(created.status).toBe(200);

    const deleted = await harness.app.request("/v1/account", {
      method: "DELETE",
      headers: { Authorization: `Bearer ${alex.token}` },
    });
    expect(deleted.status).toBe(200);

    const users = await harness.db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM users WHERE id = $1`,
      [alex.id],
    );
    const tokens = await harness.db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM auth_tokens WHERE user_id = $1`,
      [alex.id],
    );
    const crews = await harness.db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM crews WHERE owner_id = $1`,
      [alex.id],
    );
    expect(users[0]?.count).toBe(0);
    expect(tokens[0]?.count).toBe(0);
    expect(crews[0]?.count).toBe(0);
  });

  it("rolls back a failed transaction", async () => {
    const db = await openEmbeddedDatabase();
    close = () => db.close();
    await migrate(db);
    await expect(
      db.tx(async (sql) => {
        await sql.query(
          `INSERT INTO users (id, persona, created_at) VALUES ($1, $2, $3)`,
          ["30000000-0000-4000-8000-000000000001", "alex", "2027-01-15T18:00:00.000Z"],
        );
        throw new Error("boom");
      }),
    ).rejects.toThrow("boom");
    const users = await db.query<{ count: number }>(`SELECT COUNT(*)::int AS count FROM users`);
    expect(users[0]?.count).toBe(0);
  });
});

describe("mode gates", () => {
  it("refuses startup outside local and test", () => {
    expect(() => assertLocalOrTest("production")).toThrow(/refuses to start/);
    expect(() => assertLocalOrTest(undefined)).toThrow(/refuses to start/);
    expect(assertLocalOrTest("local")).toBe("local");
    expect(assertLocalOrTest("test")).toBe("test");
  });

  it("hides the dev login endpoint outside local and test", async () => {
    const previous = process.env.DETOUR_MODE;
    process.env.DETOUR_MODE = "production";
    const db = await openEmbeddedDatabase();
    try {
      await migrate(db);
      const app = createApp(db);
      const health = await app.request("/v1/health");
      expect(health.status).toBe(200);
      const login = await app.request("/v1/dev/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ persona: "alex", adult: true }),
      });
      expect(login.status).toBe(404);
    } finally {
      await db.close();
      if (previous === undefined) delete process.env.DETOUR_MODE;
      else process.env.DETOUR_MODE = previous;
    }
  });
});
