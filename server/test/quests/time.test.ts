import { describe, expect, it } from "vitest";
import {
  berkeleyDay,
  berkeleyLocalToUtc,
  berkeleyMonth,
  berkeleyMonthRange,
  utcDay,
  utcMonth,
  utcMonthRange,
} from "../../src/quests/time.js";

describe("Berkeley time", () => {
  it("maps the default fixture instant to 15 January 2027 in Berkeley", () => {
    const now = new Date("2027-01-15T18:00:00.000Z");
    expect(berkeleyDay(now)).toBe("2027-01-15");
    expect(berkeleyMonth(now)).toBe("2027-01");
  });

  it("treats 08:00Z in January as Berkeley midnight", () => {
    expect(berkeleyDay(new Date("2027-01-16T07:59:59.000Z"))).toBe("2027-01-15");
    expect(berkeleyDay(new Date("2027-01-16T08:00:00.000Z"))).toBe("2027-01-16");
  });

  it("builds a half-open January 2027 month range in UTC", () => {
    const range = berkeleyMonthRange(new Date("2027-01-15T18:00:00.000Z"));
    expect(range.month).toBe("2027-01");
    expect(range.start.toISOString()).toBe("2027-01-01T08:00:00.000Z");
    expect(range.end.toISOString()).toBe("2027-02-01T08:00:00.000Z");
  });

  it("round-trips a Berkeley local midnight through UTC", () => {
    const midnight = berkeleyLocalToUtc(2027, 1, 16);
    expect(midnight.toISOString()).toBe("2027-01-16T08:00:00.000Z");
  });
});

describe("UTC time", () => {
  it("uses UTC calendar dates for portable day and month", () => {
    const now = new Date("2027-01-15T18:00:00.000Z");
    expect(utcDay(now)).toBe("2027-01-15");
    expect(utcMonth(now)).toBe("2027-01");
  });

  it("rolls the UTC day at midnight Z", () => {
    expect(utcDay(new Date("2027-01-15T23:59:59.000Z"))).toBe("2027-01-15");
    expect(utcDay(new Date("2027-01-16T00:00:00.000Z"))).toBe("2027-01-16");
  });

  it("builds a half-open UTC month range", () => {
    const range = utcMonthRange(new Date("2027-01-15T18:00:00.000Z"));
    expect(range.month).toBe("2027-01");
    expect(range.start.toISOString()).toBe("2027-01-01T00:00:00.000Z");
    expect(range.end.toISOString()).toBe("2027-02-01T00:00:00.000Z");
  });
});
