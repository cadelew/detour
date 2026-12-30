import { describe, expect, it } from "vitest";
import { ORIGINS, pointNorthOf, totalMinutesFor } from "../../src/quests/geo.js";
import {
  rankQuests,
  selectTodayQuests,
  type Candidate,
  type RankProfile,
} from "../../src/quests/rank.js";

const NOW = new Date("2027-01-15T18:00:00.000Z");

const PROFILE: RankProfile = {
  interests: ["outdoors", "culture", "creative"],
  origin: "campus",
  minutes: 60,
  budgetCents: 1500,
  radiusM: 2000,
  stepFree: false,
};

function candidate(overrides: Partial<Candidate> = {}): Candidate {
  return {
    id: "10000000-0000-4000-8000-000000000001",
    templateId: "20000000-0000-4000-8000-000000000001",
    title: "Notice Sather Gate",
    description: "Campus loop",
    category: "outdoors",
    place: "Sather Gate",
    lat: ORIGINS.campus.lat,
    lng: ORIGINS.campus.lng,
    minutes: 15,
    costCents: 0,
    minParty: 1,
    maxParty: 4,
    stepFree: true,
    safety: "Stay on public paths.",
    xp: 50,
    safe: true,
    visible: true,
    validFrom: "2026-01-01T00:00:00.000Z",
    validTo: null,
    ...overrides,
  };
}

describe("rankQuests", () => {
  it("keeps the campus seed feasible and reports rounded distance plus time fit", () => {
    const ranked = rankQuests({
      profile: PROFILE,
      now: NOW,
      candidates: [candidate()],
      recentTemplateIds: [],
    });
    expect(ranked).toHaveLength(1);
    expect(ranked[0]?.distanceM).toBe(0);
    expect(ranked[0]?.totalMinutes).toBe(20);
    expect(ranked[0]?.reason).toBe("Fits your 60-minute window and matches outdoors.");
  });

  it("filters unsafe, hidden, party, step-free, budget, radius, and time boundaries", () => {
    const inside = pointNorthOf(ORIGINS.campus.lat, ORIGINS.campus.lng, 399);
    const outside = pointNorthOf(ORIGINS.campus.lat, ORIGINS.campus.lng, 401);
    const ranked = rankQuests({
      profile: { ...PROFILE, stepFree: true, budgetCents: 500, minutes: 30, radiusM: 400 },
      now: NOW,
      candidates: [
        candidate({ id: "10000000-0000-4000-8000-000000000101", safe: false }),
        candidate({ id: "10000000-0000-4000-8000-000000000102", visible: false }),
        candidate({ id: "10000000-0000-4000-8000-000000000103", minParty: 2 }),
        candidate({ id: "10000000-0000-4000-8000-000000000104", stepFree: false }),
        candidate({ id: "10000000-0000-4000-8000-000000000105", costCents: 501 }),
        candidate({
          id: "10000000-0000-4000-8000-000000000106",
          lat: outside.lat,
          lng: outside.lng,
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000107",
          minutes: 26,
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000108",
          lat: inside.lat,
          lng: inside.lng,
          minutes: 10,
          costCents: 500,
        }),
      ],
      recentTemplateIds: [],
    });
    expect(ranked.map((quest) => quest.id)).toEqual(["10000000-0000-4000-8000-000000000108"]);
    expect(ranked[0]?.distanceM).toBe(399);
  });

  it("requires validity through the computed finish time", () => {
    const ranked = rankQuests({
      profile: PROFILE,
      now: NOW,
      candidates: [
        candidate({
          id: "10000000-0000-4000-8000-000000000201",
          validTo: "2027-01-15T18:19:59.000Z",
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000202",
          validTo: "2027-01-15T18:20:00.000Z",
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000203",
          validFrom: "2027-01-15T18:00:01.000Z",
        }),
      ],
      recentTemplateIds: [],
    });
    expect(ranked.map((quest) => quest.id)).toEqual(["10000000-0000-4000-8000-000000000202"]);
  });

  it("breaks score ties by instance id ASCII order", () => {
    const ranked = rankQuests({
      profile: PROFILE,
      now: NOW,
      candidates: [
        candidate({
          id: "10000000-0000-4000-8000-0000000000bb",
          templateId: "20000000-0000-4000-8000-0000000000bb",
        }),
        candidate({
          id: "10000000-0000-4000-8000-0000000000aa",
          templateId: "20000000-0000-4000-8000-0000000000aa",
        }),
      ],
      recentTemplateIds: [],
    });
    expect(ranked.map((quest) => quest.id)).toEqual([
      "10000000-0000-4000-8000-0000000000aa",
      "10000000-0000-4000-8000-0000000000bb",
    ]);
  });

  it("drops novelty after a recent completion of the same template", () => {
    const shared = {
      profile: PROFILE,
      now: NOW,
      candidates: [
        candidate({
          id: "10000000-0000-4000-8000-000000000301",
          templateId: "20000000-0000-4000-8000-000000000301",
          category: "food",
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000302",
          templateId: "20000000-0000-4000-8000-000000000302",
          category: "food",
        }),
      ],
    };
    const fresh = rankQuests({ ...shared, recentTemplateIds: [] });
    const stale = rankQuests({
      ...shared,
      recentTemplateIds: ["20000000-0000-4000-8000-000000000301"],
    });
    expect(fresh[0]?.id).toBe("10000000-0000-4000-8000-000000000301");
    expect(stale[0]?.id).toBe("10000000-0000-4000-8000-000000000302");
  });

  it("uses budgetFit 1 when the profile budget is zero", () => {
    const ranked = rankQuests({
      profile: { ...PROFILE, budgetCents: 0 },
      now: NOW,
      candidates: [
        candidate({ costCents: 0 }),
        candidate({
          id: "10000000-0000-4000-8000-000000000401",
          costCents: 1,
        }),
      ],
      recentTemplateIds: [],
    });
    expect(ranked).toHaveLength(1);
    expect(ranked[0]?.costCents).toBe(0);
  });

  it("mentions time fit without a category when interests do not match", () => {
    const ranked = rankQuests({
      profile: PROFILE,
      now: NOW,
      candidates: [candidate({ category: "food" })],
      recentTemplateIds: [],
    });
    expect(ranked[0]?.reason).toBe("Fits your 60-minute window.");
  });

  it("ranks portable quests with null coordinates and no travel time", () => {
    const ranked = rankQuests({
      profile: { ...PROFILE, origin: "anywhere", minutes: 15, radiusM: 100 },
      now: NOW,
      catalogMode: "portable",
      candidates: [
        candidate({
          id: "11000000-0000-4000-8000-000000000001",
          templateId: "21000000-0000-4000-8000-000000000001",
          title: "Find three shapes",
          category: "creative",
          place: "Anywhere",
          lat: null,
          lng: null,
          minutes: 15,
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000001",
          lat: ORIGINS.campus.lat,
          lng: ORIGINS.campus.lng,
        }),
      ],
      recentTemplateIds: [],
    });
    expect(ranked).toHaveLength(1);
    expect(ranked[0]).toMatchObject({
      id: "11000000-0000-4000-8000-000000000001",
      place: "Anywhere",
      lat: null,
      lng: null,
      distanceM: null,
      minutes: 15,
      totalMinutes: 15,
    });
  });

  it("ignores radius for portable ranking", () => {
    const portable = candidate({
      id: "11000000-0000-4000-8000-000000000001",
      templateId: "21000000-0000-4000-8000-000000000001",
      place: "Anywhere",
      lat: null,
      lng: null,
      minutes: 15,
    });
    const tight = rankQuests({
      profile: { ...PROFILE, origin: "campus", radiusM: 100 },
      now: NOW,
      catalogMode: "portable",
      candidates: [portable],
      recentTemplateIds: [],
    });
    const wide = rankQuests({
      profile: { ...PROFILE, origin: "campus", radiusM: 5000 },
      now: NOW,
      catalogMode: "portable",
      candidates: [portable],
      recentTemplateIds: [],
    });
    expect(tight.map((quest) => quest.id)).toEqual(wide.map((quest) => quest.id));
    expect(tight[0]?.distanceM).toBeNull();
  });

  it("uses unrounded distance for the time formula", () => {
    const point = pointNorthOf(ORIGINS.campus.lat, ORIGINS.campus.lng, 70.1);
    const ranked = rankQuests({
      profile: PROFILE,
      now: NOW,
      candidates: [candidate({ lat: point.lat, lng: point.lng, minutes: 15 })],
      recentTemplateIds: [],
    });
    expect(ranked[0]?.totalMinutes).toBe(totalMinutesFor(15, 70.1));
    expect(ranked[0]?.distanceM).toBe(70);
  });
});

