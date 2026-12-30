-- Relax PostGIS geom so portable instances can omit coordinates.
-- Must run before 031_anywhere.sql, which drops lat/lng NOT NULL.

ALTER TABLE quest_instances
  ALTER COLUMN geom DROP NOT NULL;

CREATE OR REPLACE FUNCTION quest_instances_set_geom()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.lat IS NULL OR NEW.lng IS NULL THEN
    NEW.geom := NULL;
  ELSE
    NEW.geom := ST_SetSRID(ST_MakePoint(NEW.lng, NEW.lat), 4326)::geography;
  END IF;
  RETURN NEW;
END;
$$;
