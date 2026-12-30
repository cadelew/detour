export const QUARTER_MS = 15 * 60 * 1000;
export const HORIZON_MS = 168 * 60 * 60 * 1000;
export const INVITE_TTL_MS = 24 * 60 * 60 * 1000;
export const RATE_WINDOW_MS = 60 * 1000;
export const RATE_LIMIT = 10;

export const TIME_RE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;
export const ID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export type Interval = { start: string; end: string };

export function toIso(value: unknown): string {
  if (value instanceof Date) return value.toISOString();
  if (typeof value === "string") {
    const parsed = new Date(value);
    if (!Number.isNaN(parsed.getTime())) return parsed.toISOString();
  }
  throw new Error("invalid timestamp");
}

export function parseTime(value: string): Date | null {
  if (!TIME_RE.test(value)) return null;
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime()) || parsed.toISOString() !== value) return null;
  return parsed;
}

export function isQuarterHour(date: Date): boolean {
  return (
    date.getUTCSeconds() === 0 &&
    date.getUTCMilliseconds() === 0 &&
    date.getUTCMinutes() % 15 === 0
  );
}

export function nextQuarter(now: Date): Date {
  const t = now.getTime();
  if (t % QUARTER_MS === 0) return new Date(t);
  return new Date(Math.ceil(t / QUARTER_MS) * QUARTER_MS);
}

export function horizonEnd(now: Date): Date {
  return new Date(now.getTime() + HORIZON_MS);
}

export function berkeleyDate(iso: string): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Los_Angeles",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date(iso));
}

export function mergeIntervals(intervals: Interval[]): Interval[] {
  const sorted = [...intervals].sort(
    (a, b) => a.start.localeCompare(b.start) || a.end.localeCompare(b.end),
  );
  const merged: Interval[] = [];
  for (const current of sorted) {
    const last = merged[merged.length - 1];
    if (last && current.start <= last.end) {
      if (current.end > last.end) last.end = current.end;
    } else {
      merged.push({ start: current.start, end: current.end });
    }
  }
  return merged;
}

export function expireIntervals(intervals: Interval[], now: Date): Interval[] {
  const floor = nextQuarter(now).toISOString();
  const kept: Interval[] = [];
  for (const interval of mergeIntervals(intervals)) {
    const start = interval.start < floor ? floor : interval.start;
    if (interval.end > start) kept.push({ start, end: interval.end });
  }
  return mergeIntervals(kept);
}

export function covers(intervals: Interval[], start: string, end: string): boolean {
  return intervals.some((interval) => interval.start <= start && interval.end >= end);
}

export function overlaps(a: Interval, b: Interval): boolean {
  return a.start < b.end && b.start < a.end;
}

export function asInt(value: unknown): number {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "bigint") return Number(value);
  if (typeof value === "string" && value !== "") return Number(value);
  return 0;
}
