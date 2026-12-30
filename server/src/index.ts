import { serve } from "@hono/node-server";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createApp } from "./app.js";
import { openDatabase } from "./db.js";
import { migrate } from "./migrate.js";
import { assertLocalOrTest, readMode } from "./mode.js";

const HOST = "127.0.0.1";
const PORT = 8787;
const LOCAL_DIR = join(dirname(fileURLToPath(import.meta.url)), "..", ".local", "pglite");

export async function startServer(): Promise<void> {
  assertLocalOrTest(readMode());
  const databaseUrl = process.env.DATABASE_URL?.trim();
  const db = await openDatabase(
    databaseUrl ? { databaseUrl } : { persistDir: LOCAL_DIR },
  );
  await migrate(db);
  const app = createApp(db);

  serve({ fetch: app.fetch, hostname: HOST, port: PORT }, (info) => {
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
