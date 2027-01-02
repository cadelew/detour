import { serve } from "@hono/node-server";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createApp } from "./app.js";
import { createSupabaseAuth } from "./auth.js";
import { openDatabase } from "./db.js";
import { migrate } from "./migrate.js";
import { assertMode, readMode, readProductionConfig } from "./mode.js";

const LOCAL_HOST = "127.0.0.1";
const LOCAL_PORT = 8787;
const LOCAL_DIR = join(dirname(fileURLToPath(import.meta.url)), "..", ".local", "pglite");

export async function startServer(): Promise<void> {
  const production = assertMode(readMode()) === "production" ? readProductionConfig() : null;
  const databaseUrl = process.env.DATABASE_URL?.trim();
  const db = await openDatabase(
    production ?? (databaseUrl ? { databaseUrl } : { persistDir: LOCAL_DIR }),
  );
  await migrate(db);
  const auth = production
    ? createSupabaseAuth({ url: production.supabaseUrl, secretKey: production.supabaseSecretKey })
    : null;
  const app = createApp(db, undefined, auth);
  const hostname = production ? "0.0.0.0" : LOCAL_HOST;
  const port = production?.port ?? LOCAL_PORT;

  serve({ fetch: app.fetch, hostname, port }, (info) => {
    console.log(`Detour API listening on http://${info.address}:${info.port}/v1 (${db.kind})`);
  });

  const shutdown = async () => {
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
if (entry.endsWith("index.ts") || entry.endsWith("index.js")) {
  startServer().catch((error) => {
    console.error(error instanceof Error ? error.message : "Failed to start");
    process.exit(1);
  });
}
