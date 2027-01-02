import { Hono } from "hono";
import type { Context } from "hono";
import {
  accountRoutes,
  handleDevLogin,
  handleSession,
  loadProfile,
  resolveBearer,
} from "./accounts.js";
import type { SupabaseAuth } from "./auth.js";
import { adventurousRoutes } from "./adventurous.js";
import { badgeRoutes } from "./badges.js";
import { billingFromEnv, billingRoutes, type BillingOptions } from "./billing.js";
import { ApiError, resolveCatalogMode, type Env } from "./core.js";
import { crewRoutes } from "./crews/index.js";
import { friendRoutes } from "./friends.js";
import { shopRoutes } from "./shop.js";
import { databaseKind, type Database } from "./db.js";
import { allowDevLogin } from "./mode.js";
import { questRoutes } from "./quests/index.js";

type RetryableError = ApiError & { retryAfter?: number };

function errorResponse(c: Context, error: ApiError): Response {
  const headers: Record<string, string> = {};
  if (error.status === 429) {
    const retryAfter = (error as RetryableError).retryAfter ?? 60;
    headers["Retry-After"] = String(retryAfter);
  }
  return c.json({ error: { code: error.code, message: error.message } }, error.status as 400, headers);
}

function isPublicPath(path: string): boolean {
  return (
    path === "/v1/health" ||
    path === "/health" ||
    path === "/v1/dev/login" ||
    path === "/dev/login" ||
    path === "/v1/auth/session" ||
    path === "/auth/session"
  );
}

function isAccountPath(path: string): boolean {
  return (
    path === "/v1/me" ||
    path === "/me" ||
    path === "/v1/me/alien" ||
    path === "/me/alien" ||
    path === "/v1/logout" ||
    path === "/logout" ||
    path === "/v1/account" ||
    path === "/account"
  );
}

export function createApp(
  db: Database,
  clock: () => Date = () => new Date(),
  auth: SupabaseAuth | null = null,
  billing: BillingOptions = billingFromEnv(),
): Hono<Env> {
  const app = new Hono<Env>();
  const v1 = new Hono<Env>();

  v1.use("*", async (c, next) => {
    c.set("db", db);
    c.set("auth", auth);
    c.set("now", clock());
    await next();
  });

  v1.get("/health", async (c) => {
    await db.query(`SELECT 1 AS ok`);
    return c.json({ ok: true, database: databaseKind(db) });
  });

  if (auth) {
    v1.post("/auth/session", handleSession);
  } else if (allowDevLogin()) {
    v1.post("/dev/login", async (c) => handleDevLogin(c));
  }

  v1.use("*", async (c, next) => {
    const path = new URL(c.req.url).pathname;
    if (isPublicPath(path)) {
      await next();
      return;
    }
    const userId = await resolveBearer(c.var.db, c.req.header("authorization"), c.var.now, auth);
    c.set("userId", userId);
    if (isAccountPath(path)) {
      await next();
      return;
    }
    const profile = await loadProfile(c.var.db, userId);
    if (!profile) {
      throw new ApiError(403, "onboarding_required", "Complete your profile to continue");
    }
    const catalogHeader = c.req.header("x-detour-catalog") ?? null;
    c.set("profile", profile);
    c.set("catalogHeader", catalogHeader);
    c.set("catalogMode", resolveCatalogMode(catalogHeader, profile.origin));
    await next();
  });

  v1.route("/", accountRoutes);
  v1.route("/", questRoutes);
  v1.route("/", crewRoutes);
  v1.route("/", shopRoutes);
  v1.route("/", friendRoutes);
  v1.route("/", badgeRoutes);
  v1.route("/", adventurousRoutes);
  v1.route("/", billingRoutes(billing));

  app.route("/v1", v1);

  app.notFound((c) =>
    c.json({ error: { code: "not_found", message: "Not found" } }, 404),
  );

  app.onError((error, c) => {
    if (error instanceof ApiError) {
      return errorResponse(c, error);
    }
    // Database errors can carry user data in other fields, so log only these.
    const { name, code, stack } = error as Error & { code?: unknown };
    console.error("Unhandled error", { name, code, stack });
    return c.json({ error: { code: "internal", message: "Internal error" } }, 500);
  });

  return app;
}
