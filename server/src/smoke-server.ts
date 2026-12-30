import { serve } from "@hono/node-server";
import { Hono } from "hono";
import { createApp } from "./app.js";
import { openEmbeddedDatabase } from "./db.js";
import { migrate } from "./migrate.js";

export const ISOLATED_SMOKE_HOST = "127.0.0.1";
export const ISOLATED_SMOKE_PORT = 18787;
export const ISOLATED_SMOKE_MARKER = "isolated-pglite";
export const ISOLATED_SMOKE_HEADER = "X-Detour-Smoke";

function refuseUnsafeSmokeEnv(): void {
  if (process.env.DATABASE_URL?.trim()) {
    throw new Error("Isolated smoke refuses DATABASE_URL. It uses in-memory PGlite only.");
  }
}

export async function startIsolatedSmokeServer(): Promise<void> {
  refuseUnsafeSmokeEnv();
  process.env.DETOUR_MODE = "test";

  const db = await openEmbeddedDatabase();
  await migrate(db);

  const inner = createApp(db);
  const app = new Hono();
  app.use("*", async (c, next) => {
    await next();
    c.header(ISOLATED_SMOKE_HEADER, ISOLATED_SMOKE_MARKER);
  });
  app.route("/", inner);

  const server = serve(
    { fetch: app.fetch, hostname: ISOLATED_SMOKE_HOST, port: ISOLATED_SMOKE_PORT },
    (info) => {
      console.log(
        `DETOUR_ISOLATED_SMOKE_READY http://${info.address}:${info.port}/v1 marker=${ISOLATED_SMOKE_MARKER}`,
      );
    },
  );

  const shutdown = async () => {
    server.close();
    await db.close();
    process.exit(0);
  };
  process.on("SIGINT", () => {
    void shutdown();
  });
  process.on("SIGTERM", () => {
    void shutdown();
  });
}

const entry = process.argv[1] ?? "";
if (entry.endsWith("smoke-server.ts") || entry.endsWith("smoke-server.js")) {
  startIsolatedSmokeServer().catch((error) => {
    console.error(error instanceof Error ? error.message : "Failed to start isolated smoke server");
    process.exit(1);
  });
}
