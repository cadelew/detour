import { createHash, randomBytes, randomUUID } from "node:crypto";
import { Hono, type Context } from "hono";
import { z } from "zod";
import type { SupabaseAuth } from "./auth.js";
import { ApiError, body, type Alien, type Env, type Profile } from "./core.js";
import { isUniqueViolation, type Database, type SQL } from "./db.js";
import { WEARABLES } from "./quests/rewards.js";

export const TOKEN_TTL_MS = 24 * 60 * 60 * 1000;
export const PERSONAS = ["alex", "sam", "jo"] as const;
export type Persona = (typeof PERSONAS)[number];

export const INTERESTS = [
  "outdoors",
  "culture",
  "creative",
  "food",
  "social",
  "sports",
] as const;
export const ORIGINS = ["campus", "downtown", "southside", "anywhere"] as const;
export const MINUTES = [15, 30, 60, 120] as const;

export const DEFAULT_PROFILE_FIELDS = {
  origin: "campus",
  minutes: 60,
  budgetCents: 1500,
  radiusM: 2000,
  stepFree: false,
} as const;

const LoginBody = z.strictObject({
  persona: z.enum(PERSONAS),
  adult: z.boolean(),
});

const SessionBody = z.strictObject({ adult: z.boolean() });

const EmptyBody = z.strictObject({});

const ProfileBody = z.strictObject({
  handle: z.string(),
  interests: z.array(z.string()),
  origin: z.string(),
  minutes: z.number().int(),
  budgetCents: z.number().int(),
  radiusM: z.number().int(),
  stepFree: z.boolean(),
});

export const ALIEN_KINDS = ["sunny", "oneEye", "noodle"] as const;
export const ALIEN_COATS = ["original", "moss", "bubblegum", "grape", "mint"] as const;
const ALIEN_NAME_LIMIT = 14;

const slot = <T extends string>(prices: Record<T, number>) =>
  z.enum(Object.keys(prices) as [T, ...T[]]).nullable().optional();

const OutfitBody = z.strictObject({
  hat: slot(WEARABLES.hat),
  glasses: slot(WEARABLES.glasses),
  neck: slot(WEARABLES.neck),
});

const AlienBody = z.strictObject({
  alien: z.enum(ALIEN_KINDS),
  coat: z.enum(ALIEN_COATS),
  name: z.string(),
  /** Left out by older apps, which leaves the outfit as it is. */
  outfit: OutfitBody.optional(),
});

export type AlienColumns = {
  alienKind: string | null;
  alienCoat: string | null;
  alienName: string | null;
  outfitHat: string | null;
  outfitGlasses: string | null;
  outfitNeck: string | null;
};

/** What to select from `users` for `alienFromRow`. */
export const ALIEN_COLUMNS = `alien_kind AS "alienKind", alien_coat AS "alienCoat", alien_name AS "alienName",
  outfit_hat AS "outfitHat", outfit_glasses AS "outfitGlasses", outfit_neck AS "outfitNeck"`;

type UserRow = AlienColumns & {
  id: string;
  persona: string | null;
  handle: string | null;
  interests: unknown;
  origin: string | null;
  minutes: number | null;
  budgetCents: number | null;
  radiusM: number | null;
  stepFree: boolean | null;
};

type TokenRow = {
  userId: string;
  expiresAt: string;
};

export type Me = {
  id: string;
  profile: Profile | null;
  alien: Alien | null;
};

export function digestToken(token: string): string {
  return createHash("sha256").update(token).digest("hex");
}

export function mintToken(): string {
  return randomBytes(32).toString("base64url");
}

export function normalizeHandle(handle: string): string {
  return handle.trim().toLowerCase();
}

