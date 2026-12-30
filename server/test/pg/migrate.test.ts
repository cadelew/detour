import { describe, expect, it } from "vitest";
import { openPostgresDatabase } from "../../src/db.js";
import { migrate } from "../../src/migrate.js";

const databaseUrl = process.env.DATABASE_URL?.trim();

describe.skipIf(!databaseUrl)("postgres migrations", () => {
  it("migrates an explicitly supplied disposable database", async () => {
    if (!databaseUrl) return;
    const db = await openPostgresDatabase(databaseUrl);
    try {
      await migrate(db);
      const health = await db.query<{ ok: number }>(`SELECT 1::int AS ok`);
      expect(health[0]?.ok).toBe(1);
      const users = await db.query<{ name: string }>(
        `SELECT tablename AS name FROM pg_tables WHERE tablename = 'users'`,
      );
      expect(users[0]?.name).toBe("users");
    } finally {
      await db.close();
    }
  });
});