describe("selectTodayQuests", () => {
  it("picks distinct categories first, then fills by rank", () => {
    const ranked = rankQuests({
      profile: PROFILE,
      now: NOW,
      candidates: [
        candidate({ id: "10000000-0000-4000-8000-000000000501", category: "outdoors", minutes: 40 }),
        candidate({ id: "10000000-0000-4000-8000-000000000502", category: "outdoors", minutes: 35 }),
        candidate({ id: "10000000-0000-4000-8000-000000000503", category: "culture", minutes: 30 }),
        candidate({ id: "10000000-0000-4000-8000-000000000504", category: "creative", minutes: 25 }),
      ],
      recentTemplateIds: [],
    });
    const today = selectTodayQuests(ranked);
    expect(today).toHaveLength(3);
    expect(new Set(today.map((quest) => quest.category)).size).toBe(3);
  });

  it("replaces the last pick when no free option is present", () => {
    const ranked = rankQuests({
      profile: { ...PROFILE, budgetCents: 3000 },
      now: NOW,
      candidates: [
        candidate({
          id: "10000000-0000-4000-8000-000000000601",
          category: "outdoors",
          costCents: 100,
          minutes: 40,
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000602",
          category: "culture",
          costCents: 100,
          minutes: 35,
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000603",
          category: "creative",
          costCents: 100,
          minutes: 30,
        }),
        candidate({
          id: "10000000-0000-4000-8000-000000000604",
          category: "food",
          costCents: 0,
          minutes: 15,
        }),
      ],
      recentTemplateIds: [],
    });
    const today = selectTodayQuests(ranked);
    expect(today.some((quest) => quest.costCents === 0)).toBe(true);
    expect(today).toHaveLength(3);
  });
});
