-- Lane B: portable quest catalog, sessions, journal, and XP ledger.
-- Spatial geography/index live in 011_postgis.pg.sql (real Postgres only).

CREATE TABLE quest_templates (
  id uuid PRIMARY KEY,
  title text NOT NULL,
  description text NOT NULL,
  category text NOT NULL,
  minutes integer NOT NULL CHECK (minutes > 0),
  cost_cents integer NOT NULL CHECK (cost_cents >= 0),
  min_party integer NOT NULL CHECK (min_party >= 1),
  max_party integer NOT NULL CHECK (max_party >= min_party),
  step_free boolean NOT NULL,
  safety text NOT NULL,
  xp integer NOT NULL CHECK (xp >= 0)
);

CREATE TABLE quest_instances (
  id uuid PRIMARY KEY,
  template_id uuid NOT NULL REFERENCES quest_templates (id),
  place text NOT NULL,
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  safe boolean NOT NULL,
  visible boolean NOT NULL,
  valid_from timestamptz NOT NULL,
  valid_to timestamptz NULL
);

CREATE INDEX quest_instances_template_idx ON quest_instances (template_id);
CREATE INDEX quest_instances_visible_idx ON quest_instances (visible, safe);

CREATE TABLE quest_sessions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  instance_id uuid NOT NULL REFERENCES quest_instances (id),
  snapshot jsonb NOT NULL,
  accepted_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  status text NOT NULL CHECK (status IN ('active', 'abandoned', 'completed')),
  idempotency_key uuid NOT NULL,
  UNIQUE (user_id, idempotency_key)
);

CREATE INDEX quest_sessions_user_status_idx ON quest_sessions (user_id, status, expires_at);

CREATE TABLE quest_completions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  session_id uuid NOT NULL UNIQUE REFERENCES quest_sessions (id),
  instance_id uuid NOT NULL REFERENCES quest_instances (id),
  template_id uuid NOT NULL REFERENCES quest_templates (id),
  title text NOT NULL,
  category text NOT NULL,
  place text NOT NULL,
  completed_at timestamptz NOT NULL,
  xp_awarded integer NOT NULL CHECK (xp_awarded >= 0),
  method text NOT NULL CHECK (method = 'self')
);

CREATE INDEX quest_completions_user_completed_idx
  ON quest_completions (user_id, completed_at DESC, id DESC);
CREATE INDEX quest_completions_user_template_idx
  ON quest_completions (user_id, template_id, completed_at DESC);

CREATE TABLE xp_ledger (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  completion_id uuid NOT NULL UNIQUE REFERENCES quest_completions (id),
  instance_id uuid NOT NULL REFERENCES quest_instances (id),
  berkeley_day date NOT NULL,
  points integer NOT NULL CHECK (points >= 0),
  rule_version text NOT NULL,
  created_at timestamptz NOT NULL
);

CREATE INDEX xp_ledger_user_idx ON xp_ledger (user_id);
CREATE UNIQUE INDEX xp_ledger_daily_award_idx
  ON xp_ledger (user_id, instance_id, berkeley_day)
  WHERE points > 0;

-- Stable catalog. Public outdoor / self-guided Berkeley places only.
-- No venue hours are stated. Validity is open-ended.

