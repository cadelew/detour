import type { Hono } from "hono";
import { digestToken } from "../../src/accounts.js";
import type { Env } from "../../src/core.js";
import type { SQL } from "../../src/db.js";

export type Session = { token: string; id: string };

export async function api(
  app: Hono<Env>,
  session: Session | null,
  method: string,
  path: string,
  body?: unknown,
): Promise<Response> {
  const headers: Record<string, string> = {};
  if (session) headers.Authorization = `Bearer ${session.token}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  const init: RequestInit = { method, headers };
  if (body !== undefined) init.body = JSON.stringify(body);
  return app.request(`/v1${path}`, init);
}

export async function json<T>(response: Response): Promise<T> {
  return (await response.json()) as T;
}

export async function errorCode(response: Response): Promise<string> {
  const payload = await json<{ error: { code: string } }>(response);
  return payload.error.code;
}

/** For tests that need someone in more crews than a free account allows. */
export async function grantPro(db: SQL, userId: string, until = "2030-01-01T00:00:00.000Z"): Promise<void> {
  await db.query(
    `INSERT INTO pro_status (user_id, active_until, checked_at) VALUES ($1, $2, $2)
     ON CONFLICT (user_id) DO UPDATE SET active_until = EXCLUDED.active_until`,
    [userId, until],
  );
}

let made = 0;

/** A signed-in account beyond the three personas, written straight to the database. */
export async function makeUser(db: SQL, handle: string, complete = true): Promise<Session> {
  made += 1;
  const id = `00000000-0000-4000-9000-${String(made).padStart(12, "0")}`;
  const token = `test-token-${made}`;
  const now = "2027-01-15T18:00:00.000Z";
  await db.query(`INSERT INTO users (id, handle, created_at) VALUES ($1, $2, $3)`, [id, handle, now]);
  if (complete) {
    await db.query(
      `UPDATE users SET interests = '["outdoors","food","social"]'::jsonb, origin = 'campus',
         minutes = 60, budget_cents = 1500, radius_m = 2000, step_free = false
       WHERE id = $1`,
      [id],
    );
  }
  await db.query(
    `INSERT INTO auth_tokens (digest, user_id, expires_at, created_at) VALUES ($1, $2, $3, $4)`,
    [digestToken(token), id, "2030-01-01T00:00:00.000Z", now],
  );
  return { token, id };
}

export const WINDOW = {
  start: "2027-01-16T18:00:00.000Z",
  end: "2027-01-16T21:00:00.000Z",
};

export const PLAN_START = "2027-01-16T19:00:00.000Z";

export async function loginJo(
  app: Hono<Env>,
): Promise<Session> {
  const loginResponse = await app.request("/v1/dev/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ persona: "jo", adult: true }),
  });
  if (loginResponse.status !== 200) {
    throw new Error(`jo login failed: ${loginResponse.status}`);
  }
  const session = (await loginResponse.json()) as { token: string; me: { id: string } };
  const profileResponse = await app.request("/v1/me", {
    method: "PUT",
    headers: {
      Authorization: `Bearer ${session.token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      handle: "jojo",
      interests: ["outdoors", "culture", "creative"],
      origin: "campus",
      minutes: 60,
      budgetCents: 1500,
      radiusM: 2000,
      stepFree: false,
    }),
  });
  if (profileResponse.status !== 200) {
    throw new Error(`jo profile failed: ${profileResponse.status}`);
  }
  return { token: session.token, id: session.me.id };
}
