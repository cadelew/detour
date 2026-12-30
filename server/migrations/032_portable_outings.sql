-- Additional portable outings. Existing template/instance IDs stay unchanged.
-- No venue hours, purchase requirements, or accessibility promises.

INSERT INTO quest_templates (
  id, title, description, category, minutes, cost_cents, min_party, max_party, step_free, safety, xp
) VALUES
(
  '21000000-0000-4000-8000-000000000022',
  'Album-cover photo walk',
  'Walk a short stretch you can already reach and hunt for one scene that could be an album cover: a doorway, a tree, a slice of sky, a street corner. Take exactly one photo of that scene, then head back.',
  'creative', 60, 0, 1, 4, false,
  'Stay on public paths and crossings. Do not step into traffic, trespass, or photograph people without asking.',
  100
),
(
  '21000000-0000-4000-8000-000000000023',
  'Borrow a new view',
  'While it is daylight, go to a spot you can already reach and find a view you have not used lately. Name three things in it—near, middle, and far—then leave.',
  'outdoors', 45, 0, 1, 4, false,
  'Use a stable public spot. Do not climb, lean over edges, or stand in a road for a better angle. Turn back if the light or footing feels unsafe.',
  100
),
(
  '21000000-0000-4000-8000-000000000024',
  'Pocket picnic',
  'Pack food you already have. Sit somewhere pleasant you can already get to—a bench, a step, a patch of grass, or your own stoop. Eat slowly, notice the place, and pack out every scrap.',
  'food', 45, 0, 1, 4, false,
  'Eat only food you know is safe for you. Sit where you are allowed to be, and leave the spot as you found it.',
  100
),
(
  '21000000-0000-4000-8000-000000000025',
  'Window-seat sketch',
  'Sit with a drink you already have and sketch one page: a window, a cup, or the street outside. A cafe seat is optional and only if you can sit without buying anything; otherwise use a bench, a step, or a seat you already have.',
  'creative', 45, 0, 1, 4, false,
  'Do not block doorways or staff. Leave if you are asked to move. Sketch people only from a distance, without identifying anyone.',
  100
),
(
  '21000000-0000-4000-8000-000000000026',
  'Pocket field guide',
  'Make a five-entry field guide of the nearby area. For each entry write a name, one thing you actually observed, and add a quick photo or sketch. Stop at five.',
  'culture', 60, 0, 1, 4, false,
  'Observe from public places you can already access. Do not enter private property or pick plants to finish an entry.',
  100
),
(
  '21000000-0000-4000-8000-000000000027',
  'Same sidewalk, new rules',
  'Pick a familiar route you can already walk. Change one rule: reverse it, count every tree, or notice only one color. Finish the route. A friend is optional; going solo counts.',
  'outdoors', 45, 0, 1, 4, false,
  'Keep the route on paths you already know. Turn back if a stretch is blocked, dark, or feels unsafe.',
  100
),
(
  '21000000-0000-4000-8000-000000000028',
  'Three outdoor sits',
  'Find three places you could sit outside. Choose the one with the best light or quiet, sit for five phone-down minutes, then go.',
  'outdoors', 30, 0, 1, 4, false,
  'Sit only where you are allowed to be. Keep bags close and leave if the spot feels uncomfortable.',
  100
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO quest_instances (
  id, template_id, place, lat, lng, safe, visible, valid_from, valid_to
) VALUES
(
  '11000000-0000-4000-8000-000000000022',
  '21000000-0000-4000-8000-000000000022',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000023',
  '21000000-0000-4000-8000-000000000023',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000024',
  '21000000-0000-4000-8000-000000000024',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000025',
  '21000000-0000-4000-8000-000000000025',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000026',
  '21000000-0000-4000-8000-000000000026',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000027',
  '21000000-0000-4000-8000-000000000027',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
),
(
  '11000000-0000-4000-8000-000000000028',
  '21000000-0000-4000-8000-000000000028',
  'Anywhere', NULL, NULL, true, true,
  '2026-01-01T00:00:00.000Z', NULL
)
ON CONFLICT (id) DO NOTHING;
