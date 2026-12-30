import { readdir, readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { OpenedDatabase } from "./db.js";

const MIGRATIONS_DIR = join(dirname(fileURLToPath(import.meta.url)), "..", "migrations");

export async function migrate(db: OpenedDatabase, migrationsDir = MIGRATIONS_DIR): Promise<string[]> {
  await db.exec(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      id text PRIMARY KEY,
      applied_at timestamptz NOT NULL
    )
  `);

  const appliedRows = await db.query<{ id: string }>(
    `SELECT id AS id FROM schema_migrations ORDER BY id ASC`,
  );
  const applied = new Set(appliedRows.map((row) => row.id));
  const files = (await readdir(migrationsDir))
    .filter((name) => name.endsWith(".sql"))
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));

  const ran: string[] = [];
  for (const file of files) {
    if (file.endsWith(".pg.sql") && db.kind !== "postgres") {
      continue;
    }
    if (applied.has(file)) {
      continue;
    }
    const sql = await readFile(join(migrationsDir, file), "utf8");
    await db.exec("BEGIN");
    try {
      await db.exec(sql);
      await db.query(`INSERT INTO schema_migrations (id, applied_at) VALUES ($1, $2)`, [
        file,
        new Date().toISOString(),
      ]);
      await db.exec("COMMIT");
      ran.push(file);
    } catch (error) {
      try {
        await db.exec("ROLLBACK");
      } catch {
        // Surface the original migration failure.
      }
      throw error;
    }
  }
  return ran;
}
