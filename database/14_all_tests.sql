-- =====================================================================
-- 14_all_tests.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : The documented TEST EXECUTION SEQUENCE for beginners.
--           This file contains NO destructive operations (no DROP,
--           no reset, no DELETE of business data) - it is safe to run
--           at any time on a fully built project.
--
-- =====================================================================
-- THE CANONICAL RUN ORDER (run once, in this order, from scratch)
-- =====================================================================
--
--   #  File                           What it does
--   -- ------------------------------ ----------------------------------
--    1 database/00_reset_database.sql  (OPTIONAL) wipes everything.
--                                       Run ONLY when you intentionally
--                                       want to start over.
--    2 database/01_schema.sql          Creates database + 5 tables.
--    3 database/02_seed_data.sql       Inserts the 10 sample trips and
--                                       their reservations.
--    4 database/03_generate_sample_data.sql  Adds ~2,000 trips and
--                                       ~4,000 matching reservations.
--    5 database/04_constraints_indexes.sql    Verifies constraints,
--                                       adds the cross-table triggers
--                                       and secondary indexes.
--    6 database/05_reservation_procedure.sql  Creates sp_reserve_seat
--                                       (+ smoke tests that undo
--                                       themselves).
--    7 database/06_transaction_tests.sql      TESTS 1-4 (see the data
--                                       change note below).
--    8 database/07_reporting_account.sql      Creates the read-only
--                                       shuttle_reporter account.
--    9 database/08_report_query.sql           Three report queries.
--   10 database/09_explain_index_test.sql     EXPLAIN before/after
--                                       creating idx_trips_departure_time.
--   11 database/10_distribution_test.sql      R1/R2 simulation
--                                       (writes to log tables only).
--   12 database/11_cache_aside.sql            Cache-Aside demo
--                                       (writes to trip_lookup_cache).
--   13 database/12_backup_restore.sql         Verification of the
--                                       mysqldump backup (PART A shell
--                                       commands are documented in it).
--   14 database/13_verification.sql           PASS/FAIL of everything.
--   15 this file                             Smoke summary.
--
-- =====================================================================
-- WHICH TESTS CHANGE DATA - AND HOW TO RESTORE
-- =====================================================================
--   02_seed_data.sql      REPLACES all seed data (its cleanup block
--                         deletes then re-inserts). Re-run it to get
--                         the original sample state back.
--   03_generate_sample_data.sql
--                         Adds the generated rows. Re-run it any time
--                         - it deletes only generated rows first.
--   05_reservation_procedure.sql
--                         Its two smoke tests UNDO themselves.
--   06_transaction_tests.sql
--                         TEST 1 books a seat, TEST 4 opens a manual
--                         transaction. The script's SECTION 9 restores
--                         trip 1001 to the seed state when it ends.
--   07_reporting_account.sql
--                         Creates SQL accounts (no business data).
--   09_explain_index_test.sql
--                         Creates idx_trips_departure_time (schema
--                         object, no data change).
--   10_distribution_test.sql
--                         Writes only to sim_endpoints / sim_read_log.
--   11_cache_aside.sql
--                         Writes only to trip_lookup_cache (and
--                         temporarily renames a route, then restores
--                         it).
--   12_backup_restore.sql Read-only on the live data; the shell
--                         commands create backup_core_tables.sql and
--                         the separate a02_restore schema.
--
--   TO RESTORE THE INITIAL SAMPLE STATE after any experiment:
--       1) Run 00_reset_database.sql      (this IS destructive - only
--                                          when you really want a
--                                          fresh start)
--       2) Run 01_schema.sql
--       3) Run 02_seed_data.sql
--       4) Run 03_generate_sample_data.sql
--       5) Run 04 .. 13 again as needed
--   Without the full reset, re-running 02 + 03 is enough to restore
--   the data (02 rebuilds the seed, 03 rebuilds the generated rows).
--
-- =====================================================================
-- MySQL CLI:
--   cd <project folder>
--   mysql -u root -p < database/01_schema.sql
--   (repeat for each file, in the order above)
--
-- MySQL Workbench:
--   open each file in order and click the lightning-bolt "Execute"
--   button (Session > Execute All is fine too, file by file).
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- SMOKE SUMMARY - quick, read-only confirmation that everything is in
-- place. (Full PASS/FAIL detail is in 13_verification.sql.)
-- =====================================================================
SELECT '================ 14 : FINAL SMOKE SUMMARY ================' AS section;

SELECT '1. core row counts' AS step;
SELECT (SELECT COUNT(*) FROM routes)       AS routes,
       (SELECT COUNT(*) FROM shuttles)     AS shuttles,
       (SELECT COUNT(*) FROM trips)        AS trips,
       (SELECT COUNT(*) FROM reservations) AS reservations,
       (SELECT COUNT(*) FROM trip_lookup_cache) AS cache_rows;

SELECT '2. objects (procedure, triggers, index, account)' AS step;

SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE routine_schema = 'a02_campus_shuttle'
           AND routine_name = 'sp_reserve_seat')           AS procedures,
       (SELECT COUNT(*) FROM information_schema.TRIGGERS
         WHERE trigger_schema = 'a02_campus_shuttle')      AS triggers,
       (SELECT COUNT(*) FROM information_schema.STATISTICS
         WHERE table_schema = 'a02_campus_shuttle'
           AND table_name = 'trips'
           AND index_name = 'idx_trips_departure_time')    AS departure_index,
       (SELECT COUNT(*) FROM mysql.user
         WHERE user = 'shuttle_reporter')                  AS reporter_accounts;
-- Expected: 1 procedure, 4 triggers, 1 index, 2 reporter accounts
-- (localhost + 127.0.0.1).
-- NOTE: reading mysql.user needs an admin account; if you are not
-- admin, run: SHOW GRANTS FOR 'shuttle_reporter'@'localhost';

SELECT '3. seat consistency (0 = perfect)' AS step;

SELECT COUNT(*) AS inconsistent_trips
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN (
    SELECT trip_id, COUNT(*) AS c
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id
) rc ON rc.trip_id = t.trip_id
WHERE t.remaining_seats <> s.total_capacity - IFNULL(rc.c, 0);
-- Expected: 0

SELECT '4. business example still true (trip 1001, seat 3 free)' AS step;

SELECT t.remaining_seats,
       (SELECT COUNT(*) FROM reservations
         WHERE trip_id = 1001 AND seat_number = 3
           AND reservation_status = 'CONFIRMED') AS seat_3_confirmed
FROM trips t
WHERE t.trip_id = 1001;
-- Expected: remaining_seats = 10, seat_3_confirmed = 0
-- (after 06_transaction_tests.sql finished and restored the state)

SELECT '5. distribution + cache evidence present' AS step;

SELECT (SELECT COUNT(*) FROM sim_read_log)           AS distribution_log_rows,
       (SELECT COUNT(*) FROM sim_read_log
         WHERE op_type = 'READ')                     AS logged_reads,
       (SELECT COUNT(*) FROM trip_lookup_cache)      AS cache_rows;
-- Expected: distribution_log_rows = 14 (6 + 6 reads + 2 writes),
--           logged_reads = 12 (exactly six per round),
--           cache_rows = 1 (trip 1001 refreshed by 11).

SELECT '================ SEQUENCE COMPLETE ================' AS section;
SELECT 'If section 13 printed ALL CHECKS PASSED, the project is ready.' AS result;
SELECT 'Evidence files: save the outputs of 06, 09, 10, 11, 13 (see docs/EXPECTED_RESULTS.md).' AS next_action;
