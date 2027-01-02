export type DetourMode = "local" | "test" | "production";

export type ProductionConfig = {
  databaseUrl: string;
  databaseCa: string;
  supabaseUrl: string;
  supabaseSecretKey: string;
  port: number;
};

export function readMode(env: NodeJS.ProcessEnv = process.env): string | undefined {
  const mode = env.DETOUR_MODE?.trim();
  return mode ? mode : undefined;
}

export function isLocalOrTest(mode: string | undefined): boolean {
  return mode === "local" || mode === "test";
}

export function assertMode(mode: string | undefined): DetourMode {
  if (mode === "local" || mode === "test" || mode === "production") {
    return mode;
  }
  throw new Error("Set DETOUR_MODE to local, test or production.");
}

export function allowDevLogin(mode: string | undefined = readMode()): boolean {
  return isLocalOrTest(mode);
}

/** Fails at startup, naming every missing setting and never printing a value. */
export function readProductionConfig(env: NodeJS.ProcessEnv = process.env): ProductionConfig {
  const names = ["DATABASE_URL", "DATABASE_CA_CERT", "SUPABASE_URL", "SUPABASE_SECRET_KEY"] as const;
  const missing = names.filter((name) => !env[name]?.trim());
  if (missing.length) {
    throw new Error(`Production needs ${missing.join(", ")}`);
  }
  const supabaseUrl = env.SUPABASE_URL!.trim();
  if (!supabaseUrl.startsWith("https://")) {
    throw new Error("SUPABASE_URL must start with https://");
  }
  const port = Number(env.PORT ?? 8787);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error("PORT must be a port number");
  }
  return {
    databaseUrl: env.DATABASE_URL!.trim(),
    // Some hosts store multi-line values with literal \n.
    databaseCa: env.DATABASE_CA_CERT!.trim().replace(/\\n/g, "\n"),
    supabaseUrl,
    supabaseSecretKey: env.SUPABASE_SECRET_KEY!.trim(),
    port,
  };
}
