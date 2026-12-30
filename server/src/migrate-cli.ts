import { openDatabase } from "./db.js";
import { migrate } from "./migrate.js";
import { assertLocalOrTest, readMode } from "./mode.js";

async function main(): Promise<void> {
  assertLocalOrTest(readMode());
  const databaseUrl = process.env.DATABASE_URL?.trim();
  if (!databaseUrl) {
    throw new Error("npm run migrate requires DATABASE_URL for an explicit disposable Postgres database");
  }
  const db = await openDatabase({ databaseUrl });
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
