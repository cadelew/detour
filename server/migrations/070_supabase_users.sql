-- Real accounts use the Supabase Auth user id as users.id and have no persona.
ALTER TABLE users ALTER COLUMN persona DROP NOT NULL;
ALTER TABLE users ADD COLUMN adult_affirmed_at timestamptz NULL;
