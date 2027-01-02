-- Coins are pocket money for your alien. They come from detours and are never sold.

CREATE TABLE coin_ledger (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  amount integer NOT NULL,
  reason text NOT NULL CHECK (reason IN ('quest', 'purchase')),
  day date NOT NULL,
  created_at timestamptz NOT NULL
);

CREATE INDEX coin_ledger_user_day_idx ON coin_ledger (user_id, day);

CREATE TABLE owned_coats (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  coat text NOT NULL,
  PRIMARY KEY (user_id, coat)
);

-- Whoever already has an alien keeps the coat it is wearing.
INSERT INTO owned_coats (user_id, coat)
SELECT id, alien_coat FROM users WHERE alien_coat IS NOT NULL;

-- Longer detours are worth more.
UPDATE quest_templates SET xp = CASE
  WHEN minutes <= 15 THEN 25
  WHEN minutes <= 30 THEN 50
  WHEN minutes <= 60 THEN 100
  ELSE 180
END;
