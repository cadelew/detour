import { Hono } from "hono";
import { z } from "zod";
import { loadProfile } from "../accounts.js";
import { ApiError, body, resolveCatalogMode, type Env } from "../core.js";
import { loadCandidateById, sumXp } from "./catalog.js";
import { isId } from "./ids.js";
import { completeSession, listMemories, loadRecap } from "./journal.js";
import { findRankedQuest, selectTodayQuests } from "./rank.js";
import {
  abandonSession,
  acceptQuest,
  loadActiveSession,
  lockUser,
  rankedEligible,
} from "./sessions.js";
import { streakStatus } from "./streak.js";

const emptyBody = z.object({}).strict();
const completeBody = z.object({ method: z.literal("self") }).strict();

export const questRoutes = new Hono<Env>();

questRoutes.get("/today", async (c) => {
  const ranked = await rankedEligible(
    c.var.db,
    c.var.userId,
    c.var.profile,
    c.var.now,
    c.var.catalogMode,
  );
  const active = await loadActiveSession(c.var.db, c.var.userId, c.var.now);
  const totalXP = await sumXp(c.var.db, c.var.userId);
  return c.json({
    quests: selectTodayQuests(ranked),
    active,
    totalXP,
  });
});

questRoutes.get("/quests", async (c) => {
  const ranked = await rankedEligible(
    c.var.db,
    c.var.userId,
    c.var.profile,
    c.var.now,
    c.var.catalogMode,
  );
  return c.json({ quests: ranked.slice(0, 50) });
});

questRoutes.get("/quests/:id", async (c) => {
  const id = c.req.param("id");
  if (!isId(id)) {
    throw new ApiError(422, "invalid", "Quest id must be a lowercase UUID");
  }
  const candidate = await loadCandidateById(c.var.db, id);
  if (!candidate || !candidate.visible) {
    throw new ApiError(404, "not_found", "Quest not found");
  }
  const ranked = await rankedEligible(
    c.var.db,
    c.var.userId,
    c.var.profile,
    c.var.now,
    c.var.catalogMode,
  );
  const quest = findRankedQuest(ranked, id);
  if (!quest) {
    throw new ApiError(409, "unavailable", "That quest is no longer eligible");
  }
  return c.json(quest);
});

questRoutes.post("/quests/:id/accept", async (c) => {
  const id = c.req.param("id");
  if (!isId(id)) {
    throw new ApiError(422, "invalid", "Quest id must be a lowercase UUID");
  }
  await body(c, emptyBody);
  const key = c.req.header("Idempotency-Key");
  if (!isId(key)) {
    throw new ApiError(422, "invalid", "Idempotency-Key must be a lowercase UUID");
  }
  const session = await acceptQuest(
    c.var.db,
    c.var.userId,
    c.var.profile,
    c.var.now,
    id,
    key,
    c.var.catalogHeader,
  );
  return c.json(session);
});

questRoutes.delete("/sessions/:id", async (c) => {
  const id = c.req.param("id");
  if (!isId(id)) {
    throw new ApiError(422, "invalid", "Session id must be a lowercase UUID");
  }
  await abandonSession(c.var.db, c.var.userId, id);
  return c.json({ ok: true });
});

questRoutes.post("/sessions/:id/complete", async (c) => {
  const id = c.req.param("id");
  if (!isId(id)) {
    throw new ApiError(422, "invalid", "Session id must be a lowercase UUID");
  }
  await body(c, completeBody);
  const result = await completeSession(
    c.var.db,
    c.var.userId,
    c.var.now,
    id,
    c.var.catalogMode,
    c.var.catalogHeader,
    c.req.header("x-detour-timezone") ?? null,
  );
  return c.json(result);
});

questRoutes.get("/streak", async (c) => {
  const status = await c.var.db.tx(async (sql) => {
    await lockUser(sql, c.var.userId);
    return streakStatus(sql, c.var.userId, c.var.now, c.req.header("x-detour-timezone") ?? null);
  });
  return c.json(status);
});

questRoutes.get("/memories", async (c) => {
  const memories = await listMemories(c.var.db, c.var.userId);
  return c.json({ memories });
});

questRoutes.get("/recap", async (c) => {
  const profile = (await loadProfile(c.var.db, c.var.userId)) ?? c.var.profile;
  const catalogMode = resolveCatalogMode(c.var.catalogHeader, profile.origin);
  const recap = await loadRecap(c.var.db, c.var.userId, c.var.now, catalogMode, c.req.header("x-detour-timezone") ?? null);
  return c.json(recap);
});
