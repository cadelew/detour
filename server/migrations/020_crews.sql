-- Crew membership, invites, availability grants, plans, votes, RSVP, reports, blocks.
-- User FKs cascade so account deletion removes owned crews and memberships.

CREATE TABLE crews (
  id uuid PRIMARY KEY,
  name text NOT NULL,
  owner_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL,
  CONSTRAINT crews_name_len CHECK (char_length(name) BETWEEN 1 AND 48)
);

CREATE TABLE crew_members (
  crew_id uuid NOT NULL REFERENCES crews(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  joined_at timestamptz NOT NULL,
  PRIMARY KEY (crew_id, user_id)
);

CREATE INDEX crew_members_user_id_idx ON crew_members (user_id);

CREATE TABLE crew_invites (
  id uuid PRIMARY KEY,
  crew_id uuid NOT NULL REFERENCES crews(id) ON DELETE CASCADE,
  token_digest text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  consumed_at timestamptz,
  consumed_by uuid REFERENCES users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL
);

CREATE INDEX crew_invites_crew_id_idx ON crew_invites (crew_id);

CREATE TABLE availability_grants (
  crew_id uuid NOT NULL REFERENCES crews(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  updated_at timestamptz NOT NULL,
  PRIMARY KEY (crew_id, user_id)
);

CREATE TABLE availability_intervals (
  crew_id uuid NOT NULL,
  user_id uuid NOT NULL,
  start_at timestamptz NOT NULL,
  end_at timestamptz NOT NULL,
  PRIMARY KEY (crew_id, user_id, start_at, end_at),
  FOREIGN KEY (crew_id, user_id) REFERENCES availability_grants (crew_id, user_id) ON DELETE CASCADE,
  CONSTRAINT availability_intervals_positive CHECK (end_at > start_at)
);

CREATE TABLE plans (
  id uuid PRIMARY KEY,
  crew_id uuid NOT NULL REFERENCES crews(id) ON DELETE CASCADE,
  start_at timestamptz NOT NULL,
  end_at timestamptz NOT NULL,
  state text NOT NULL,
  selected_option_id uuid,
  created_at timestamptz NOT NULL,
  CONSTRAINT plans_state CHECK (state IN ('poll', 'confirmed')),
  CONSTRAINT plans_positive CHECK (end_at > start_at)
);

CREATE INDEX plans_crew_start_idx ON plans (crew_id, start_at, id);

CREATE TABLE plan_options (
  id uuid PRIMARY KEY,
  plan_id uuid NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
  label text NOT NULL,
  position int NOT NULL,
  CONSTRAINT plan_options_label_len CHECK (char_length(label) BETWEEN 1 AND 100),
  UNIQUE (plan_id, position)
);

CREATE TABLE plan_votes (
  plan_id uuid NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  option_id uuid NOT NULL REFERENCES plan_options(id) ON DELETE CASCADE,
  PRIMARY KEY (plan_id, user_id)
);

CREATE TABLE plan_rsvps (
  plan_id uuid NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status text NOT NULL,
  PRIMARY KEY (plan_id, user_id),
  CONSTRAINT plan_rsvps_status CHECK (status IN ('going', 'declined'))
);

CREATE TABLE reports (
  id uuid PRIMARY KEY,
  reporter_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  target_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason text NOT NULL,
  created_at timestamptz NOT NULL,
  CONSTRAINT reports_reason_len CHECK (char_length(reason) BETWEEN 1 AND 500),
  CONSTRAINT reports_not_self CHECK (reporter_id <> target_id)
);

CREATE TABLE blocks (
  blocker_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  target_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL,
  PRIMARY KEY (blocker_id, target_id),
  CONSTRAINT blocks_not_self CHECK (blocker_id <> target_id)
);

CREATE INDEX blocks_target_id_idx ON blocks (target_id);

CREATE TABLE crew_rate_limits (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  bucket text NOT NULL,
  window_start timestamptz NOT NULL,
  hit_count int NOT NULL,
  PRIMARY KEY (user_id, bucket)
);
