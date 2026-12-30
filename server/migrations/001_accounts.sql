-- Lane A: local personas, profiles, and bearer sessions.
-- Feature tables owned by B/C reference users(id) ON DELETE CASCADE.

CREATE TABLE users (
  id uuid PRIMARY KEY,
  persona text NOT NULL UNIQUE,
  handle text UNIQUE,
  interests jsonb,
  origin text,
  minutes integer,
  budget_cents integer,
  radius_m integer,
  step_free boolean,
  created_at timestamptz NOT NULL,
  CONSTRAINT users_persona CHECK (persona IN ('alex', 'sam', 'jo')),
  CONSTRAINT users_handle_format CHECK (
    handle IS NULL OR handle ~ '^[a-z0-9_]{3,20}$'
  )
);

CREATE TABLE auth_tokens (
  digest text PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL
);

CREATE INDEX auth_tokens_user_id_idx ON auth_tokens (user_id);
CREATE INDEX auth_tokens_expires_at_idx ON auth_tokens (expires_at);