INSERT INTO quest_templates (
  id, title, description, category, minutes, cost_cents, min_party, max_party, step_free, safety, xp
) VALUES
(
  '20000000-0000-4000-8000-000000000001',
  'Notice Sather Gate',
  'Stand at Sather Gate, read the plaques, and take a short loop on the public campus paths just inside and outside the gate. Keep moving with the flow of people.',
  'outdoors', 15, 0, 1, 4, true,
  'Watch for bikes, skateboards, and crowds. Stay on public paths and turn back if a route is closed.',
  50
),
(
  '20000000-0000-4000-8000-000000000002',
  'Pause at Memorial Glade',
  'Walk to Memorial Glade, find a public spot at the edge of the lawn, and spend a few quiet minutes noticing the trees and the Doe Library facade. Leave the grass as you found it.',
  'outdoors', 20, 0, 1, 4, true,
  'The lawn can be wet or uneven. Use paved edges if you need firmer footing.',
  50
),
(
  '20000000-0000-4000-8000-000000000003',
  'Read the Campanile esplanade',
  'Go to the esplanade at the base of the Campanile. Look up at the tower, read any public campus signs nearby, and walk the open plaza without entering buildings.',
  'culture', 20, 0, 1, 4, true,
  'Stay outside; tower access is separate and may be closed. Watch for bikes crossing the plaza.',
  50
),
(
  '20000000-0000-4000-8000-000000000004',
  'Follow Strawberry Creek',
  'Take the public paths through Faculty Glade and follow Strawberry Creek for a short stretch. Stay on established walkways and do not climb the banks.',
  'outdoors', 25, 0, 1, 4, true,
  'Creek banks can be slippery. Stay on paths and skip this walk in heavy rain.',
  100
),
(
  '20000000-0000-4000-8000-000000000005',
  'Study Doe Library from outside',
  'Walk the public exterior of Doe Memorial Library. Notice the stonework, doors, and inscriptions from the paths outside. This does not depend on indoor access.',
  'culture', 20, 0, 1, 4, true,
  'Steps and ramps vary. Use the route that matches your footing and stay out of closed doorways.',
  50
),
(
  '20000000-0000-4000-8000-000000000006',
  'Walk Lower Sproul Plaza',
  'Walk Lower Sproul Plaza and notice the public buildings, posters, and open gathering spaces. Keep the loop short and stay on the plaza.',
  'social', 20, 0, 1, 6, true,
  'The plaza is busy between classes. Stay aware of bikes and give performers space without blocking paths.',
  50
),
(
  '20000000-0000-4000-8000-000000000007',
  'Telegraph sidewalk stroll',
  'Walk the public sidewalk on Telegraph Avenue between Bancroft Way and Dwight Way. Notice murals, window displays, and street details from the sidewalk. Do not block storefronts or photograph people without asking.',
  'creative', 30, 0, 1, 4, true,
  'Stay on the sidewalk, watch traffic at crossings, and leave if a stretch feels uncomfortable.',
  100
),
(
  '20000000-0000-4000-8000-000000000008',
  'Sketch the Campanile',
  'Sit or stand in a public spot on the Campanile esplanade and sketch the tower or plaza for a short session. A notebook or phone notes is enough; no special supplies are required.',
  'creative', 25, 0, 1, 3, true,
  'Choose a spot that does not block walkways. Stay outside the tower.',
  100
),
(
  '20000000-0000-4000-8000-000000000009',
  'Packed snack on a campus bench',
  'Bring a snack you already have and eat it on a public campus bench. This quest does not require buying food or entering a cafe.',
  'food', 20, 0, 1, 4, true,
  'Pick a bench on a public path. Pack out your trash.',
  50
),
(
  '20000000-0000-4000-8000-000000000010',
  'Edwards Stadium sidewalk loop',
  'Walk the public sidewalks around Edwards Stadium and the nearby outdoor athletics edge. Keep to sidewalks and do not enter fields or gated facilities.',
  'sports', 25, 0, 1, 4, true,
  'Stay off playing surfaces and obey posted closures. Watch for bikes on adjacent streets.',
  100
),
(
  '20000000-0000-4000-8000-000000000011',
  'Center Street civic walk',
  'From the downtown Berkeley BART plaza, walk Center Street and notice civic buildings and public art from the sidewalk. This is an outdoor self-guided loop.',
  'culture', 30, 0, 1, 4, true,
  'Use marked crossings. Stay on public sidewalks and turn back if a block is closed.',
  100
),
(
  '20000000-0000-4000-8000-000000000012',
  'Berkeley Rose Garden paths',
  'Visit Berkeley Rose Garden and walk the public garden paths. Stairs and slopes are part of the grounds, so skip this quest if you need a step-free route.',
  'outdoors', 40, 0, 1, 4, false,
  'Use handrails on stairs. Paths can be steep or wet. Stay on garden paths.',
  100
),
(
  '20000000-0000-4000-8000-000000000013',
  'Civic Center Park loop',
  'Walk a short loop through Civic Center Park on the public paths. Notice the lawn, trees, and surrounding civic buildings from outside.',
  'outdoors', 25, 0, 1, 4, true,
  'Stay on park paths. Leave if the park is closed for an event.',
  50
),
(
  '20000000-0000-4000-8000-000000000014',
  'Optional downtown snack walk',
  'Walk a downtown block and, only if you want to and a shop happens to be open, buy a small snack. If nothing is open or you prefer not to buy anything, finish the walk anyway. Estimated spend is up to $8.',
  'food', 25, 800, 1, 4, true,
  'Stay on public sidewalks. Do not enter a shop that is closed or crowded past comfort.',
  50
),
(
  '20000000-0000-4000-8000-000000000015',
  'Choose a downtown takeaway meal',
  'This outing assumes you may spend up to $25 on a meal from a place you choose, if one is open. Skip it if that is over your budget. No specific venue is required.',
  'food', 30, 2500, 1, 4, true,
  'Stay on public sidewalks and use marked crossings. Do not wait in an unsafe or blocked doorway.',
  100
),
(
  '20000000-0000-4000-8000-000000000016',
  'Mural walk with a friend',
  'Walk a short public mural stretch near downtown with at least one other person. Stay on the sidewalk and do not photograph people without asking.',
  'social', 30, 0, 2, 6, true,
  'Stay on the sidewalk, watch traffic, and leave if a stretch feels uncomfortable.',
  100
),
(
  '20000000-0000-4000-8000-000000000017',
  'Marina shoreline path',
  'Walk a short stretch of the Berkeley Marina public shoreline path. Keep to the paved or marked path and turn back at the same pace.',
  'outdoors', 40, 0, 1, 4, true,
  'Wind can be strong. Stay on the public path and away from unrailed edges if conditions feel unsafe.',
  100
);

