-- The last time zone someone's phone sent, so a friend elsewhere sees their day, not their own.

ALTER TABLE users ADD COLUMN time_zone text CHECK (char_length(time_zone) <= 64);
