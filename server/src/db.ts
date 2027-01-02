import { mkdir } from "node:fs/promises";
import { PGlite } from "@electric-sql/pglite";
import pg from "pg";

export type SQL = {
  query<T extends object = Record<string, unknown>>(
    text: string,
    params?: unknown[],
  ): Promise<T[]>;
};

export type Database = SQL & {
  tx<T>(fn: (sql: SQL) => Promise<T>): Promise<T>;
  close(): Promise<void>;
};

export type DatabaseKind = "embedded" | "postgres";

export type OpenedDatabase = Database & {
  kind: DatabaseKind;
  exec(sql: string): Promise<void>;
  /** Runs a multi-statement script and `after` in one transaction on one connection. */
  execTx(script: string, after: (sql: SQL) => Promise<void>): Promise<void>;
};

const ISO_TIMESTAMP =
  /^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}(:?\d{2})?)?$/;

export function normalizeValue(value: unknown): unknown {
  if (value instanceof Date) {
    return value.toISOString();
  }
  if (typeof value === "bigint") {
    const asNumber = Number(value);
    return Number.isSafeInteger(asNumber) ? asNumber : value.toString();
  }
  if (typeof value === "string" && ISO_TIMESTAMP.test(value) && value.includes(" ")) {
    const parsed = new Date(value);
    if (!Number.isNaN(parsed.getTime())) {
      return parsed.toISOString();
    }
  }
  if (Array.isArray(value)) {
    return value.map(normalizeValue);
  }
  return value;
}

export function normalizeRow<T extends object>(row: T): T {
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(row)) {
    out[key] = normalizeValue(value);
  }
  return out as T;
}

export function normalizeRows<T extends object>(rows: T[]): T[] {
  return rows.map(normalizeRow);
}

class Mutex {
  private chain: Promise<void> = Promise.resolve();

  run<T>(fn: () => Promise<T>): Promise<T> {
    const run = this.chain.then(fn, fn);
    this.chain = run.then(
      () => undefined,
      () => undefined,
    );
    return run;
  }
}

function sqlFromQuery(
  query: (text: string, params?: unknown[]) => Promise<object[]>,
): SQL {
  return {
    async query<T extends object = Record<string, unknown>>(
      text: string,
      params?: unknown[],
    ): Promise<T[]> {
      const rows = await query(text, params);
      return normalizeRows(rows as T[]);
    },
  };
}

export async function openEmbeddedDatabase(persistDir?: string): Promise<OpenedDatabase> {
  if (persistDir) {
    await mkdir(persistDir, { recursive: true });
  }
  const pglite = persistDir ? await PGlite.create(persistDir) : await PGlite.create();
  const mutex = new Mutex();

  const query = async (text: string, params?: unknown[]) => {
    const result = await pglite.query(text, params);
    return result.rows as object[];
  };

  const db: OpenedDatabase = {
    kind: "embedded",
    query: (text, params) => mutex.run(() => sqlFromQuery(query).query(text, params)),
    async exec(sqlText: string) {
      await mutex.run(async () => {
        await pglite.exec(sqlText);
      });
    },
    async execTx(script, after) {
      await mutex.run(() =>
        pglite.transaction(async (tx) => {
          await tx.exec(script);
          await after(
            sqlFromQuery(async (text, params) => (await tx.query(text, params)).rows as object[]),
          );
        }),
      );
    },
    async tx<T>(fn: (sql: SQL) => Promise<T>): Promise<T> {
      return mutex.run(() =>
        pglite.transaction(async (tx) => {
          const sql = sqlFromQuery(async (text, params) => {
            const result = await tx.query(text, params);
            return result.rows as object[];
          });
          return fn(sql);
        }),
      );
    },
    async close() {
      await mutex.run(async () => {
        await pglite.close();
      });
    },
  };
  return db;
}

/** An sslmode in the URL would override the certificate settings, so the CA wins. */
export function withoutSslMode(databaseUrl: string): string {
  const url = new URL(databaseUrl);
  url.searchParams.delete("sslmode");
  return url.toString();
}

export async function openPostgresDatabase(
  databaseUrl: string,
  ca?: string,
): Promise<OpenedDatabase> {
  const pool = new pg.Pool({
    connectionString: ca ? withoutSslMode(databaseUrl) : databaseUrl,
    max: 10,
    ...(ca ? { ssl: { ca, rejectUnauthorized: true } } : {}),
  });
  // Without a listener, a dropped idle connection would crash the server.
  pool.on("error", (error) => console.error("Idle database connection lost", error.message));
  try {
    const client = await pool.connect();
    try {
      await client.query("SELECT 1");
    } finally {
      client.release();
    }
  } catch (error) {
    await pool.end();
    throw error;
  }

  const db: OpenedDatabase = {
    kind: "postgres",
    async query<T extends object = Record<string, unknown>>(
      text: string,
      params?: unknown[],
    ): Promise<T[]> {
      const result = await pool.query(text, params);
      return normalizeRows(result.rows as T[]);
    },
    async exec(sqlText: string) {
      const client = await pool.connect();
      try {
        await client.query(sqlText);
      } finally {
        client.release();
      }
    },
    async execTx(script, after) {
      const client = await pool.connect();
      try {
        await client.query("BEGIN");
        await client.query(script);
        await after(sqlFromQuery(async (text, params) => (await client.query(text, params)).rows));
        await client.query("COMMIT");
      } catch (error) {
        await client.query("ROLLBACK").catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
    },
    async tx<T>(fn: (sql: SQL) => Promise<T>): Promise<T> {
      const client = await pool.connect();
      try {
        await client.query("BEGIN");
        const sql = sqlFromQuery(async (text, params) => {
          const result = await client.query(text, params);
          return result.rows as object[];
        });
        try {
          const value = await fn(sql);
          await client.query("COMMIT");
          return value;
        } catch (error) {
          try {
            await client.query("ROLLBACK");
          } catch {
            // Connection may already be aborted; still surface the original error.
          }
          throw error;
        }
      } finally {
        client.release();
      }
    },
    async close() {
      await pool.end();
    },
  };
  return db;
}

export async function openDatabase(options: {
  databaseUrl?: string;
  databaseCa?: string;
  persistDir?: string;
}): Promise<OpenedDatabase> {
  if (options.databaseUrl) {
    return openPostgresDatabase(options.databaseUrl, options.databaseCa);
  }
  return openEmbeddedDatabase(options.persistDir);
}

export function databaseKind(db: Database): DatabaseKind {
  return "kind" in db && (db as OpenedDatabase).kind === "postgres" ? "postgres" : "embedded";
}

export function isUniqueViolation(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    (error as { code: unknown }).code === "23505"
  );
}
