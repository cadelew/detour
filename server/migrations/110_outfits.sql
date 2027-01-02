-- Things your alien wears. One per slot, bought with coins like the coats.

ALTER TABLE users
  ADD COLUMN outfit_hat text NULL CHECK (outfit_hat IN ('beanie', 'cap', 'flower', 'crown')),
  ADD COLUMN outfit_glasses text NULL CHECK (outfit_glasses IN ('round', 'shades', 'hearts', 'stars')),
  ADD COLUMN outfit_neck text NULL CHECK (outfit_neck IN ('scarf', 'bow', 'bandana', 'medal'));

CREATE TABLE owned_items (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  item text NOT NULL,
  PRIMARY KEY (user_id, item)
);
