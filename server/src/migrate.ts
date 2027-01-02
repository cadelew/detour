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
    await db.execTx(sql, async (tx) => {
      await tx.query(`INSERT INTO schema_migrations (id, applied_at) VALUES ($1, $2)`, [
        file,
        new Date().toISOString(),
      ]);
    });
    ran.push(file);
  }
  await lockTables(db);
  return ran;
}

/**
 * Supabase can serve public tables straight to anyone holding the app's public key. Row security with
 * no policies closes that door. This server owns the tables, so its own queries are unaffected.
 * Runs on every start so a new table can't be forgotten.
 */
async function lockTables(db: OpenedDatabase): Promise<void> {
  await db.exec(`
    DO $$
    DECLARE t record;
    BEGIN
      FOR t IN
        SELECT c.oid::regclass AS name
        FROM pg_class c
        WHERE c.relnamespace = 'public'::regnamespace
          AND c.relkind IN ('r', 'p')
          AND NOT c.relrowsecurity
          AND c.relowner = (SELECT oid FROM pg_roles WHERE rolname = current_user)
      LOOP
        EXECUTE format('ALTER TABLE %s ENABLE ROW LEVEL SECURITY', t.name);
      END LOOP;
    END $$;
  `);
}
