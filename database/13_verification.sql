-- =====================================================================
-- 13_verification.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Final verification of the whole project. Every check is
--           reported as PASS or FAIL - nothing is silently ignored.
--
-- CHECKS PERFORMED
--   V01  all five tables exist
--   V02  row counts (routes, shuttles, trips, reservations)
--   V03  the ~2,000 generated trips are present
--   V04  exactly three foreign keys are defined
--   V05  no duplicate CONFIRMED seats on one trip
--   V06  no seat_number outside 1..shuttle capacity
--   V07  no negative / over-capacity remaining_seats
--   V08  no trips pointing at a missing route or shuttle
--   V09  no cache rows pointing at a missing trip
--   V10  cache expiration state (expired rows are reported as INFO,
--        because expiration is normal behaviour, not an error)
--   V11  seat-count consistency:
--        remaining_seats = capacity - CONFIRMED reservations
--   V12  the stored procedure sp_reserve_seat exists
--
-- HOW TO READ THE OUTPUT
--   1. One row per check with status PASS / FAIL / INFO.
--   2. An OVERALL row: FAIL count must be 0.
--   3. If anything failed, the DETAIL queries at the bottom print the
--      offending rows (they return 0 rows when everything is fine).
--
-- Run AFTER  : 12_backup_restore.sql (and after 01..12 in order)
-- Run BEFORE : 14_all_tests.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

SELECT '================ VERIFICATION RESULTS ================' AS section;

DROP TEMPORARY TABLE IF EXISTS verification_results;
CREATE TEMPORARY TABLE verification_results (
    check_id    VARCHAR(10) NOT NULL,
    check_name  VARCHAR(80) NOT NULL,
    actual_value VARCHAR(40) NOT NULL,
    expected    VARCHAR(60) NOT NULL,
    status      VARCHAR(10) NOT NULL
);

INSERT INTO verification_results
    (check_id, check_name, actual_value, expected, status)
-- V01 tables exist
SELECT 'V01', 'all five tables exist',
       CAST(COUNT(DISTINCT table_name) AS CHAR), '5',
       CASE WHEN COUNT(DISTINCT table_name) = 5 THEN 'PASS' ELSE 'FAIL' END
FROM information_schema.tables
WHERE table_schema = 'a02_campus_shuttle'
  AND table_name IN ('routes','shuttles','trips','reservations','trip_lookup_cache')

UNION ALL
-- V02 row counts
SELECT 'V02', 'routes = 5',
       CAST(COUNT(*) AS CHAR), '5',
       CASE WHEN COUNT(*) = 5 THEN 'PASS' ELSE 'FAIL' END
FROM routes

UNION ALL
SELECT 'V02', 'shuttles = 5',
       CAST(COUNT(*) AS CHAR), '5',
       CASE WHEN COUNT(*) = 5 THEN 'PASS' ELSE 'FAIL' END
FROM shuttles

UNION ALL
SELECT 'V02', 'trips >= 2010 (10 seed + 2000 generated)',
       CAST(COUNT(*) AS CHAR), '>= 2010',
       CASE WHEN COUNT(*) >= 2010 THEN 'PASS' ELSE 'FAIL' END
FROM trips

UNION ALL
SELECT 'V02', 'reservations >= 4062 (62 seed + 4000 generated)',
       CAST(COUNT(*) AS CHAR), '>= 4062',
       CASE WHEN COUNT(*) >= 4062 THEN 'PASS' ELSE 'FAIL' END
FROM reservations

UNION ALL
-- V03 generated data present
SELECT 'V03', 'generated trips present (trip_id >= 2001)',
       CAST(COUNT(*) AS CHAR), '2000',
       CASE WHEN COUNT(*) = 2000 THEN 'PASS' ELSE 'FAIL' END
FROM trips WHERE trip_id >= 2001

UNION ALL
-- V04 foreign keys
SELECT 'V04', 'foreign keys defined (trips->routes, trips->shuttles, reservations->trips)',
       CAST(COUNT(*) AS CHAR), '3',
       CASE WHEN COUNT(*) = 3 THEN 'PASS' ELSE 'FAIL' END
FROM information_schema.KEY_COLUMN_USAGE
WHERE table_schema = 'a02_campus_shuttle'
  AND referenced_table_name IS NOT NULL

UNION ALL
-- V05 duplicate CONFIRMED seats
SELECT 'V05', 'duplicate CONFIRMED seats on one trip',
       CAST(COUNT(*) AS CHAR), '0',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM (
    SELECT trip_id, seat_number
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id, seat_number
    HAVING COUNT(*) > 1
) d

UNION ALL
-- V06 invalid seat numbers
SELECT 'V06', 'seat_number outside 1..shuttle capacity',
       CAST(COUNT(*) AS CHAR), '0',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM reservations r
JOIN trips t      ON t.trip_id = r.trip_id
JOIN shuttles s   ON s.shuttle_id = t.shuttle_id
WHERE r.seat_number < 1
   OR r.seat_number > s.total_capacity

UNION ALL
-- V07 seat counters in range
SELECT 'V07', 'remaining_seats negative or above capacity',
       CAST(COUNT(*) AS CHAR), '0',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
