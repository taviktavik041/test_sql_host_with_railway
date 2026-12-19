-- =====================================================================
-- 12_backup_restore.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Document and verify a full backup / restore cycle for the
--           core business tables.
--
-- THE FILE IS IN TWO PARTS:
--   PART A - mysqldump / mysql SHELL COMMANDS (comments only, because
--            mysqldump is a command-line program, not SQL). Copy them
--            into your terminal exactly as written.
--   PART B - SQL verification that compares the live database with
--            the restored schema a02_restore (executable).
--
-- KEY FACTS FOR BEGINNERS
--   * mysqldump writes SQL text (CREATE TABLE + INSERTs) to a file.
--   * The dump of specific tables does NOT contain CREATE DATABASE,
--     so you must create the empty restore schema FIRST, then feed
--     the file INTO that schema.
--   * We back up the four core business tables only:
--       routes, shuttles, trips, reservations
--     trip_lookup_cache is intentionally excluded - a cache is a
--     disposable copy and can always be rebuilt by 11_cache_aside.sql.
--
-- Run AFTER  : 11_cache_aside.sql (any time after the data exists)
-- Run BEFORE : 13_verification.sql
-- MySQL      : 8.4 compatible (mysqldump ships with MySQL 8.4)
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- PART A - BACKUP AND RESTORE COMMANDS (run in a TERMINAL, not here)
-- =====================================================================
SELECT '================ PART A : shell commands (see comments) ================' AS step;

-- ---------------------------------------------------------------------
-- A1. CREATE THE BACKUP FILE (from the folder where mysqldump lives,
--     or make sure MySQL bin folder is on your PATH):
--
--     mysqldump -u root -p a02_campus_shuttle \
--         routes shuttles trips reservations \
--         > backup_core_tables.sql
--
--     Notes:
--     * -u root -p asks for the password interactively (safer than
--       typing it in the command).
--     * Listing the four tables keeps the backup focused on business
--       data (cache rows are left out on purpose).
--     * Do NOT add --databases here: without it the file contains no
--       USE / CREATE DATABASE statements, which is exactly what we
--       need to restore into a DIFFERENT schema.
--     * Windows (cmd): replace the line continuation '\' with '^'.
--
-- A2. CREATE THE EMPTY RESTORE SCHEMA:
--
--     mysql -u root -p -e "CREATE DATABASE a02_restore
--         DEFAULT CHARACTER SET utf8mb4;"
--
-- A3. RESTORE THE BACKUP INTO IT:
--
--     mysql -u root -p a02_restore < backup_core_tables.sql
--
--     The dump file disables foreign-key checks in its header, so
--     table order inside the file never breaks the restore.
--
-- A4. OPTIONAL: back up EVERYTHING (including schema and cache):
--
--     mysqldump -u root -p --databases a02_campus_shuttle \
--         > backup_full_database.sql
--     mysql -u root -p < backup_full_database.sql
--     (this variant DOES create/ select the database itself)
-- ---------------------------------------------------------------------
SELECT 'Run the A1-A3 shell commands first, then run PART B below.' AS instruction;

-- =====================================================================
-- PART B - VERIFY THE RESTORE (executable SQL)
-- If a02_restore does not exist yet, the script prints a SKIP message
-- instead of failing - then run PART A and come back.
-- =====================================================================
SELECT '================ PART B : verify the restored schema ================' AS step;

SET @restore_exists = (
    SELECT COUNT(*)
    FROM information_schema.schemata
    WHERE schema_name = 'a02_restore'
);

SET @verify_sql = IF(@restore_exists = 0,
'SELECT ''SKIP: database a02_restore not found'' AS status,
        ''Run PART A (mysqldump + CREATE DATABASE + restore) first.'' AS action,
        ''Then re-run this file to compare row counts.'' AS next_step',

-- Otherwise: compare row counts of all four core tables and check one
-- known reservation record inside the restored schema.
'SELECT ''row count comparison'' AS check_type,
        ''routes'' AS table_name,
        (SELECT COUNT(*) FROM a02_campus_shuttle.routes) AS source_rows,
        (SELECT COUNT(*) FROM a02_restore.routes) AS restored_rows,
        CASE WHEN (SELECT COUNT(*) FROM a02_campus_shuttle.routes)
                  = (SELECT COUNT(*) FROM a02_restore.routes)
             THEN ''PASS'' ELSE ''FAIL'' END AS status
 UNION ALL
 SELECT ''row count comparison'', ''shuttles'',
        (SELECT COUNT(*) FROM a02_campus_shuttle.shuttles),
        (SELECT COUNT(*) FROM a02_restore.shuttles),
        CASE WHEN (SELECT COUNT(*) FROM a02_campus_shuttle.shuttles)
                  = (SELECT COUNT(*) FROM a02_restore.shuttles)
             THEN ''PASS'' ELSE ''FAIL'' END
 UNION ALL
 SELECT ''row count comparison'', ''trips'',
        (SELECT COUNT(*) FROM a02_campus_shuttle.trips),
        (SELECT COUNT(*) FROM a02_restore.trips),
        CASE WHEN (SELECT COUNT(*) FROM a02_campus_shuttle.trips)
                  = (SELECT COUNT(*) FROM a02_restore.trips)
             THEN ''PASS'' ELSE ''FAIL'' END
 UNION ALL
 SELECT ''row count comparison'', ''reservations'',
        (SELECT COUNT(*) FROM a02_campus_shuttle.reservations),
        (SELECT COUNT(*) FROM a02_restore.reservations),
        CASE WHEN (SELECT COUNT(*) FROM a02_campus_shuttle.reservations)
                  = (SELECT COUNT(*) FROM a02_restore.reservations)
             THEN ''PASS'' ELSE ''FAIL'' END'
);

PREPARE verify_stmt FROM @verify_sql;
EXECUTE verify_stmt;
DEALLOCATE PREPARE verify_stmt;

-- Known-record check inside the restored schema (only if it exists).
SET @known_sql = IF(@restore_exists = 0,
'SELECT ''SKIP: a02_restore does not exist yet'' AS status',
'SELECT ''known reservation in a02_restore'' AS check_type,
        r.trip_id, r.passenger_name, r.seat_number, r.reservation_status,
        CASE WHEN r.passenger_name = ''Sokha'' AND r.seat_number = 1
                  AND r.reservation_status = ''CONFIRMED''
             THEN ''PASS'' ELSE ''FAIL'' END AS status
 FROM a02_restore.reservations r
 WHERE r.trip_id = 1001 AND r.seat_number = 1'
);

PREPARE known_stmt FROM @known_sql;
EXECUTE known_stmt;
DEALLOCATE PREPARE known_stmt;

-- Extra proof: the restored schema has its own independent copies of
-- the tables (restoring must never touch the live database).
SELECT 'tables inside a02_restore' AS check_type,
       table_name,
       'exists in restore schema' AS note
FROM information_schema.tables
WHERE table_schema = 'a02_restore'
ORDER BY table_name;
-- If a02_restore does not exist yet this returns 0 rows.

SELECT 'Next run: database/13_verification.sql' AS next_step;
