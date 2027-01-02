-- One row per day that keeps a streak: a detour, or a freeze that covered a miss.

CREATE TABLE streak_days (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  day date NOT NULL,
  kind text NOT NULL CHECK (kind IN ('quest', 'freeze')),
  PRIMARY KEY (user_id, day)
);

ALTER TABLE users ADD COLUMN streak_freezes integer NOT NULL DEFAULT 1 CHECK (streak_freezes >= 0);

INSERT INTO streak_days (user_id, day, kind)
SELECT DISTINCT user_id, (completed_at AT TIME ZONE 'UTC')::date, 'quest' FROM quest_completions;

ALTER TABLE coin_ledger DROP CONSTRAINT coin_ledger_reason_check;
ALTER TABLE coin_ledger ADD CONSTRAINT coin_ledger_reason_check
  CHECK (reason IN ('quest', 'purchase', 'streak'));
