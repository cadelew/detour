import type { CatalogMode, Profile } from "../core.js";
import type { SQL } from "../db.js";
import { originPoint } from "./geo.js";
import type { Candidate } from "./rank.js";
import { asBoolean, asInt, asNumberOrNull, asString } from "./rows.js";
import { toIso, toIsoOrNull } from "./time.js";

const CANDIDATE_LIMIT = 200;

const CANDIDATE_SELECT = `
  SELECT
    i.id AS "id",
    t.id AS "templateId",
    t.title AS "title",
    t.description AS "description",
    t.category AS "category",
    i.place AS "place",
    i.lat AS "lat",
    i.lng AS "lng",
    t.minutes AS "minutes",
    t.cost_cents AS "costCents",
    t.min_party AS "minParty",
    t.max_party AS "maxParty",
    t.step_free AS "stepFree",
    t.safety AS "safety",
    t.xp AS "xp",
    i.safe AS "safe",
    i.visible AS "visible",
    i.valid_from AS "validFrom",
    i.valid_to AS "validTo"
  FROM quest_instances i
  JOIN quest_templates t ON t.id = i.template_id
`;

function mapCandidate(row: Record<string, unknown>): Candidate {
  return {
    id: asString(row.id),
    templateId: asString(row.templateId),
    title: asString(row.title),
    description: asString(row.description),
    category: asString(row.category),
    place: asString(row.place),
    lat: asNumberOrNull(row.lat),
    lng: asNumberOrNull(row.lng),
    minutes: asInt(row.minutes),
    costCents: asInt(row.costCents),
    minParty: asInt(row.minParty),
    maxParty: asInt(row.maxParty),
    stepFree: asBoolean(row.stepFree),
    safety: asString(row.safety),
    xp: asInt(row.xp),
    safe: asBoolean(row.safe),
    visible: asBoolean(row.visible),
    validFrom: toIso(row.validFrom),
    validTo: toIsoOrNull(row.validTo),
  };
}

async function hasGeomColumn(sql: SQL): Promise<boolean> {
  const rows = await sql.query<{ present: number }>(
    `SELECT 1::int AS "present"
     FROM information_schema.columns
     WHERE table_name = 'quest_instances' AND column_name = 'geom'
     LIMIT 1`,
  );
  return rows.length > 0;
}

export function catalogModeFor(profile: Profile, catalogMode?: CatalogMode): CatalogMode {
  if (catalogMode === "portable" || profile.origin === "anywhere") {
    return "portable";
  }
  return catalogMode ?? "legacy";
}

export async function loadCandidates(
  sql: SQL,
  profile: Profile,
  catalogMode?: CatalogMode,
  rooms: string[] = [],
): Promise<Candidate[]> {
  const mode = catalogModeFor(profile, catalogMode);

  if (mode === "portable") {
    const rows = await sql.query<Record<string, unknown>>(
      `${CANDIDATE_SELECT}
       WHERE i.lat IS NULL
         AND i.lng IS NULL
         AND i.visible = true
         AND i.safe = true
         AND (i.den_room IS NULL OR i.den_room = ANY($2::text[]))
       ORDER BY i.id ASC
       LIMIT $1`,
      [CANDIDATE_LIMIT, rooms],
    );
    return rows.map(mapCandidate);
  }

  const origin = originPoint(profile.origin);
  if (await hasGeomColumn(sql)) {
    const rows = await sql.query<Record<string, unknown>>(
      `${CANDIDATE_SELECT}
       WHERE i.geom IS NOT NULL
         AND i.lat IS NOT NULL
         AND i.lng IS NOT NULL
         AND ST_DWithin(
           i.geom,
           ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography,
           $3
         )
       ORDER BY i.id ASC
       LIMIT $4`,
      [origin.lng, origin.lat, profile.radiusM * 1.01, CANDIDATE_LIMIT],
    );
    return rows.map(mapCandidate);
  }

  const rows = await sql.query<Record<string, unknown>>(
    `${CANDIDATE_SELECT}
     WHERE i.lat IS NOT NULL
       AND i.lng IS NOT NULL
     ORDER BY i.id ASC
     LIMIT $1`,
    [CANDIDATE_LIMIT],
  );
  return rows.map(mapCandidate);
}

export async function loadCandidateById(sql: SQL, id: string): Promise<Candidate | null> {
  const rows = await sql.query<Record<string, unknown>>(
    `${CANDIDATE_SELECT} WHERE i.id = $1`,
    [id],
  );
  const row = rows[0];
  return row ? mapCandidate(row) : null;
}

export async function loadRecentTemplateIds(
  sql: SQL,
  userId: string,
  now: Date,
): Promise<string[]> {
  const cutoff = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000).toISOString();
  const rows = await sql.query<{ templateId: string }>(
    `SELECT DISTINCT template_id AS "templateId"
     FROM quest_completions
     WHERE user_id = $1 AND completed_at > $2`,
    [userId, cutoff],
  );
  return rows.map((row) => asString(row.templateId));
}

export async function sumXp(sql: SQL, userId: string): Promise<number> {
  const rows = await sql.query<{ totalXP: number }>(
    `SELECT COALESCE(SUM(points), 0)::int AS "totalXP"
     FROM xp_ledger
     WHERE user_id = $1`,
    [userId],
  );
  return asInt(rows[0]?.totalXP ?? 0);
}
