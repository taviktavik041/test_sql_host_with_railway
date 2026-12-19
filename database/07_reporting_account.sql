-- =====================================================================
-- 07_reporting_account.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Create a RESTRICTED, READ-ONLY database account for report
--           readers, and demonstrate that it can SELECT but cannot
--           INSERT / UPDATE / DELETE.
--
-- CREDENTIALS - PLACEHOLDER ONLY
--   User     : shuttle_reporter
--   Password : ChangeMe_Report_2026!
--   This password is a PLACEHOLDER for coursework. It is not a real
--   secret, it is committed here on purpose for the class demo.
--   NEVER put a real production password in any SQL file or in GitHub.
--
-- HOW TO RUN THIS FILE
--   PART A (create + grant)  : run as an ADMIN (e.g. root).
--   PART B (read-only demo)  : run as 'shuttle_reporter' AFTER
--                              reconnecting - see instructions below.
--   PART C (fallback)        : instructor/admin alternative for hosts
--                              where CREATE USER is not permitted.
--
-- LIMITATION ON MANAGED HOSTS
--   Some hosting providers (shared hosting, some PaaS such as
--   Railway/PlanetScale-style setups, Google Cloud SQL with limited
--   rights) do NOT allow accounts to run CREATE USER or GRANT.
--   If PART A fails with error 1044/1227/1698, use PART C: the
--   institution's admin runs the same statements from a privileged
--   account, or the provider's dashboard creates a read-only user.
--
-- Run AFTER  : 06_transaction_tests.sql
-- Run BEFORE : 08_report_query.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- PART A - run as ADMIN (root)
-- Creates the read-only account and grants ONLY SELECT.
-- =====================================================================
SELECT '================ PART A : create read-only account ================' AS section;

CREATE USER IF NOT EXISTS 'shuttle_reporter'@'localhost'
  IDENTIFIED BY 'ChangeMe_Report_2026!';
CREATE USER IF NOT EXISTS 'shuttle_reporter'@'127.0.0.1'
  IDENTIFIED BY 'ChangeMe_Report_2026!';

-- Grant the MINIMUM privilege needed for reports: SELECT only.
-- No INSERT, no UPDATE, no DELETE, no CREATE, no DROP.
GRANT SELECT ON a02_campus_shuttle.* TO 'shuttle_reporter'@'localhost';
GRANT SELECT ON a02_campus_shuttle.* TO 'shuttle_reporter'@'127.0.0.1';

FLUSH PRIVILEGES;

-- Evidence: show exactly what the account may do.
-- Expected: two accounts, each with only "GRANT SELECT ON ..." lines.
SELECT '--- Grants of the reporting account ---' AS info;
SHOW GRANTS FOR 'shuttle_reporter'@'localhost';
SHOW GRANTS FOR 'shuttle_reporter'@'127.0.0.1';

-- =====================================================================
-- PART B - run AS 'shuttle_reporter' (reconnect first!)
--
-- CLI:
--   mysql -u shuttle_reporter -p a02_campus_shuttle
--   (password: ChangeMe_Report_2026!)
--   then paste each statement below, one at a time.
--
-- MySQL Workbench:
--   open a new connection using user shuttle_reporter and run the
--   statements.
--
-- EXPECTED RESULTS:
--   B1 SELECT ...            -> succeeds, returns rows
--   B2 INSERT ...            -> ERROR 1142 (INSERT command denied)
--   B3 UPDATE ...            -> ERROR 1142 (UPDATE command denied)
--   B4 DELETE ...            -> ERROR 1142 (DELETE command denied)
--
-- (If you run PART B while still connected as root, B2-B4 will
--  succeed instead of failing - always reconnect first. The
--  statements are written so that even then nothing harmful
--  happens: B2/B3/B4 are wrapped in a transaction that is
--  immediately rolled back.)
-- =====================================================================
SELECT '================ PART B : run AS shuttle_reporter ================' AS section;

SELECT '--- B1: SELECT is ALLOWED (expected: rows returned) ---' AS demo;
SELECT trip_id, departure_time, remaining_seats
FROM trips
ORDER BY trip_id
LIMIT 5;
-- (plain SELECT over business/report data - must work)

SELECT '--- B2: INSERT must be DENIED -> ERROR 1142 expected ---' AS demo;
START TRANSACTION;
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_status)
VALUES (1004, 'Should Never Work', 1, 'CONFIRMED');
ROLLBACK;
-- As shuttle_reporter: ERROR 1142 ... INSERT command denied to user
-- As root: succeeds then ROLLBACK (no data kept) - reconnect as
-- shuttle_reporter to see the real denial.

SELECT '--- B3: UPDATE must be DENIED -> ERROR 1142 expected ---' AS demo;
START TRANSACTION;
UPDATE trips SET remaining_seats = 0 WHERE trip_id = 1004;
ROLLBACK;
-- As shuttle_reporter: ERROR 1142 ... UPDATE command denied to user

SELECT '--- B4: DELETE must be DENIED -> ERROR 1142 expected ---' AS demo;
START TRANSACTION;
DELETE FROM reservations WHERE trip_id = 1004;
ROLLBACK;
-- As shuttle_reporter: ERROR 1142 ... DELETE command denied to user

SELECT 'PART B done. Reconnect as root/admin to continue with 08.' AS note;

-- =====================================================================
-- PART C - INSTRUCTOR / ADMIN FALLBACK SCRIPT
-- Use this section ONLY if PART A failed because the database host
-- does not permit CREATE USER / GRANT (error 1044, 1227 or 1698).
--
-- Option C1 - run PART A from a HIGHER-PRIVILEGED account
--   (institutional admin, cloud console, hosting dashboard).
--
-- Option C2 - on managed hosts that block CREATE USER entirely,
--   create the read-only user from the provider's control panel and
--   then run only this GRANT with an account that owns the database:
--
--       GRANT SELECT ON a02_campus_shuttle.* TO 'shuttle_reporter'@'%';
--
-- Option C3 - instructor verification without a second account
--   (weak - only proves the grant statement itself, not the denial):
--
--       SHOW GRANTS FOR 'shuttle_reporter'@'localhost';
--
-- If none of the options are possible, document the limitation in the
-- submission and keep PART A in the script so it works wherever the
-- course MySQL server allows it.
-- =====================================================================
SELECT '================ PART C : fallback options documented above ================' AS section;
SELECT 'If PART A succeeded you can ignore PART C.' AS note;

SELECT 'Next run: database/08_report_query.sql' AS next_step;
