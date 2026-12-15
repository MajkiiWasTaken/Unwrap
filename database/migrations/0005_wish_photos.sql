ALTER TABLE wishes ADD COLUMN photo BYTEA CHECK (octet_length(photo) <= 2000000);
ALTER TABLE wishes DROP COLUMN priority;
