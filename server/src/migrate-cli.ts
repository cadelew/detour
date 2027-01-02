import { openDatabase } from "./db.js";
import { migrate } from "./migrate.js";
import { assertMode, readMode } from "./mode.js";

async function main(): Promise<void> {
  const mode = assertMode(readMode());
  const databaseUrl = process.env.DATABASE_URL?.trim();
  if (!databaseUrl) {
    throw new Error("npm run migrate requires DATABASE_URL for an explicit Postgres database");
  }
  const databaseCa = process.env.DATABASE_CA_CERT?.trim().replace(/\\n/g, "\n") || undefined;
  if (mode === "production" && !databaseCa) {
    throw new Error("Production needs DATABASE_CA_CERT");
  }
  const db = await openDatabase({ databaseUrl, databaseCa });
  try {
    const ran = await migrate(db);
    console.log(ran.length ? `Applied: ${ran.join(", ")}` : "No pending migrations");
  } finally {
    await db.close();
  }
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : "Migration failed");
  process.exit(1);
});
