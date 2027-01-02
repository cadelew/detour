import type { Hono } from "hono";
import { DEFAULT_PROFILE_FIELDS, type Persona } from "../src/accounts.js";
import { createApp } from "../src/app.js";
import type { BillingOptions } from "../src/billing.js";
import type { Env } from "../src/core.js";
import { openEmbeddedDatabase, type Database } from "../src/db.js";
import { migrate } from "../src/migrate.js";

export const DEFAULT_TEST_NOW = new Date("2027-01-15T18:00:00.000Z");

/** Persona `jo` is only two characters; handles must match `[a-z0-9_]{3,20}`. */
export const PERSONA_HANDLES = {
  alex: "alex",
  sam: "sam",
  jo: "jojo",
} as const;

export async function setup(
  now: Date = DEFAULT_TEST_NOW,
  // No RevenueCat key unless a test brings a fake one, whatever the shell has set.
  billing?: BillingOptions,
): Promise<{
  app: Hono<Env>;
  db: Database;
  login: (persona: "alex" | "sam" | "jo") => Promise<{ token: string; id: string }>;
  setNow: (date: Date) => void;
}> {
  if (!process.env.DETOUR_MODE) {
    process.env.DETOUR_MODE = "test";
  }

  const db = await openEmbeddedDatabase();
  await migrate(db);

  let current = new Date(now.getTime());
  const app = createApp(db, () => new Date(current.getTime()), null, billing ?? { mode: "test" });

  const login = async (persona: Persona) => {
    const loginResponse = await app.request("/v1/dev/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ persona, adult: true }),
    });
    if (loginResponse.status !== 200) {
      throw new Error(`login failed for ${persona}: ${loginResponse.status}`);
    }
    const session = (await loginResponse.json()) as {
      token: string;
      me: { id: string };
    };
    const profileResponse = await app.request("/v1/me", {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${session.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        handle: PERSONA_HANDLES[persona],
        interests: ["outdoors", "culture", "creative"],
        ...DEFAULT_PROFILE_FIELDS,
      }),
    });
    if (profileResponse.status !== 200) {
      throw new Error(`profile setup failed for ${persona}: ${profileResponse.status}`);
    }
    return { token: session.token, id: session.me.id };
  };

  return {
    app,
    db,
    login,
    setNow: (date: Date) => {
      current = new Date(date.getTime());
    },
  };
}
