const BERKELEY_TZ = "America/Los_Angeles";

type ZoneParts = {
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  second: number;
};

function pad(value: number): string {
  return String(value).padStart(2, "0");
}

export function berkeleyParts(date: Date): ZoneParts {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: BERKELEY_TZ,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  }).formatToParts(date);
  const read = (type: Intl.DateTimeFormatPartTypes): number => {
    const part = parts.find((item) => item.type === type);
    return Number(part?.value ?? "0");
  };
  return {
    year: read("year"),
    month: read("month"),
    day: read("day"),
    hour: read("hour"),
    minute: read("minute"),
    second: read("second"),
  };
}

export function berkeleyDay(date: Date): string {
  const parts = berkeleyParts(date);
  return `${parts.year}-${pad(parts.month)}-${pad(parts.day)}`;
}

export function berkeleyMonth(date: Date): string {
  return berkeleyDay(date).slice(0, 7);
}

/** Convert a Berkeley local civil time to the matching UTC instant. */
export function berkeleyLocalToUtc(
  year: number,
  month: number,
  day: number,
  hour = 0,
  minute = 0,
  second = 0,
): Date {
  let utc = Date.UTC(year, month - 1, day, hour, minute, second);
  for (let i = 0; i < 4; i += 1) {
    const parts = berkeleyParts(new Date(utc));
    const asUtc = Date.UTC(
      parts.year,
      parts.month - 1,
      parts.day,
      parts.hour,
      parts.minute,
      parts.second,
    );
    const wanted = Date.UTC(year, month - 1, day, hour, minute, second);
    utc += wanted - asUtc;
  }
  return new Date(utc);
}

export function berkeleyMonthRange(now: Date): { month: string; start: Date; end: Date } {
  const parts = berkeleyParts(now);
  const start = berkeleyLocalToUtc(parts.year, parts.month, 1);
  const nextMonth = parts.month === 12 ? 1 : parts.month + 1;
  const nextYear = parts.month === 12 ? parts.year + 1 : parts.year;
  const end = berkeleyLocalToUtc(nextYear, nextMonth, 1);
  return { month: `${parts.year}-${pad(parts.month)}`, start, end };
}

export function utcDay(date: Date): string {
  return date.toISOString().slice(0, 10);
}

export function utcMonth(date: Date): string {
  return date.toISOString().slice(0, 7);
}

export function utcMonthRange(now: Date): { month: string; start: Date; end: Date } {
  const month = utcMonth(now);
  const year = Number(month.slice(0, 4));
  const monthNumber = Number(month.slice(5, 7));
  const start = new Date(Date.UTC(year, monthNumber - 1, 1));
  const end = new Date(Date.UTC(monthNumber === 12 ? year + 1 : year, monthNumber === 12 ? 0 : monthNumber, 1));
  return { month, start, end };
}

export function toIso(value: unknown): string {
  if (value instanceof Date) {
    return value.toISOString();
  }
  const parsed = new Date(String(value));
  if (Number.isNaN(parsed.getTime())) {
    throw new Error(`Invalid timestamp: ${String(value)}`);
  }
  return parsed.toISOString();
}

export function toIsoOrNull(value: unknown): string | null {
  if (value == null) {
    return null;
  }
  return toIso(value);
}
