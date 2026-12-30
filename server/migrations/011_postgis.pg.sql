-- Lane B: PostGIS geography and GiST index. Applied only on real Postgres.

CREATE EXTENSION IF NOT EXISTS postgis;

ALTER TABLE quest_instances
  ADD COLUMN geom geography(Point, 4326);

UPDATE quest_instances
SET geom = ST_SetSRID(ST_MakePoint(lng, lat), 4326)::geography;

ALTER TABLE quest_instances
  ALTER COLUMN geom SET NOT NULL;

CREATE INDEX quest_instances_geom_gix
  ON quest_instances
  USING GIST (geom);

CREATE OR REPLACE FUNCTION quest_instances_set_geom()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.geom := ST_SetSRID(ST_MakePoint(NEW.lng, NEW.lat), 4326)::geography;
  RETURN NEW;
END;
$$;

CREATE TRIGGER quest_instances_geom
BEFORE INSERT OR UPDATE OF lat, lng ON quest_instances
FOR EACH ROW
EXECUTE PROCEDURE quest_instances_set_geom();
