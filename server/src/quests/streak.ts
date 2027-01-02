import { randomUUID } from "node:crypto";
import type { SQL } from "../db.js";
import { asInt } from "./rows.js";

export const MAX_FREEZES = 2;
export const FREEZE_PRICE = 50;
const FREEZE_EVERY_DAYS = 7;
const HISTORY_DAYS = 120;
const MILESTONES = [
  { days: 3, coins: 20 },
  { days: 7, coins: 50 },
  { days: 14, coins: 80 },
  { days: 30, coins: 150 },
  { days: 50, coins: 200 },
  { days: 100, coins: 400 },
  { days: 200, coins: 500 },
  { days: 365, coins: 1000 },
];

export type StreakDay = { day: string; kind: "quest" | "freeze" };

export type StreakResult = {
  current: number;
  extended: boolean;
  milestoneCoins: number;
  freezeEarned: boolean;
};

/** The calendar day on the phone, as YYYY-MM-DD. A missing or unknown zone means UTC. */
export function localDay(now: Date, zone?: string | null): string {
  let format: Intl.DateTimeFormat;
  const options = { year: "numeric", month: "2-digit", day: "2-digit" } as const;
  try {
    const timeZone = zone && zone.length <= 64 ? zone : "UTC";
    format = new Intl.DateTimeFormat("en-US", { ...options, timeZone });
  } catch {
    format = new Intl.DateTimeFormat("en-US", { ...options, timeZone: "UTC" });
  }
  const parts = format.formatToParts(now);
  const read = (type: Intl.DateTimeFormatPartTypes) => parts.find((part) => part.type === type)?.value;
  return `${read("year")}-${read("month")}-${read("day")}`;
}

function isZone(zone: string): boolean {
  if (zone.length > 64) return false;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: zone });
    return true;
  } catch {
    return false;
  }
}

/** The phone's calendar month around `now`, as the instants it starts and ends. */
export function localMonthRange(now: Date, zone: string): { month: string; start: Date; end: Date } {
  const month = localDay(now, zone).slice(0, 7);
  const [year, number] = month.split("-").map(Number) as [number, number];
  // Every zone is within a day of UTC, so its midnight is somewhere in this two-day window.
  const startOf = (utcMidnight: number): Date => {
    const first = new Date(utcMidnight).toISOString().slice(0, 10);
    let before = utcMidnight - 86_400_000;
    let after = utcMidnight + 86_400_000;
    while (after - before > 1) {
      const middle = Math.floor((before + after) / 2);
      if (localDay(new Date(middle), zone) >= first) after = middle;
      else before = middle;
    }
    return new Date(after);
  };
  return { month, start: startOf(Date.UTC(year, number - 1, 1)), end: startOf(Date.UTC(year, number, 1)) };
}

// Days are plain calendar dates, so UTC arithmetic never meets a clock change.
export function addDays(day: string, count: number): string {
  return new Date(Date.parse(`${day}T00:00:00Z`) + count * 86_400_000).toISOString().slice(0, 10);
}

