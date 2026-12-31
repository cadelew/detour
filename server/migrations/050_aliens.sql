-- The alien each person shows around Earth. Crewmates see it, so it lives on the account.

ALTER TABLE users
  ADD COLUMN alien_kind text NULL CHECK (alien_kind IN ('sunny', 'oneEye', 'noodle')),
  ADD COLUMN alien_coat text NULL CHECK (alien_coat IN ('original', 'moss', 'bubblegum', 'grape', 'mint')),
  ADD COLUMN alien_name text NULL CHECK (char_length(alien_name) BETWEEN 1 AND 200),
  ADD CONSTRAINT users_alien_whole CHECK (
    (alien_kind IS NULL) = (alien_coat IS NULL) AND (alien_kind IS NULL) = (alien_name IS NULL)
  );