export function parseProfile(input: z.infer<typeof ProfileBody>): Profile {
  const handle = normalizeHandle(input.handle);
  if (!/^[a-z0-9_]{3,20}$/.test(handle)) {
    throw new ApiError(422, "invalid", "Handle must be 3–20 characters of a-z, 0-9, or underscore");
  }
  const interests = input.interests.map((item) => item.trim());
  if (interests.length < 3 || interests.length > 5) {
    throw new ApiError(422, "invalid", "Pick 3 to 5 interests");
  }
  if (new Set(interests).size !== interests.length) {
    throw new ApiError(422, "invalid", "Interests must be unique");
  }
  for (const interest of interests) {
    if (!(INTERESTS as readonly string[]).includes(interest)) {
      throw new ApiError(422, "invalid", "Unknown interest");
    }
  }
  if (!(ORIGINS as readonly string[]).includes(input.origin)) {
    throw new ApiError(422, "invalid", "Unknown origin");
  }
  if (!(MINUTES as readonly number[]).includes(input.minutes)) {
    throw new ApiError(422, "invalid", "Minutes must be 15, 30, 60, or 120");
  }
  if (input.budgetCents < 0 || input.budgetCents > 10000) {
    throw new ApiError(422, "invalid", "Budget must be between 0 and 10000 cents");
  }
  if (input.radiusM < 100 || input.radiusM > 5000) {
    throw new ApiError(422, "invalid", "Radius must be between 100 and 5000 meters");
  }
  return {
    handle,
    interests,
    origin: input.origin,
    minutes: input.minutes,
    budgetCents: input.budgetCents,
    radiusM: input.radiusM,
    stepFree: input.stepFree,
  };
}

export function parseAlien(input: z.infer<typeof AlienBody>): Omit<Alien, "outfit"> {
  const name = input.name.replace(/\s+/g, " ").trim();
  // Counted the way people count: one emoji is one character, however it is built.
  const length = [...new Intl.Segmenter().segment(name)].length;
  if (length < 1 || length > ALIEN_NAME_LIMIT || name.length > 200 || /\p{Cc}/u.test(name)) {
    throw new ApiError(422, "invalid", "Alien names are 1 to 14 characters");
  }
  return { alien: input.alien, coat: input.coat, name };
}

export function alienFromRow(row: AlienColumns): Alien | null {
  if (!row.alienKind || !row.alienCoat || !row.alienName) return null;
  return {
    alien: row.alienKind,
    coat: row.alienCoat,
    name: row.alienName,
    outfit: { hat: row.outfitHat, glasses: row.outfitGlasses, neck: row.outfitNeck },
  };
}

function meFromRow(row: UserRow): Me {
  return { id: row.id, profile: profileFromRow(row), alien: alienFromRow(row) };
}

function parseInterests(value: unknown): string[] | null {
  if (value == null) return null;
  if (typeof value === "string") {
    try {
      return parseInterests(JSON.parse(value));
    } catch {
      return null;
    }
  }
  if (Array.isArray(value) && value.every((item) => typeof item === "string")) {
    return value;
  }
  return null;
}

export function profileFromRow(row: UserRow): Profile | null {
  const interests = parseInterests(row.interests);
  if (
    !row.handle ||
    !interests ||
    !row.origin ||
    row.minutes == null ||
    row.budgetCents == null ||
    row.radiusM == null ||
    row.stepFree == null
  ) {
    return null;
  }
  return {
    handle: row.handle,
    interests,
    origin: row.origin,
    minutes: Number(row.minutes),
    budgetCents: Number(row.budgetCents),
    radiusM: Number(row.radiusM),
    stepFree: Boolean(row.stepFree),
  };
}

async function loadUser(sql: SQL, userId: string): Promise<UserRow | null> {
  const rows = await sql.query<UserRow>(
    `SELECT
       id AS id,
       persona AS persona,
       handle AS handle,
       interests AS interests,
       origin AS origin,
       minutes AS minutes,
       budget_cents AS "budgetCents",
       radius_m AS "radiusM",
       step_free AS "stepFree",
       ${ALIEN_COLUMNS}
     FROM users
     WHERE id = $1`,
    [userId],
  );
  return rows[0] ?? null;
}

export async function loadProfile(sql: SQL, userId: string): Promise<Profile | null> {
  const user = await loadUser(sql, userId);
  return user ? profileFromRow(user) : null;
}

function bearerToken(header: string | undefined): string {
  const token = header?.startsWith("Bearer ") ? header.slice("Bearer ".length).trim() : "";
  if (!token) {
    throw new ApiError(401, "unauthorized", "Sign in required");
  }
  return token;
}