function daysBetween(from: string, to: string): number {
  return (Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000;
}

/** Someone who travelled west may already have a day later than their clock. That day is today. */
export function effectiveToday(days: StreakDay[], computed: string): string {
  const newest = days.at(-1)?.day;
  return newest && newest > computed ? newest : computed;
}

/** The missed days to freeze: all of them, or none if the freezes can't cover the gap. */
export function daysToFreeze(days: StreakDay[], freezes: number, today: string): string[] {
  const last = days.at(-1)?.day;
  if (!last) return [];
  const missed = daysBetween(last, today) - 1;
  if (missed <= 0 || missed > freezes) return [];
  return Array.from({ length: missed }, (_, index) => addDays(last, index + 1));
}

/** `days` must be oldest first. Frozen days join a run but don't count toward it. */
export function summarize(days: StreakDay[], today: string) {
  let run = 0;
  let longest = 0;
  let previous: string | null = null;
  for (const { day, kind } of days) {
    if (previous && daysBetween(previous, day) > 1) run = 0;
    if (kind === "quest") run += 1;
    longest = Math.max(longest, run);
    previous = day;
  }
  const last = days.at(-1);
  return {
    current: previous && daysBetween(previous, today) <= 1 ? run : 0,
    longest,
    doneToday: last?.day === today && last.kind === "quest",
  };
}

/** What `settleStreak` would leave, without spending the freezes. */
function settled(days: StreakDay[], freezes: number, now: Date, zone: string | null) {
  const today = effectiveToday(days, localDay(now, zone));
  const missed = daysToFreeze(days, freezes, today).map((day): StreakDay => ({ day, kind: "freeze" }));
  return { days: [...days, ...missed], today };
}

export type FriendStreak = {
  current: number;
  longest: number;
  youDone: boolean;
  theyDone: boolean;
  today: string;
  days: StreakDay[];
};

type Settled = { days: StreakDay[]; today: string };

/**
 * Days both people kept, since they became friends. It counts up when both did a detour, and a
 * freeze on either side holds it. It lasts until the day is over for both of them.
 */
export function friendStreak(you: Settled, them: Settled, friendsSince: Date): FriendStreak {
  // Half a day early, so the evening you become friends counts in every zone.
  const first = new Date(friendsSince.getTime() - 43_200_000).toISOString().slice(0, 10);
  const theirs = new Map(them.days.map((entry) => [entry.day, entry.kind]));
  const both = you.days.flatMap(({ day, kind }): StreakDay[] => {
    const other = theirs.get(day);
    if (!other || day < first) return [];
    return [{ day, kind: kind === "quest" && other === "quest" ? "quest" : "freeze" }];
  });
  const earlier = you.today < them.today ? you.today : them.today;
  const today = effectiveToday(both, earlier);
  const { current, longest } = summarize(both, today);
  const oldest = addDays(today, -6);
  return {
    current,
    longest,
    youDone: summarize(you.days, you.today).doneToday,
    theyDone: summarize(them.days, them.today).doneToday,
    today,
    days: both.filter((entry) => entry.day >= oldest),
  };
}

/** Everyone's settled days, without spending anything. `viewer` brings the zone their phone just sent. */
export async function peekStreaks(
  sql: SQL,
  ids: string[],
  now: Date,
  viewer: { id: string; zone: string | null },
): Promise<Map<string, Settled>> {
  const users = await sql.query<{ id: string; freezes: number; zone: string | null }>(
    `SELECT id AS "id", streak_freezes AS "freezes", time_zone AS "zone" FROM users WHERE id = ANY($1::uuid[])`,
    [ids],
  );
  const rows = await sql.query<StreakDay & { userId: string }>(
    `SELECT user_id AS "userId", to_char(day, 'YYYY-MM-DD') AS "day", kind AS "kind"
     FROM streak_days WHERE user_id = ANY($1::uuid[]) ORDER BY streak_days.day`,
    [ids],
  );
  const days = new Map<string, StreakDay[]>(users.map((user) => [user.id, []]));
  for (const { userId, day, kind } of rows) days.get(userId)?.push({ day, kind });
  return new Map(
    users.map((user) => {
      const zone = (user.id === viewer.id ? viewer.zone : null) ?? user.zone;
      return [user.id, settled(days.get(user.id) ?? [], asInt(user.freezes), now, zone)];
    }),
  );
}

async function loadDays(sql: SQL, userId: string): Promise<StreakDay[]> {
  return sql.query<StreakDay>(
    `SELECT to_char(day, 'YYYY-MM-DD') AS "day", kind AS "kind"
     FROM streak_days WHERE user_id = $1 ORDER BY streak_days.day`,
    [userId],
  );
}

async function loadFreezes(sql: SQL, userId: string): Promise<number> {
  const rows = await sql.query<{ freezes: number }>(
    `SELECT streak_freezes AS "freezes" FROM users WHERE id = $1`,
    [userId],
  );
  return asInt(rows[0]?.freezes ?? 0);
}

/** Spends freezes on missed days. Call it in a transaction with the user locked. */
export async function settleStreak(sql: SQL, userId: string, now: Date, zone: string | null) {
  if (zone && isZone(zone)) {
    await sql.query(`UPDATE users SET time_zone = $2 WHERE id = $1 AND time_zone IS DISTINCT FROM $2`, [userId, zone]);
  }
  const days = await loadDays(sql, userId);
  let freezes = await loadFreezes(sql, userId);
  const today = effectiveToday(days, localDay(now, zone));
  const missed = daysToFreeze(days, freezes, today);
  for (const day of missed) {
    await sql.query(`INSERT INTO streak_days (user_id, day, kind) VALUES ($1, $2, 'freeze')`, [userId, day]);
    days.push({ day, kind: "freeze" });
  }
  if (missed.length > 0) {
    freezes -= missed.length;
    await sql.query(`UPDATE users SET streak_freezes = $2 WHERE id = $1`, [userId, freezes]);
  }
  return { days, freezes, today };
}

export async function streakStatus(sql: SQL, userId: string, now: Date, zone: string | null) {
  const { days, freezes, today } = await settleStreak(sql, userId, now, zone);
  const summary = summarize(days, today);
  const oldest = addDays(today, 1 - HISTORY_DAYS);
  return {
    ...summary,
    today,
    freezes,
    maxFreezes: MAX_FREEZES,
    freezePrice: FREEZE_PRICE,
    days: days.filter((entry) => entry.day >= oldest),
    nextMilestone: MILESTONES.find((milestone) => milestone.days > summary.current) ?? null,
  };
}

/** Counts today and pays what it earns. Call `settleStreak` first, in the same transaction. */
export async function recordDay(
  sql: SQL,
  userId: string,
  today: string,
  now: Date,
): Promise<StreakResult> {
  const added = await sql.query(
    `INSERT INTO streak_days (user_id, day, kind) VALUES ($1, $2, 'quest')
     ON CONFLICT (user_id, day) DO UPDATE SET kind = 'quest' WHERE streak_days.kind = 'freeze'
     RETURNING 1 AS ok`,
    [userId, today],
  );
  const { current } = summarize(await loadDays(sql, userId), today);
  if (added.length === 0) {
    return { current, extended: false, milestoneCoins: 0, freezeEarned: false };
  }

  const milestoneCoins = MILESTONES.find((milestone) => milestone.days === current)?.coins ?? 0;
  if (milestoneCoins > 0) {
    await sql.query(
      `INSERT INTO coin_ledger (id, user_id, amount, reason, day, created_at)
       VALUES ($1, $2, $3, 'streak', $4, $5)`,
      [randomUUID(), userId, milestoneCoins, today, now.toISOString()],
    );
  }
  let freezeEarned = false;
  if (current % FREEZE_EVERY_DAYS === 0) {
    const earned = await sql.query(
      `UPDATE users SET streak_freezes = streak_freezes + 1
       WHERE id = $1 AND streak_freezes < $2 RETURNING 1 AS ok`,
      [userId, MAX_FREEZES],
    );
    freezeEarned = earned.length > 0;
  }
  return { current, extended: true, milestoneCoins, freezeEarned };
}
