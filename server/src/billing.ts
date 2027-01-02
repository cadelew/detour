import { Hono } from "hono";
import { z } from "zod";
import { body, type Env } from "./core.js";
import type { SQL } from "./db.js";
import { isLocalOrTest, readMode } from "./mode.js";

const ENTITLEMENT = "detour_pro";
const SUBSCRIBERS_URL = "https://api.revenuecat.com/v1/subscribers/";
const TIMEOUT_MS = 4000;
/** RevenueCat gives a lifetime purchase no expiry. */
const LIFETIME = "9999-12-31T00:00:00.000Z";
/** How long a development build's own claim lasts. */
const CLAIM_MS = 24 * 60 * 60 * 1000;

const SyncBody = z.strictObject({ claimedPro: z.boolean() });

export type BillingOptions = {
  secretKey?: string;
  mode?: string;
  fetch?: typeof fetch;
  timeoutMs?: number;
};

export function billingFromEnv(env: NodeJS.ProcessEnv = process.env): BillingOptions {
  return { secretKey: env.REVENUECAT_SECRET_KEY?.trim() || undefined, mode: readMode(env) };
}

export async function isPro(sql: SQL, userId: string, now: Date): Promise<boolean> {
  const rows = await sql.query(
    `SELECT 1 AS ok FROM pro_status WHERE user_id = $1 AND active_until > $2`,
    [userId, now.toISOString()],
  );
  return rows.length > 0;
}

async function store(sql: SQL, userId: string, activeUntil: string | null, now: Date): Promise<void> {
  await sql.query(
    `INSERT INTO pro_status (user_id, active_until, checked_at) VALUES ($1, $2, $3)
     ON CONFLICT (user_id) DO UPDATE
       SET active_until = EXCLUDED.active_until, checked_at = EXCLUDED.checked_at`,
    [userId, activeUntil, now.toISOString()],
  );
}

type Entitlement = { expires_date?: unknown; grace_period_expires_date?: unknown };

/** The latest date the entitlement is good for, or null without one. Throws on an unreadable answer. */
function activeUntil(payload: unknown): string | null {
  const entitlements = (payload as { subscriber?: { entitlements?: Record<string, Entitlement> } })
    ?.subscriber?.entitlements;
  if (!entitlements) throw new Error("unexpected response");
  const entitlement = entitlements[ENTITLEMENT];
  if (!entitlement) return null;
  if (entitlement.expires_date === null) return LIFETIME;
  const dates = [entitlement.expires_date, entitlement.grace_period_expires_date]
    .filter((date) => date != null)
    .map((date) => Date.parse(String(date)));
  if (entitlement.expires_date === undefined || dates.some(Number.isNaN)) {
    throw new Error("unexpected response");
  }
  return new Date(Math.max(...dates)).toISOString();
}

/** Asks RevenueCat. Undefined means it could not say, so what is stored should stand. */
async function lookup(options: BillingOptions, userId: string): Promise<string | null | undefined> {
  const request = options.fetch ?? fetch;
  try {
    const response = await request(SUBSCRIBERS_URL + encodeURIComponent(userId), {
      headers: { Authorization: `Bearer ${options.secretKey}` },
      signal: AbortSignal.timeout(options.timeoutMs ?? TIMEOUT_MS),
    });
    // 201 means RevenueCat had not seen this customer yet.
    if (!response.ok) {
      console.warn("RevenueCat lookup failed", response.status);
      return undefined;
    }
    return activeUntil(await response.json());
  } catch (error) {
    // Only the kind of failure: messages can quote the body or the request.
    console.warn("RevenueCat lookup failed", (error as Error).name);
    return undefined;
  }
}

export function billingRoutes(options: BillingOptions): Hono<Env> {
  const routes = new Hono<Env>();
  routes.post("/billing/sync", async (c) => {
    const { claimedPro } = await body(c, SyncBody);
    const { db, userId, now } = c.var;
    if (options.secretKey) {
      const until = await lookup(options, userId);
      if (until !== undefined) await store(db, userId, until, now);
    } else if (isLocalOrTest(options.mode)) {
      const until = claimedPro ? new Date(now.getTime() + CLAIM_MS).toISOString() : null;
      await store(db, userId, until, now);
    }
    return c.json({ pro: await isPro(db, userId, now) });
  });
  return routes;
}
