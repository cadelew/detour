export type DetourMode = "local" | "test";

export function readMode(env: NodeJS.ProcessEnv = process.env): string | undefined {
  const mode = env.DETOUR_MODE?.trim();
  return mode ? mode : undefined;
}

export function isLocalOrTest(mode: string | undefined): boolean {
  return mode === "local" || mode === "test";
}

export function assertLocalOrTest(mode: string | undefined): DetourMode {
  if (mode === "local" || mode === "test") {
    return mode;
  }
  throw new Error(
    "Detour refuses to start outside DETOUR_MODE=local or DETOUR_MODE=test. Production auth is not wired.",
  );
}

export function allowDevLogin(mode: string | undefined = readMode()): boolean {
  return isLocalOrTest(mode);
}
