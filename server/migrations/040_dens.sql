-- Shared crew dens: opt-in lore photos, canon votes, energy, and room-locked quests.
-- Lore, photos and votes cascade with their crew, author or memory. Energy is crew-owned:
-- it keeps an opaque completion id so taking a photo down and re-sharing never pays twice.

CREATE TABLE den_lore (
  id uuid PRIMARY KEY,
  crew_id uuid NOT NULL REFERENCES crews (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  completion_id uuid NOT NULL REFERENCES quest_completions (id) ON DELETE CASCADE,
  title text NOT NULL,
  category text NOT NULL,
  caption text NOT NULL CHECK (char_length(caption) BETWEEN 1 AND 70),
  created_at timestamptz NOT NULL,
  canon_at timestamptz NULL,
  UNIQUE (crew_id, completion_id)
);

CREATE INDEX den_lore_crew_created_idx ON den_lore (crew_id, created_at DESC, id DESC);

-- Separate table so listing a den never reads image bytes.
CREATE TABLE den_photos (
  lore_id uuid PRIMARY KEY REFERENCES den_lore (id) ON DELETE CASCADE,
  jpeg_base64 text NOT NULL CHECK (char_length(jpeg_base64) BETWEEN 1 AND 1600000)
);

CREATE TABLE den_votes (
  lore_id uuid NOT NULL REFERENCES den_lore (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL,
  PRIMARY KEY (lore_id, user_id)
);

CREATE TABLE den_energy (
  crew_id uuid NOT NULL REFERENCES crews (id) ON DELETE CASCADE,
  completion_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('share', 'canon')),
  points integer NOT NULL CHECK (points > 0),
  created_at timestamptz NOT NULL,
  PRIMARY KEY (crew_id, completion_id, kind)
);

ALTER TABLE quest_instances
  ADD COLUMN den_room text NULL CHECK (den_room IN ('kitchen'));

INSERT INTO quest_templates (
  id, title, description, category, minutes, cost_cents, min_party, max_party, step_free, safety, xp
) VALUES
(
  '22000000-0000-4000-8000-000000000001',
  'All-beige dinner',
  'Make a plate using only beige food you already have. Bread, pasta, crackers, the mystery thing in the freezer. Present it like a fancy restaurant and give it a pretentious name.',
  'food', 45, 0, 1, 8, true,
  'Eat only food you know is safe for you and everyone at the table. Cook meat, eggs and leftovers all the way through.',
  100
),
(
  '22000000-0000-4000-8000-000000000002',
  'Snack draft',
  'Everyone brings one snack from home and pitches it in thirty seconds. Take turns drafting. Whoever ends up with the worst lineup has to defend it.',
  'food', 30, 0, 1, 8, true,
  'Ask about allergies before anyone opens anything.',
  100
),
(
  '22000000-0000-4000-8000-000000000003',
  'Sandwich with a backstory',
  'Build a sandwich from what is already in the kitchen. Name it after someone you know and explain exactly why it is them.',
  'food', 30, 0, 1, 8, true,
  'Eat only food you know is safe for you. Keep the backstory kind.',
  100
);

INSERT INTO quest_instances (
  id, template_id, place, lat, lng, safe, visible, valid_from, valid_to, den_room
) VALUES
('12000000-0000-4000-8000-000000000001', '22000000-0000-4000-8000-000000000001', 'Anywhere', NULL, NULL, true, true, '2026-01-01T00:00:00.000Z', NULL, 'kitchen'),
('12000000-0000-4000-8000-000000000002', '22000000-0000-4000-8000-000000000002', 'Anywhere', NULL, NULL, true, true, '2026-01-01T00:00:00.000Z', NULL, 'kitchen'),
('12000000-0000-4000-8000-000000000003', '22000000-0000-4000-8000-000000000003', 'Anywhere', NULL, NULL, true, true, '2026-01-01T00:00:00.000Z', NULL, 'kitchen');