WHERE t.remaining_seats < 0
   OR t.remaining_seats > s.total_capacity

UNION ALL
-- V08 orphan trips
SELECT 'V08', 'trips without a valid route or shuttle',
       CAST(COUNT(*) AS CHAR), '0',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM trips t
LEFT JOIN routes r   ON r.route_id   = t.route_id
LEFT JOIN shuttles s ON s.shuttle_id = t.shuttle_id
WHERE r.route_id IS NULL
   OR s.shuttle_id IS NULL

UNION ALL
-- V09 orphan cache rows
SELECT 'V09', 'cache rows pointing at a missing trip',
       CAST(COUNT(*) AS CHAR), '0',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM trip_lookup_cache c
LEFT JOIN trips t ON t.trip_id = c.trip_id
WHERE t.trip_id IS NULL

UNION ALL
-- V10 cache expiration state (expired rows = normal, reported INFO)
SELECT 'V10', 'cache rows currently expired (normal, not an error)',
       CAST(COUNT(*) AS CHAR), 'INFO',
       'INFO'
FROM trip_lookup_cache
WHERE expires_at IS NOT NULL
  AND expires_at <= NOW()

UNION ALL
-- V11 seat-count consistency
SELECT 'V11', 'trips where remaining_seats <> capacity - CONFIRMED count',
       CAST(COUNT(*) AS CHAR), '0',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN (
    SELECT trip_id, COUNT(*) AS confirmed_cnt
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id
) rc ON rc.trip_id = t.trip_id
WHERE t.remaining_seats <> s.total_capacity - IFNULL(rc.confirmed_cnt, 0)

UNION ALL
-- V12 procedure exists
SELECT 'V12', 'stored procedure sp_reserve_seat exists',
       CAST(COUNT(*) AS CHAR), '1',
       CASE WHEN COUNT(*) = 1 THEN 'PASS' ELSE 'FAIL' END
FROM information_schema.ROUTINES
WHERE routine_schema = 'a02_campus_shuttle'
  AND routine_name = 'sp_reserve_seat'
  AND routine_type = 'PROCEDURE';

-- ---------------------------------------------------------------------
-- RESULT TABLE
-- ---------------------------------------------------------------------
SELECT check_id,
       check_name,
       actual_value,
       expected,
       status
FROM verification_results
ORDER BY check_id;

-- ---------------------------------------------------------------------
-- OVERALL verdict
-- ---------------------------------------------------------------------
SELECT CASE WHEN SUM(CASE WHEN status = 'FAIL' THEN 1 ELSE 0 END) = 0
            THEN 'ALL CHECKS PASSED'
            ELSE CONCAT('OVERALL: ',
                        SUM(CASE WHEN status = 'FAIL' THEN 1 ELSE 0 END),
                        ' CHECK(S) FAILED - see rows with status FAIL') END
            AS overall_result
FROM verification_results;

-- =====================================================================
-- DETAIL QUERIES - print the offending rows when a check failed.
-- Every one of these returns 0 rows on a healthy project.
-- =====================================================================
SELECT '================ FAILURE DETAILS (empty = healthy) ================' AS section;

-- V05 detail: any duplicate CONFIRMED seat
SELECT 'V05 duplicate confirmed seat' AS problem,
       trip_id, seat_number, COUNT(*) AS times_booked
FROM reservations
WHERE reservation_status = 'CONFIRMED'
GROUP BY trip_id, seat_number
HAVING COUNT(*) > 1;

-- V06 detail: invalid seat numbers
SELECT 'V06 invalid seat number' AS problem,
       r.reservation_id, r.trip_id, r.seat_number,
       s.total_capacity
FROM reservations r
JOIN trips t    ON t.trip_id = r.trip_id
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
WHERE r.seat_number < 1
   OR r.seat_number > s.total_capacity;

-- V07 detail: seat counters out of range
SELECT 'V07 remaining_seats out of range' AS problem,
       t.trip_id, t.remaining_seats, s.total_capacity
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
WHERE t.remaining_seats < 0
   OR t.remaining_seats > s.total_capacity;

-- V08 detail: orphan trips
SELECT 'V08 orphan trip' AS problem,
       t.trip_id, t.route_id, t.shuttle_id
FROM trips t
LEFT JOIN routes r   ON r.route_id   = t.route_id
LEFT JOIN shuttles s ON s.shuttle_id = t.shuttle_id
WHERE r.route_id IS NULL
   OR s.shuttle_id IS NULL;

-- V11 detail: inconsistent seat counts
SELECT 'V11 inconsistent seat count' AS problem,
       t.trip_id,
       t.remaining_seats,
       s.total_capacity,
       IFNULL(rc.confirmed_cnt, 0) AS confirmed_count,
       s.total_capacity - IFNULL(rc.confirmed_cnt, 0) AS expected_remaining
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN (
    SELECT trip_id, COUNT(*) AS confirmed_cnt
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id
) rc ON rc.trip_id = t.trip_id
WHERE t.remaining_seats <> s.total_capacity - IFNULL(rc.confirmed_cnt, 0);

DROP TEMPORARY TABLE IF EXISTS verification_results;

SELECT 'Next run: database/14_all_tests.sql' AS next_step;
