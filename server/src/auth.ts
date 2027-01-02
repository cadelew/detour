import { createRemoteJWKSet, jwtVerify, type JWTVerifyGetKey } from "jose";
import { ApiError } from "./core.js";

/** Production identity. Tokens are checked here; Supabase owns sign-in, refresh and sign-out. */
export type SupabaseAuth = {
  /** Returns the Supabase user id, or throws 401 for a bad token and 503 if keys can't be loaded. */
  verify(token: string, now: Date): Promise<string>;
  /** Succeeds if the user is already gone, so a retried account deletion can finish. */
  deleteUser(userId: string): Promise<void>;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const BAD_TOKEN_CODES = new Set([
  "ERR_JWT_EXPIRED",
  "ERR_JWT_CLAIM_VALIDATION_FAILED",
  "ERR_JWT_INVALID",
  "ERR_JWS_INVALID",
  "ERR_JWS_SIGNATURE_VERIFICATION_FAILED",
  "ERR_JWKS_NO_MATCHING_KEY",
  "ERR_JOSE_ALG_NOT_ALLOWED",
  "ERR_JOSE_NOT_SUPPORTED",
]);

export function createSupabaseAuth(options: {
  url: string;
  secretKey: string;
  keys?: JWTVerifyGetKey;
  fetch?: typeof fetch;
}): SupabaseAuth {
  const base = `${options.url.replace(/\/+$/, "")}/auth/v1`;
  const keys = options.keys ?? createRemoteJWKSet(new URL(`${base}/.well-known/jwks.json`));
  const request = options.fetch ?? fetch;

  return {
    async verify(token, now) {
      try {
        const { payload } = await jwtVerify(token, keys, {
          issuer: base,
          audience: "authenticated",
          algorithms: ["ES256", "RS256"],
          requiredClaims: ["sub", "exp"],
          currentDate: now,
        });
        if (!payload.sub || !UUID.test(payload.sub) || payload.is_anonymous === true) {
          throw new ApiError(401, "unauthorized", "Sign in required");
        }
        return payload.sub;
      } catch (error) {
        if (error instanceof ApiError) throw error;
        const code = (error as { code?: unknown } | null)?.code;
        if (typeof code === "string" && BAD_TOKEN_CODES.has(code)) {
          throw new ApiError(401, "unauthorized", "Sign in required");
        }
        // An outage must not look like a bad session, or the app would sign people out.
        throw new ApiError(503, "unconfigured", "Sign-in is temporarily unavailable");
      }
    },

    async deleteUser(userId) {
      let status = 0;
      try {
        const response = await request(`${base}/admin/users/${encodeURIComponent(userId)}`, {
          method: "DELETE",
          headers: { apikey: options.secretKey, Authorization: `Bearer ${options.secretKey}` },
          signal: AbortSignal.timeout(10_000),
        });
        status = response.status;
      } catch {
        // Reported below without the underlying error, which could include request details.
      }
      if ((status < 200 || status > 299) && status !== 404) {
        throw new ApiError(503, "unconfigured", "Your account could not be deleted. Try again.");
      }
    },
  };
}
