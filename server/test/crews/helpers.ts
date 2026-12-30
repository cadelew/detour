import type { Hono } from "hono";
import type { Env } from "../../src/core.js";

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
