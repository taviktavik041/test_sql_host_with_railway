-- =====================================================================
-- 00_reset_database.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Reset the practice database when EXPLICITLY requested.
--           This script DROPS the entire project schema and recreates
--           an empty database, so that 01_schema.sql can be run again.
--
-- !!! WARNING !! -------------------------------------------------------
--   THIS SCRIPT PERMANENTLY DELETES EVERY TABLE AND EVERY ROW IN THE
--   DATABASE a02_campus_shuttle (routes, shuttles, trips,
--   reservations and trip_lookup_cache).
--
--   * Never run this script automatically.
--   * Never run it on a production database.
--   * Run it ONLY when you intentionally want to start over.
--   * After running it you MUST run, in order:
--       01_schema.sql -> 02_seed_data.sql -> 03_generate_sample_data.sql
--     (and then 04 .. 14 as needed).
--
-- MySQL: 8.4 compatible (uses SET FOREIGN_KEY_CHECKS for safe drops).
-- Author : AOV CHEASIN and team (A02)
-- =====================================================================

-- ---------------------------------------------------------------------
-- STEP 1 (safety): show what is about to be deleted.
-- Run this first and read the output before continuing.
-- ---------------------------------------------------------------------
SELECT 'WARNING: the next statement DROPS database a02_campus_shuttle' AS notice;

SELECT table_name        AS table_to_be_dropped,
       table_rows        AS approximate_rows,
       table_schema      AS database_name
FROM information_schema.tables
WHERE table_schema = 'a02_campus_shuttle'
ORDER BY table_name;

-- ---------------------------------------------------------------------
-- STEP 2 (destructive): drop and recreate the project schema.
-- FK checks are disabled first so that table-drop order never matters.
-- ---------------------------------------------------------------------
SET FOREIGN_KEY_CHECKS = 0;

DROP DATABASE IF EXISTS a02_campus_shuttle;

CREATE DATABASE a02_campus_shuttle
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;

SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- STEP 3 (verify): confirm the database now exists and is empty.
-- Expected: one row for the database, zero rows for tables.
-- ---------------------------------------------------------------------
SELECT schema_name,
       default_character_set_name,
       default_collation_name
FROM information_schema.schemata
WHERE schema_name = 'a02_campus_shuttle';

SELECT COUNT(*) AS tables_in_fresh_schema
FROM information_schema.tables
WHERE table_schema = 'a02_campus_shuttle';
-- Expected: tables_in_fresh_schema = 0

SELECT 'RESET COMPLETE. Next run: database/01_schema.sql' AS next_step;
