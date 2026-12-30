-- Portable catalog: optional coordinates, paired nullability, and anywhere instances.
-- Reuses existing template/instance tables. Legacy Berkeley rows keep their coordinates.

ALTER TABLE quest_instances
  ALTER COLUMN lat DROP NOT NULL,
  ALTER COLUMN lng DROP NOT NULL;

ALTER TABLE quest_instances
  DROP CONSTRAINT IF EXISTS quest_instances_coords_paired;

ALTER TABLE quest_instances
  ADD CONSTRAINT quest_instances_coords_paired CHECK (
    (lat IS NULL AND lng IS NULL) OR (lat IS NOT NULL AND lng IS NOT NULL)
  );

CREATE INDEX IF NOT EXISTS quest_instances_portable_visible_idx
  ON quest_instances (visible, safe, id)
  WHERE lat IS NULL AND lng IS NULL;

-- Stable portable catalog. No venue, purchase, event, or opening-hours assumptions.
-- Validity is open-ended. Place is always "Anywhere".

INSERT INTO quest_templates (
  id, title, description, category, minutes, cost_cents, min_party, max_party, step_free, safety, xp
) VALUES
(
  '21000000-0000-4000-8000-000000000001',
  'Find three shapes',
  'Stay in one spot. Find a circle, a rectangle, and a triangle—or any three different shapes—already around you. Snap a photo or jot the three shapes down.',
  'creative', 15, 0, 1, 4, true,
  'Stay where you already are. Do not climb, lean over edges, or step into traffic for a better angle.',
  50
),
(
  '21000000-0000-4000-8000-000000000002',
  'Name a color you can see',
  'Pick one color in the room, out a window, or on your clothes. Find three things that share it and name the color as specifically as you can, like bottle green or taxi yellow.',
  'creative', 15, 0, 1, 4, true,
  'Look with your eyes first. Do not handle other people''s belongings or cross a street just to inspect a color.',
  50
),
(
  '21000000-0000-4000-8000-000000000003',
  'Tiny still-life photo',
  'Gather three ordinary objects already within reach. Arrange them, take one photo, then put everything back. Phone camera is enough.',
  'creative', 30, 0, 1, 4, true,
  'Use objects you are allowed to move. Keep walkways clear and put items back when you finish.',
  100
),
(
  '21000000-0000-4000-8000-000000000004',
  'Name the sky',
  'Look up or out a window for one minute. Describe the sky in a short phrase: bright, flat, streaky, or whatever you actually see. A photo is optional.',
  'outdoors', 15, 0, 1, 4, true,
  'Stay in a safe spot. Do not step into a road, onto a ledge, or into water to get a view.',
  50
),
(
  '21000000-0000-4000-8000-000000000005',
  'Three textures nearby',
  'Find three different textures you can see from where you are: rough, smooth, fuzzy, glossy, or anything else. Name each one. Touch only what is yours or clearly public and clean.',
  'outdoors', 15, 0, 1, 4, true,
  'Do not touch plants, animals, hot surfaces, or other people''s things. Stay on a stable surface.',
  50
),
(
  '21000000-0000-4000-8000-000000000006',
  'Short loop from here',
  'Walk a short loop that starts and ends where you already are—around a room, a hallway, a yard, or a block if that is already available. Notice one thing you usually ignore.',
  'outdoors', 30, 0, 1, 4, true,
  'Choose a route that matches your footing. Turn back if the ground is blocked, icy, or feels unsafe.',
  100
),
(
  '21000000-0000-4000-8000-000000000007',
  'Read one nearby line',
  'Find one line of text already near you: a book spine, a sign, a label, or a poster. Read it slowly and keep the line that sticks.',
  'culture', 15, 0, 1, 4, true,
  'Read only what is already visible. Do not open private mail, devices, or closed rooms.',
  50
),
(
  '21000000-0000-4000-8000-000000000008',
  'One surprising fact',
  'Pick an object, word, or view already in front of you. Learn or recall one fact about it, then say the fact in a single sentence.',
  'culture', 20, 0, 1, 4, true,
  'Stay put or use a device you already have. Do not wander into restricted areas looking for a subject.',
  50
),
(
  '21000000-0000-4000-8000-000000000009',
  'Pattern hunt',
  'Look for a repeating pattern: tiles, windows, stitches, leaves, or sounds. Count how many times it repeats in one view and describe the pattern in a sentence.',
  'culture', 30, 0, 1, 4, true,
  'Observe from a safe standing or sitting spot. Do not block doors or walkways while you count.',
  100
),
(
  '21000000-0000-4000-8000-000000000010',
  'Taste-test two foods',
  'Pick two foods you already have. Taste each one slowly and notice which is sweeter, crunchier, warmer, or more surprising. No shopping required.',
  'food', 15, 0, 1, 4, true,
  'Eat only food you know is safe for you. Stop if something tastes off.',
  50
),
(
  '21000000-0000-4000-8000-000000000011',
  'Three flavors in a bite',
  'Take one bite or sip of something already on hand. Name three flavors or sensations, even if they are simple, like salt, warmth, and crunch.',
  'food', 15, 0, 1, 4, true,
  'Use food or drink you already trust. Sit down if that helps you pay attention.',
  50
),
(
  '21000000-0000-4000-8000-000000000012',
  'Leftover tasting plate',
  'Make a tiny plate from two or three foods already in the kitchen. Taste them in a new order and pick a favorite. Put leftovers away when you finish.',
  'food', 30, 0, 1, 4, true,
  'Use clean dishes and food that is still good. Wash or put away what you used.',
  100
),
(
  '21000000-0000-4000-8000-000000000013',
  'Specific compliment',
  'Tell someone—or write to someone—one specific compliment about something they did, made, or noticed. Keep it short and true.',
  'social', 15, 0, 1, 4, true,
  'Reach out only if it feels welcome. Do not share private details about anyone else.',
  50
),
(
  '21000000-0000-4000-8000-000000000014',
  'One curious question',
  'Ask someone one curious, easy question, in person or in a message: what they are listening to, cooking, or looking forward to. Listen to the answer.',
  'social', 20, 0, 1, 4, true,
  'Ask only people you already know or who are clearly open to a brief chat. Leave if the moment feels awkward.',
  50
),
(
  '21000000-0000-4000-8000-000000000015',
  'Two-sentence note',
  'Write a two-sentence note to yourself or someone else about a small good thing from today. Keep it on paper or in a notes app.',
  'social', 15, 0, 1, 4, true,
  'Write privately if you prefer. Do not post other people''s names or photos without asking.',
  50
),
(
  '21000000-0000-4000-8000-000000000016',
  'Ten easy sit-to-stands',
  'Sit in a sturdy chair, stand up, and sit back down ten times at an easy pace. Use your hands on the seat if you want. Rest whenever you need.',
  'sports', 15, 0, 1, 4, true,
  'Use a stable chair on a flat floor. Stop if you feel pain, dizziness, or shortness of breath.',
  50
),
(
  '21000000-0000-4000-8000-000000000017',
  'Easy stretch sequence',
  'Stand or sit tall. Roll your shoulders, reach both arms up, then gently turn side to side. Repeat the sequence twice without forcing any stretch.',
  'sports', 15, 0, 1, 4, true,
  'Move only as far as feels comfortable. Hold a wall or chair if you need balance.',
  50
),
(
  '21000000-0000-4000-8000-000000000018',
  'Indoor march',
  'March in place or pace a room for a few minutes, swinging your arms. Keep a pace where you could still talk. Finish with three slow breaths.',
  'sports', 30, 0, 1, 4, true,
  'Clear a small space first. Stop if you feel pain, dizziness, or shortness of breath.',
  100
),
(
  '21000000-0000-4000-8000-000000000019',
  'Draw a map of your day',
  'On paper or a notes app, sketch a simple map of where your day has already gone: rooms, streets, or stops. Label three spots with one word each.',
  'creative', 45, 0, 1, 4, true,
  'Work from memory or from where you already are. Do not retrace a route just to fill the map.',
  100
),
(
  '21000000-0000-4000-8000-000000000020',
  'Mobility circuit',
  'Do three easy rounds: ten shoulder rolls, ten sit-to-stands or chair squats, and a 30-second march. Rest between rounds. Keep every move comfortable.',
  'sports', 45, 0, 1, 4, true,
  'Use a stable chair and a clear floor. Stop if you feel pain, dizziness, or shortness of breath.',
  100
),
(
  '21000000-0000-4000-8000-000000000021',
  'Hour of noticing',
  'Set a gentle hour for looking closely at wherever you already are. Take three photos or notes: one small detail, one wide view, and one thing that moved.',
  'outdoors', 60, 0, 1, 4, true,
  'Stay in places you can already access safely. Do not trespass, climb, or follow strangers for a photo.',
  100
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO quest_instances (
  id, template_id, place, lat, lng, safe, visible, valid_from, valid_to
) VALUES
(
  '11000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000002',
  '21000000-0000-4000-8000-000000000002',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000003',
  '21000000-0000-4000-8000-000000000003',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000004',
  '21000000-0000-4000-8000-000000000004',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000005',
  '21000000-0000-4000-8000-000000000005',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000006',
  '21000000-0000-4000-8000-000000000006',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000007',
  '21000000-0000-4000-8000-000000000007',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000008',
  '21000000-0000-4000-8000-000000000008',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000009',
  '21000000-0000-4000-8000-000000000009',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000010',
  '21000000-0000-4000-8000-000000000010',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000011',
  '21000000-0000-4000-8000-000000000011',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000012',
  '21000000-0000-4000-8000-000000000012',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000013',
  '21000000-0000-4000-8000-000000000013',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000014',
  '21000000-0000-4000-8000-000000000014',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000015',
  '21000000-0000-4000-8000-000000000015',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000016',
  '21000000-0000-4000-8000-000000000016',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000017',
  '21000000-0000-4000-8000-000000000017',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000018',
  '21000000-0000-4000-8000-000000000018',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000019',
  '21000000-0000-4000-8000-000000000019',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000020',
  '21000000-0000-4000-8000-000000000020',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000021',
  '21000000-0000-4000-8000-000000000021',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
)
ON CONFLICT (id) DO NOTHING;
