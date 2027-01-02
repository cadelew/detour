-- Friendships and Detour Pro status.

-- One row per pair, smaller id first, so A->B and B->A are the same row even in a race.
CREATE TABLE friendships (
  user_a uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  requester_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  accepted_at timestamptz,
  created_at timestamptz NOT NULL,
  PRIMARY KEY (user_a, user_b),
  CONSTRAINT friendships_ordered CHECK (user_a < user_b),
  CONSTRAINT friendships_requester CHECK (requester_id IN (user_a, user_b))
);

CREATE INDEX friendships_user_b_idx ON friendships (user_b);
CREATE INDEX friendships_pending_idx ON friendships (requester_id) WHERE accepted_at IS NULL;

-- Pro while active_until is in the future. Null is not Pro; lifetime is stored as a far date.
CREATE TABLE pro_status (
  user_id uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  active_until timestamptz,
  checked_at timestamptz NOT NULL
);