INSERT INTO quest_instances (
  id, template_id, place, lat, lng, safe, visible, valid_from, valid_to
) VALUES
(
  '10000000-0000-4000-8000-000000000001',
  '20000000-0000-4000-8000-000000000001',
  'Sather Gate', 37.8719, -122.2585, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000002',
  '20000000-0000-4000-8000-000000000002',
  'Memorial Glade', 37.8728, -122.2598, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000003',
  '20000000-0000-4000-8000-000000000003',
  'Campanile Esplanade', 37.8721, -122.2578, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000004',
  '20000000-0000-4000-8000-000000000004',
  'Faculty Glade', 37.8736, -122.2616, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000005',
  '20000000-0000-4000-8000-000000000005',
  'Doe Memorial Library', 37.8723, -122.2593, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000006',
  '20000000-0000-4000-8000-000000000006',
  'Lower Sproul Plaza', 37.8692, -122.2593, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000007',
  '20000000-0000-4000-8000-000000000007',
  'Telegraph Avenue', 37.8678, -122.2586, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000008',
  '20000000-0000-4000-8000-000000000008',
  'Campanile Esplanade', 37.8720, -122.2576, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000009',
  '20000000-0000-4000-8000-000000000009',
  'Central campus benches', 37.8715, -122.2590, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000010',
  '20000000-0000-4000-8000-000000000010',
  'Edwards Stadium', 37.8695, -122.2628, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000011',
  'Downtown Berkeley BART plaza', 37.8702, -122.2680, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000012',
  '20000000-0000-4000-8000-000000000012',
  'Berkeley Rose Garden', 37.8863, -122.2629, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000013',
  '20000000-0000-4000-8000-000000000013',
  'Civic Center Park', 37.8691, -122.2728, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000014',
  '20000000-0000-4000-8000-000000000014',
  'Downtown Berkeley', 37.8700, -122.2685, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000015',
  '20000000-0000-4000-8000-000000000015',
  'Downtown Berkeley', 37.8703, -122.2688, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000016',
  '20000000-0000-4000-8000-000000000016',
  'Addison Street', 37.8704, -122.2684, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '10000000-0000-4000-8000-000000000017',
  '20000000-0000-4000-8000-000000000017',
  'Berkeley Marina', 37.8658, -122.3135, true, true,
  '2026-01-01T00:00:00.000Z', NULL
);
