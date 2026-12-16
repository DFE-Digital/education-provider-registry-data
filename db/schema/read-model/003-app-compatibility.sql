-- Add the headteacher identifier expected by the app to an older establishment aggregate table.
ALTER TABLE core.establishment_aggregate ADD COLUMN IF NOT EXISTS headteacher_identifier text;
