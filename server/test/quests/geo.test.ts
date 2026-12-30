import { describe, expect, it } from "vitest";
import {
  haversineM,
  ORIGINS,
  pointNorthOf,
  totalMinutesFor,
  travelMinutes,
} from "../../src/quests/geo.js";

describe("quest geo", () => {
  it("returns zero distance at the same point", () => {
    expect(haversineM(ORIGINS.campus.lat, ORIGINS.campus.lng, ORIGINS.campus.lat, ORIGINS.campus.lng)).toBe(0);
  });

  it("computes campus to downtown near the expected walk", () => {
    const distance = haversineM(
      ORIGINS.campus.lat,
      ORIGINS.campus.lng,
      ORIGINS.downtown.lat,
      ORIGINS.downtown.lng,
    );
    expect(distance).toBeGreaterThan(800);
    expect(distance).toBeLessThan(950);
  });

  it("places a meridian point at the requested Haversine radius", () => {
    const point = pointNorthOf(ORIGINS.campus.lat, ORIGINS.campus.lng, 2000);
    const distance = haversineM(ORIGINS.campus.lat, ORIGINS.campus.lng, point.lat, point.lng);
    expect(distance).toBeCloseTo(2000, 6);
  });

  it("adds round-trip walk minutes and a five-minute buffer", () => {
    expect(travelMinutes(0)).toBe(5);
    expect(travelMinutes(70)).toBe(7);
    expect(travelMinutes(70.1)).toBe(9);
    expect(totalMinutesFor(15, 0)).toBe(20);
  });
});
