import type { Context } from "hono";
import type { ZodType } from "zod";
import type { SupabaseAuth } from "./auth.js";
import type { Database } from "./db.js";

export type CatalogMode = "portable" | "legacy";

/** The alien someone shows around Earth, as their crew sees it. */
export type Outfit = { hat: string | null; glasses: string | null; neck: string | null };
export type Alien = { alien: string; coat: string; name: string; outfit: Outfit };

export type Profile = {
  handle: string;
  interests: string[];
  origin: string;
  minutes: number;
  budgetCents: number;
  radiusM: number;
  stepFree: boolean;
};

export type Env = {
  Variables: {
    userId: string;
    profile: Profile;
    db: Database;
    /** Null in local and test modes, which use personas. */
    auth: SupabaseAuth | null;
    now: Date;
    catalogHeader: string | null;
    catalogMode: CatalogMode;
  };
};

/** Portable mode if the catalog header is `anywhere` or the saved origin is `anywhere`. */
export function resolveCatalogMode(
  header: string | undefined | null,
  origin: string,
): CatalogMode {
  if (header === "anywhere" || origin === "anywhere") {
    return "portable";
  }
  return "legacy";
}

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
  }
}

export async function body<T>(c: Context<Env>, schema: ZodType<T>): Promise<T> {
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

  const parsed = schema.safeParse(raw);
  if (!parsed.success) {
    const issue = parsed.error.issues[0];
    const path = issue?.path.length ? `${issue.path.join(".")}: ` : "";
    throw new ApiError(422, "invalid", `${path}${issue?.message ?? "Invalid request"}`);
  }
  return parsed.data;
}