export async function resolveBearer(
  db: Database,
  header: string | undefined,
  now: Date,
  auth: SupabaseAuth | null = null,
): Promise<string> {
  const token = bearerToken(header);
  if (auth) {
    const userId = await auth.verify(token, now);
    const users = await db.query(`SELECT id AS id FROM users WHERE id = $1`, [userId]);
    if (!users[0]) {
      throw new ApiError(401, "unauthorized", "Sign in required");
    }
    return userId;
  }
  const rows = await db.query<TokenRow>(
    `SELECT user_id AS "userId", expires_at AS "expiresAt"
     FROM auth_tokens
     WHERE digest = $1`,
    [digestToken(token)],
  );
  const row = rows[0];
  if (!row) {
    throw new ApiError(401, "unauthorized", "Sign in required");
  }
  if (new Date(row.expiresAt).getTime() <= now.getTime()) {
    throw new ApiError(401, "unauthorized", "Session expired");
  }
  return row.userId;
}

export async function loginPersona(
  db: Database,
  persona: Persona,
  adult: boolean,
  now: Date,
): Promise<{ token: string; expiresAt: string; me: Me }> {
  if (!adult) {
    throw new ApiError(403, "age_required", "Detour is for adults 18 and older");
  }

  return db.tx(async (sql) => {
    const existing = await sql.query<{ id: string }>(
      `SELECT id AS id FROM users WHERE persona = $1 FOR UPDATE`,
      [persona],
    );
    let userId = existing[0]?.id;
    if (!userId) {
      userId = randomUUID();
      await sql.query(
        `INSERT INTO users (id, persona, created_at) VALUES ($1, $2, $3)`,
        [userId, persona, now.toISOString()],
      );
    }
    const token = mintToken();
    const expiresAt = new Date(now.getTime() + TOKEN_TTL_MS);
    await sql.query(
      `INSERT INTO auth_tokens (digest, user_id, expires_at, created_at)
       VALUES ($1, $2, $3, $4)`,
      [digestToken(token), userId, expiresAt.toISOString(), now.toISOString()],
    );
    const user = await loadUser(sql, userId);
    if (!user) {
      throw new ApiError(500, "internal", "Account could not be loaded");
    }
    return {
      token,
      expiresAt: expiresAt.toISOString(),
      me: meFromRow(user),
    };
  });
}

export const accountRoutes = new Hono<Env>();

accountRoutes.get("/me", async (c) => {
  const user = await loadUser(c.var.db, c.var.userId);
  if (!user) {
    throw new ApiError(401, "unauthorized", "Sign in required");
  }
  return c.json(meFromRow(user));
});

accountRoutes.put("/me", async (c) => {
  const profile = parseProfile(await body(c, ProfileBody));
  try {
    await c.var.db.query(
      `UPDATE users
       SET handle = $2,
           interests = $3::jsonb,
           origin = $4,
           minutes = $5,
           budget_cents = $6,
           radius_m = $7,
           step_free = $8
       WHERE id = $1`,
      [
        c.var.userId,
        profile.handle,
        JSON.stringify(profile.interests),
        profile.origin,
        profile.minutes,
        profile.budgetCents,
        profile.radiusM,
        profile.stepFree,
      ],
    );
  } catch (error) {
    if (isUniqueViolation(error)) {
      throw new ApiError(409, "handle_taken", "That handle is already taken");
    }
    throw error;
  }
  const user = await loadUser(c.var.db, c.var.userId);
  if (!user) {
    throw new ApiError(401, "unauthorized", "Sign in required");
  }
  return c.json(meFromRow(user));
});

