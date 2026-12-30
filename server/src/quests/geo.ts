export const EARTH_RADIUS_M = 6371000;

export const ORIGINS = {
  campus: { lat: 37.8719, lng: -122.2585 },
  downtown: { lat: 37.8701, lng: -122.2681 },
  southside: { lat: 37.8675, lng: -122.2589 },
} as const;

export type OriginName = keyof typeof ORIGINS;

export function originPoint(origin: string): { lat: number; lng: number } {
  if (origin === "campus" || origin === "downtown" || origin === "southside") {
    return ORIGINS[origin];
  }
  throw new Error(`Unknown origin: ${origin}`);
}

function toRad(degrees: number): number {
  return (degrees * Math.PI) / 180;
}

/** Unrounded Haversine distance in meters. */
export function haversineM(
  lat1: number,
  lng1: number,
  lat2: number,
  lng2: number,
): number {
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_RADIUS_M * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function travelMinutes(distanceM: number): number {
  return 2 * Math.ceil(distanceM / 70) + 5;
}

export function totalMinutesFor(activityMinutes: number, distanceM: number): number {
  return activityMinutes + travelMinutes(distanceM);
}

/** Point due north of origin at an exact meridian Haversine distance. */
export function pointNorthOf(
  lat: number,
  lng: number,
  distanceM: number,
): { lat: number; lng: number } {
  const dLat = (distanceM / EARTH_RADIUS_M) * (180 / Math.PI);
  return { lat: lat + dLat, lng };
}
