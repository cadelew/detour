import { coinsFor } from "./rewards.js";
import type { CatalogMode } from "../core.js";
import { haversineM, originPoint, totalMinutesFor } from "./geo.js";

/** Wire profile fields used by ranking. Compatible with A's Profile. */
export type RankProfile = {
  interests: string[];
  origin: string;
  minutes: number;
  budgetCents: number;
  radiusM: number;
  stepFree: boolean;
};

export type Quest = {
  id: string;
  title: string;
  description: string;
  category: string;
  place: string;
  lat: number | null;
  lng: number | null;
  minutes: number;
  totalMinutes: number;
  distanceM: number | null;
  costCents: number;
  minParty: number;
  maxParty: number;
  stepFree: boolean;
  safety: string;
  xp: number;
  coins: number;
  reason: string;
};

export type Candidate = Omit<Quest, "distanceM" | "totalMinutes" | "reason" | "coins"> & {
  templateId: string;
  safe: boolean;
  visible: boolean;
  validFrom: string;
  validTo: string | null;
};

export type RankInput = {
  profile: RankProfile;
  now: Date;
  candidates: Candidate[];
  recentTemplateIds: string[];
  catalogMode?: CatalogMode;
};

type Scored = {
  quest: Quest;
  score: number;
};

function reasonFor(profile: RankProfile, category: string): string {
  if (profile.interests.includes(category)) {
    return `Fits your ${profile.minutes}-minute window and matches ${category}.`;
  }
  return `Fits your ${profile.minutes}-minute window.`;
}

function isValidThroughFinish(candidate: Candidate, now: Date, totalMinutes: number): boolean {
  const validFrom = new Date(candidate.validFrom);
  if (Number.isNaN(validFrom.getTime()) || now < validFrom) {
    return false;
  }
  if (candidate.validTo == null) {
    return true;
  }
  const validTo = new Date(candidate.validTo);
  if (Number.isNaN(validTo.getTime())) {
    return false;
  }
  const finish = new Date(now.getTime() + totalMinutes * 60_000);
  return finish <= validTo;
}

function portableMode(input: RankInput): boolean {
  return input.catalogMode === "portable" || input.profile.origin === "anywhere";
}

function hasFixedPlace(candidate: Candidate): candidate is Candidate & { lat: number; lng: number } {
  return candidate.lat != null && candidate.lng != null;
}

function isPortablePlace(candidate: Candidate): boolean {
  return candidate.lat == null && candidate.lng == null;
}

export function rankQuests(input: RankInput): Quest[] {
  const portable = portableMode(input);
  const origin = portable ? null : originPoint(input.profile.origin);
  const recent = new Set(input.recentTemplateIds);
  const scored: Scored[] = [];

  for (const candidate of input.candidates) {
    if (!candidate.safe || !candidate.visible) {
      continue;
    }
    if (candidate.minParty > 1 || candidate.maxParty < 1) {
      continue;
    }
    if (input.profile.stepFree && !candidate.stepFree) {
      continue;
    }
    if (candidate.costCents > input.profile.budgetCents) {
      continue;
    }

    let totalMinutes: number;
    let distanceM: number | null;
    let lat: number | null;
    let lng: number | null;
    let proximity = 0;

    if (portable) {
      if (!isPortablePlace(candidate)) {
        continue;
      }
      totalMinutes = candidate.minutes;
      distanceM = null;
      lat = null;
      lng = null;
    } else {
      if (!origin || !hasFixedPlace(candidate)) {
        continue;
      }
      const distance = haversineM(origin.lat, origin.lng, candidate.lat, candidate.lng);
      if (distance > input.profile.radiusM) {
        continue;
      }
      totalMinutes = totalMinutesFor(candidate.minutes, distance);
      distanceM = Math.round(distance);
      lat = candidate.lat;
      lng = candidate.lng;
      proximity = 18 * (1 - distance / input.profile.radiusM);
    }

    if (totalMinutes > input.profile.minutes) {
      continue;
    }
    if (!isValidThroughFinish(candidate, input.now, totalMinutes)) {
      continue;
    }

    const interest = input.profile.interests.includes(candidate.category) ? 1 : 0;
    const novel = recent.has(candidate.templateId) ? 0 : 1;
    const budgetFit =
      input.profile.budgetCents === 0
        ? 1
        : 1 - candidate.costCents / input.profile.budgetCents;
    const score =
      24 * interest +
      22 * (totalMinutes / input.profile.minutes) +
      proximity +
      14 +
      12 * novel +
      10 * budgetFit;

    scored.push({
      score,
      quest: {
        id: candidate.id,
        title: candidate.title,
        description: candidate.description,
        category: candidate.category,
        place: candidate.place,
        lat,
        lng,
        minutes: candidate.minutes,
        totalMinutes,
        distanceM,
        costCents: candidate.costCents,
        minParty: candidate.minParty,
        maxParty: candidate.maxParty,
        stepFree: candidate.stepFree,
        safety: candidate.safety,
        xp: candidate.xp,
        coins: coinsFor(candidate.minutes),
        reason: reasonFor(input.profile, candidate.category),
      },
    });
  }

  scored.sort((a, b) => {
    if (b.score !== a.score) {
      return b.score - a.score;
    }
    if (a.quest.id < b.quest.id) {
      return -1;
    }
    if (a.quest.id > b.quest.id) {
      return 1;
    }
    return 0;
  });

  return scored.map((item) => item.quest);
}

/** Today: first three distinct categories, then fill by rank, then ensure a free option. */
export function selectTodayQuests(ranked: Quest[]): Quest[] {
  const picked: Quest[] = [];
  const categories = new Set<string>();

  for (const quest of ranked) {
    if (picked.length >= 3) {
      break;
    }
    if (!categories.has(quest.category)) {
      picked.push(quest);
      categories.add(quest.category);
    }
  }

  if (picked.length < 3) {
    const ids = new Set(picked.map((quest) => quest.id));
    for (const quest of ranked) {
      if (picked.length >= 3) {
        break;
      }
      if (!ids.has(quest.id)) {
        picked.push(quest);
        ids.add(quest.id);
      }
    }
  }

  const hasFree = picked.some((quest) => quest.costCents === 0);
  if (!hasFree) {
    const free = ranked.find((quest) => quest.costCents === 0);
    if (free) {
      if (picked.length === 0) {
        picked.push(free);
      } else if (!picked.some((quest) => quest.id === free.id)) {
        picked[picked.length - 1] = free;
      }
    }
  }

  return picked;
}

export function findRankedQuest(ranked: Quest[], id: string): Quest | undefined {
  return ranked.find((quest) => quest.id === id);
}