accountRoutes.put("/me/alien", async (c) => {
  const input = await body(c, AlienBody);
  const alien = parseAlien(input);
  const outfit = input.outfit;
  const saved = await c.var.db.tx(async (sql) => {
    const current = await sql.query<{ coat: string | null }>(
      `SELECT alien_coat AS "coat" FROM users WHERE id = $1 FOR UPDATE`,
      [c.var.userId],
    );
    if (!current[0]?.coat) {
      // The coat it landed in is theirs to keep.
      await sql.query(
        `INSERT INTO owned_coats (user_id, coat) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
        [c.var.userId, alien.coat],
      );
    } else if (alien.coat !== "original") {
      const owned = await sql.query(`SELECT 1 AS ok FROM owned_coats WHERE user_id = $1 AND coat = $2`, [
        c.var.userId,
        alien.coat,
      ]);
      if (owned.length === 0) {
        throw new ApiError(403, "not_owned", "Get that outfit in the shop first");
      }
    }
    const worn = [outfit?.hat, outfit?.glasses, outfit?.neck].filter((item) => item != null);
    if (worn.length > 0) {
      const owned = await sql.query(`SELECT 1 AS ok FROM owned_items WHERE user_id = $1 AND item = ANY($2::text[])`, [
        c.var.userId,
        worn,
      ]);
      if (owned.length < worn.length) {
        throw new ApiError(403, "not_owned", "Get that outfit in the shop first");
      }
    }
    await sql.query(
      `UPDATE users SET alien_kind = $2, alien_coat = $3, alien_name = $4 WHERE id = $1`,
      [c.var.userId, alien.alien, alien.coat, alien.name],
    );
    if (outfit) {
      await sql.query(
        `UPDATE users SET outfit_hat = $2, outfit_glasses = $3, outfit_neck = $4 WHERE id = $1`,
        [c.var.userId, outfit.hat ?? null, outfit.glasses ?? null, outfit.neck ?? null],
      );
    }
    const user = await loadUser(sql, c.var.userId);
    return user ? alienFromRow(user) : null;
  });
  return c.json(saved);
});

accountRoutes.post("/logout", async (c) => {
  await body(c, EmptyBody);
  const header = c.req.header("authorization") ?? "";
  const token = header.startsWith("Bearer ") ? header.slice("Bearer ".length).trim() : "";
  if (token) {
    await c.var.db.query(`DELETE FROM auth_tokens WHERE digest = $1`, [digestToken(token)]);
  }
  return c.json({ ok: true });
});

accountRoutes.delete("/account", async (c) => {
  // Sign-in goes first. If the rows then fail, the app's token still works for a retry.
  await c.var.auth?.deleteUser(c.var.userId);
  await c.var.db.tx(async (sql) => {
    await sql.query(`SELECT id AS id FROM users WHERE id = $1 FOR UPDATE`, [c.var.userId]);
    await sql.query(`DELETE FROM users WHERE id = $1`, [c.var.userId]);
  });
  return c.json({ ok: true });
});

/** The app calls this after every Supabase sign-in. The first call creates the Detour account. */
export async function handleSession(c: Context<Env>): Promise<Response> {
  const auth = c.var.auth;
  if (!auth) {
    throw new ApiError(404, "not_found", "Not found");
  }
  const userId = await auth.verify(bearerToken(c.req.header("authorization")), c.var.now);
  const { adult } = await body(c, SessionBody);
  if (!adult) {
    throw new ApiError(403, "age_required", "Detour is for adults 18 and older");
  }
  const now = c.var.now.toISOString();
  await c.var.db.query(
    `INSERT INTO users (id, adult_affirmed_at, created_at) VALUES ($1, $2, $2)
     ON CONFLICT (id) DO NOTHING`,
    [userId, now],
  );
  const user = await loadUser(c.var.db, userId);
  if (!user) {
    throw new ApiError(500, "internal", "Account could not be loaded");
  }
  return c.json(meFromRow(user));
}

export async function handleDevLogin(c: {
  req: { json: () => Promise<unknown>; header: (name: string) => string | undefined };
  var: { db: Database; now: Date };
  json: (body: unknown, status?: number) => Response;
}): Promise<Response> {
  const contentType = c.req.header("content-type") ?? "";
  if (!contentType.toLowerCase().includes("application/json")) {
    throw new ApiError(400, "bad_json", "Request body must be JSON");
  }
  let raw: unknown;
  try {
    raw = await c.req.json();
  } catch {
    throw new ApiError(400, "bad_json", "Request body is not valid JSON");
  }
  const parsed = LoginBody.safeParse(raw);
  if (!parsed.success) {
    const issue = parsed.error.issues[0];
    throw new ApiError(422, "invalid", issue?.message ?? "Invalid login");
  }
  const result = await loginPersona(c.var.db, parsed.data.persona, parsed.data.adult, c.var.now);
  return c.json(result);
}
