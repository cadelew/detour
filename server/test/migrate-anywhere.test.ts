import { readdir, readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it } from "vitest";
import { openEmbeddedDatabase, type OpenedDatabase } from "../src/db.js";
import { migrate } from "../src/migrate.js";

const MIGRATIONS_DIR = join(dirname(fileURLToPath(import.meta.url)), "..", "migrations");
const CAMPUS_QUEST = "10000000-0000-4000-8000-000000000001";
const SHAPES_QUEST = "11000000-0000-4000-8000-000000000001";

async function applyLegacyMigrations(db: OpenedDatabase): Promise<void> {
  await db.exec(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      id text PRIMARY KEY,
      applied_at timestamptz NOT NULL
    )
  `);
  const files = (await readdir(MIGRATIONS_DIR))
    .filter((name) => name.endsWith(".sql") && !name.endsWith(".pg.sql") && name < "030")
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  for (const file of files) {
    const sql = await readFile(join(MIGRATIONS_DIR, file), "utf8");
    await db.exec(sql);
    await db.query(`INSERT INTO schema_migrations (id, applied_at) VALUES ($1, $2)`, [
      file,
      "2027-01-15T18:00:00.000Z",
    ]);
  }
}

describe("anywhere migrations", () => {
  let close: (() => Promise<void>) | undefined;

  afterEach(async () => {
    if (close) await close();
    close = undefined;
  });

  it("migrates a fresh embedded database and can rerun", async () => {
    const db = await openEmbeddedDatabase();
    close = () => db.close();
    const first = await migrate(db);
    expect(first).toContain("031_anywhere.sql");
    expect(first).toContain("032_portable_outings.sql");
    expect(first).not.toContain("030_optional_geom.pg.sql");

    const portable = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM quest_instances
       WHERE lat IS NULL AND lng IS NULL AND den_room IS NULL`,
    );
    expect(portable[0]?.count).toBe(28);
    const kitchen = await db.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM quest_instances WHERE den_room = 'kitchen'`,
    );
    expect(kitchen[0]?.count).toBe(3);

    const shapes = await db.query<{ title: string; lat: number | null; place: string }>(
      `SELECT t.title AS title, i.lat AS lat, i.place AS place
       FROM quest_instances i
       JOIN quest_templates t ON t.id = i.template_id
       WHERE i.id = $1`,
      [SHAPES_QUEST],
    );
    expect(shapes[0]).toMatchObject({ title: "Find three shapes", lat: null, place: "Anywhere" });

    const campus = await db.query<{ lat: number | null }>(
      `SELECT lat AS lat FROM quest_instances WHERE id = $1`,
      [CAMPUS_QUEST],
    );
    expect(campus[0]?.lat).toBeTypeOf("number");

    const second = await migrate(db);
    expect(second).toEqual([]);
  });

  it("upgrades a populated legacy database without losing sessions or XP", async () => {
    const db = await openEmbeddedDatabase();
    close = () => db.close();
    await applyLegacyMigrations(db);

    const userId = "30000000-0000-4000-8000-000000000001";
    const sessionId = "30000000-0000-4000-8000-000000000002";
    const completionId = "30000000-0000-4000-8000-000000000003";
    const ledgerId = "30000000-0000-4000-8000-000000000004";

    await db.query(
      `INSERT INTO users (id, persona, handle, interests, origin, minutes, budget_cents, radius_m, step_free, created_at)
       VALUES ($1, 'alex', 'alex', $2::jsonb, 'campus', 60, 1500, 2000, false, $3)`,
      [userId, JSON.stringify(["outdoors", "culture", "creative"]), "2027-01-15T18:00:00.000Z"],
    );
    await db.query(
      `INSERT INTO quest_sessions (
         id, user_id, instance_id, snapshot, accepted_at, expires_at, status, idempotency_key
       ) VALUES ($1, $2, $3, $4::jsonb, $5, $6, 'completed', $7)`,
      [
        sessionId,
        userId,
        CAMPUS_QUEST,
        JSON.stringify({
          id: CAMPUS_QUEST,
          title: "Notice Sather Gate",
          lat: 37.8719,
          lng: -122.2585,
          distanceM: 0,
        }),
        "2027-01-15T18:00:00.000Z",
        "2027-01-15T20:00:00.000Z",
        "30000000-0000-4000-8000-000000000005",
      ],
    );
    await db.query(
      `INSERT INTO quest_completions (
         id, user_id, session_id, instance_id, template_id, title, category, place,
         completed_at, xp_awarded, method
       ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, 50, 'self')`,
      [
        completionId,
        userId,
        sessionId,
        CAMPUS_QUEST,
        "20000000-0000-4000-8000-000000000001",
        "Notice Sather Gate",
        "outdoors",
        "Sather Gate",
        "2027-01-15T18:10:00.000Z",
      ],
    );
    await db.query(
      `INSERT INTO xp_ledger (
         id, user_id, completion_id, instance_id, berkeley_day, points, rule_version, created_at
       ) VALUES ($1, $2, $3, $4, $5, 50, 'v1', $6)`,
      [ledgerId, userId, completionId, CAMPUS_QUEST, "2027-01-15", "2027-01-15T18:10:00.000Z"],
    );

    const ran = await migrate(db);
    expect(ran).toEqual(["031_anywhere.sql", "032_portable_outings.sql", "040_dens.sql", "050_aliens.sql", "060_coins.sql", "070_supabase_users.sql", "080_friends_pro.sql", "090_streaks.sql", "100_friend_streaks.sql", "110_outfits.sql"]);

    const users = await db.query<{ origin: string; handle: string }>(
      `SELECT origin AS origin, handle AS handle FROM users WHERE id = $1`,
      [userId],
    );
    expect(users[0]).toEqual({ origin: "campus", handle: "alex" });

    // Old completions count toward the streak.
    const streak = await db.query<{ day: string; kind: string }>(
      `SELECT to_char(day, 'YYYY-MM-DD') AS day, kind AS kind FROM streak_days WHERE user_id = $1`,
      [userId],
    );
    expect(streak).toEqual([{ day: "2027-01-15", kind: "quest" }]);

    const sessions = await db.query<{ status: string }>(
      `SELECT status AS status FROM quest_sessions WHERE id = $1`,
      [sessionId],
    );
    expect(sessions[0]?.status).toBe("completed");

    const xp = await db.query<{ day: string; points: number }>(
      `SELECT berkeley_day::text AS day, points AS points FROM xp_ledger WHERE id = $1`,
      [ledgerId],
    );
    expect(xp[0]?.points).toBe(50);
    expect(xp[0]?.day.slice(0, 10)).toBe("2027-01-15");

    const campus = await db.query<{ lat: number | null; lng: number | null }>(
      `SELECT lat AS lat, lng AS lng FROM quest_instances WHERE id = $1`,
      [CAMPUS_QUEST],
    );
    expect(campus[0]?.lat).toBe(37.8719);
    expect(campus[0]?.lng).toBe(-122.2585);

    const shapes = await db.query<{ lat: number | null; lng: number | null }>(
      `SELECT lat AS lat, lng AS lng FROM quest_instances WHERE id = $1`,
      [SHAPES_QUEST],
    );
    expect(shapes[0]).toEqual({ lat: null, lng: null });

    const outing = await db.query<{ title: string }>(
      `SELECT t.title AS title
       FROM quest_instances i
       JOIN quest_templates t ON t.id = i.template_id
       WHERE i.id = $1`,
      ["11000000-0000-4000-8000-000000000022"],
    );
    expect(outing[0]?.title).toBe("Album-cover photo walk");

    await expect(
      db.query(
        `INSERT INTO quest_instances (
           id, template_id, place, lat, lng, safe, visible, valid_from, valid_to
         ) VALUES ($1, $2, 'Broken', 1, NULL, true, true, $3, NULL)`,
        [
          "11000000-0000-4000-8000-000000000099",
          "21000000-0000-4000-8000-000000000001",
          "2026-01-01T00:00:00.000Z",
        ],
      ),
    ).rejects.toThrow();

    expect(await migrate(db)).toEqual([]);
  });
});
