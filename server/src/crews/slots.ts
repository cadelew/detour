import {
  QUARTER_MS,
  berkeleyDate,
  covers,
  expireIntervals,
  horizonEnd,
  nextQuarter,
  overlaps,
  type Interval,
} from "./time.js";

export type Slot = { start: string; end: string; freeCount: number };

export type MemberGrant = {
  userId: string;
  intervals: Interval[];
};

export function coveringCount(
  grants: MemberGrant[],
  start: string,
  end: string,
): number {
  let count = 0;
  for (const grant of grants) {
    if (grant.intervals.length > 0 && covers(grant.intervals, start, end)) count += 1;
  }
  return count;
}

export function displayedFreeCount(raw: number): number {
  return raw < 2 ? 0 : raw;
}

export function suggestSlots(
  grants: MemberGrant[],
  minutes: number,
  now: Date,
): Slot[] {
  const durationMs = minutes * 60 * 1000;
  const startFloor = nextQuarter(now).getTime();
  const endCap = horizonEnd(now).getTime();
  const live = grants.map((grant) => ({
    userId: grant.userId,
    intervals: expireIntervals(grant.intervals, now),
  }));

  const candidates: Slot[] = [];
  for (let t = startFloor; t + durationMs <= endCap; t += QUARTER_MS) {
    const start = new Date(t).toISOString();
    const end = new Date(t + durationMs).toISOString();
    const freeCount = coveringCount(live, start, end);
    if (freeCount >= 2) candidates.push({ start, end, freeCount });
  }

  candidates.sort(
    (a, b) => b.freeCount - a.freeCount || a.start.localeCompare(b.start),
  );

  const chosen: Slot[] = [];
  const usedDates = new Set<string>();
  const remaining: Slot[] = [];
  for (const slot of candidates) {
    const date = berkeleyDate(slot.start);
    if (!usedDates.has(date) && chosen.length < 3) {
      chosen.push(slot);
      usedDates.add(date);
    } else {
      remaining.push(slot);
    }
  }
  for (const slot of remaining) {
    if (chosen.length >= 3) break;
    if (chosen.every((picked) => !overlaps(picked, slot))) chosen.push(slot);
  }
  return chosen;
}
