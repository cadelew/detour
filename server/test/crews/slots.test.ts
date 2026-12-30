import { describe, expect, it } from "vitest";
import { suggestSlots } from "../../src/crews/slots.js";
import {
  berkeleyDate,
  expireIntervals,
  mergeIntervals,
  nextQuarter,
} from "../../src/crews/time.js";

describe("crew interval helpers", () => {
  it("merges overlapping and adjacent intervals", () => {
    expect(
      mergeIntervals([
        { start: "2027-01-16T19:00:00.000Z", end: "2027-01-16T21:00:00.000Z" },
        { start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T19:00:00.000Z" },
        { start: "2027-01-16T20:30:00.000Z", end: "2027-01-16T22:00:00.000Z" },
      ]),
    ).toEqual([{ start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T22:00:00.000Z" }]);
  });

  it("expires elapsed ranges from the next quarter hour", () => {
    const now = new Date("2027-01-15T18:07:00.000Z");
    expect(nextQuarter(now).toISOString()).toBe("2027-01-15T18:15:00.000Z");
    expect(
      expireIntervals(
        [{ start: "2027-01-15T18:00:00.000Z", end: "2027-01-15T20:00:00.000Z" }],
        now,
      ),
    ).toEqual([{ start: "2027-01-15T18:15:00.000Z", end: "2027-01-15T20:00:00.000Z" }]);
  });

  it("treats aligned now as an inclusive quarter start", () => {
    const now = new Date("2027-01-15T18:00:00.000Z");
    expect(nextQuarter(now).toISOString()).toBe("2027-01-15T18:00:00.000Z");
  });
});

describe("privacy-preserving slot suggestions", () => {
  const now = new Date("2027-01-15T18:00:00.000Z");

  it("requires two covering members and ignores missing grants", () => {
    const slots = suggestSlots(
      [
        {
          userId: "a",
          intervals: [{ start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T21:00:00.000Z" }],
        },
        { userId: "b", intervals: [] },
      ],
      60,
      now,
    );
    expect(slots).toEqual([]);
  });

  it("counts only members who cover the entire slot", () => {
    const slots = suggestSlots(
      [
        {
          userId: "a",
          intervals: [{ start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T20:00:00.000Z" }],
        },
        {
          userId: "b",
          intervals: [{ start: "2027-01-16T18:30:00.000Z", end: "2027-01-16T20:00:00.000Z" }],
        },
      ],
      60,
      now,
    );
    expect(slots.length).toBeGreaterThan(0);
    expect(slots.every((slot) => slot.freeCount === 2)).toBe(true);
    expect(slots.every((slot) => slot.start >= "2027-01-16T18:30:00.000Z")).toBe(true);
  });

  it("picks one slot per Berkeley date before non-overlapping fillers", () => {
    const grants = [
      {
        userId: "a",
        intervals: [
          { start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T23:00:00.000Z" },
          { start: "2027-01-17T18:00:00.000Z", end: "2027-01-17T21:00:00.000Z" },
        ],
      },
      {
        userId: "b",
        intervals: [
          { start: "2027-01-16T18:00:00.000Z", end: "2027-01-16T23:00:00.000Z" },
          { start: "2027-01-17T18:00:00.000Z", end: "2027-01-17T21:00:00.000Z" },
        ],
      },
    ];
    const slots = suggestSlots(grants, 60, now);
    expect(slots).toHaveLength(3);
    const dates = slots.map((slot) => berkeleyDate(slot.start));
    expect(new Set(dates).size).toBeGreaterThanOrEqual(2);
    expect(dates).toContain("2027-01-16");
    expect(dates).toContain("2027-01-17");
  });

  it("groups DST spring-forward slots by Berkeley local date", () => {
    const dstNow = new Date("2027-03-13T18:00:00.000Z");
    expect(berkeleyDate("2027-03-14T09:00:00.000Z")).toBe("2027-03-14");
    expect(berkeleyDate("2027-03-14T10:00:00.000Z")).toBe("2027-03-14");
    const grants = [
      {
        userId: "a",
        intervals: [
          { start: "2027-03-13T20:00:00.000Z", end: "2027-03-13T23:00:00.000Z" },
          { start: "2027-03-14T18:00:00.000Z", end: "2027-03-14T21:00:00.000Z" },
        ],
      },
      {
        userId: "b",
        intervals: [
          { start: "2027-03-13T20:00:00.000Z", end: "2027-03-13T23:00:00.000Z" },
          { start: "2027-03-14T18:00:00.000Z", end: "2027-03-14T21:00:00.000Z" },
        ],
      },
    ];
    const slots = suggestSlots(grants, 60, dstNow);
    const dates = new Set(slots.map((slot) => berkeleyDate(slot.start)));
    expect(dates.has("2027-03-13")).toBe(true);
    expect(dates.has("2027-03-14")).toBe(true);
  });

  it("groups DST fall-back slots by Berkeley local date", () => {
    expect(berkeleyDate("2027-11-07T08:30:00.000Z")).toBe("2027-11-07");
    expect(berkeleyDate("2027-11-07T09:30:00.000Z")).toBe("2027-11-07");
    const fallNow = new Date("2027-11-06T18:00:00.000Z");
    const grants = [
      {
        userId: "a",
        intervals: [
          { start: "2027-11-06T20:00:00.000Z", end: "2027-11-06T23:00:00.000Z" },
          { start: "2027-11-07T18:00:00.000Z", end: "2027-11-07T21:00:00.000Z" },
        ],
      },
      {
        userId: "b",
        intervals: [
          { start: "2027-11-06T20:00:00.000Z", end: "2027-11-06T23:00:00.000Z" },
          { start: "2027-11-07T18:00:00.000Z", end: "2027-11-07T21:00:00.000Z" },
        ],
      },
    ];
    const slots = suggestSlots(grants, 60, fallNow);
    const dates = new Set(slots.map((slot) => berkeleyDate(slot.start)));
    expect(dates.has("2027-11-06")).toBe(true);
    expect(dates.has("2027-11-07")).toBe(true);
  });
});
