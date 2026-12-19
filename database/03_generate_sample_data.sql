-- =====================================================================
-- 03_generate_sample_data.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Generate ~2,000 rows in the main reporting table (trips)
--           plus the matching CONFIRMED reservations, so that report
--           queries and the EXPLAIN / index test in 09 have a realistic
--           data set to work with.
--
-- DATA-GENERATION METHOD (fully deterministic / reproducible):
--   * A recursive CTE produces the sequence n = 1 .. 2000.
--     (MySQL 8.4 supports recursive CTEs - no RAND() is used anywhere,
--      so re-running this script always produces EXACTLY the same rows.)
--   * trip_id          = 2000 + n            -> 2001 .. 4000 (no clash
--                          with seed trips 1001..1010)
--   * route_id         = 1 + (n-1) % 5       -> cycles routes 1..5
--   * shuttle_id       = 1 + (n-1) % 4       -> cycles shuttles 1..4
--                          (shuttle 5 is MAINTENANCE and gets no trips)
--   * departure_time   = '2026-03-02 06:00:00' + (n * 47) minutes
--                          -> unique, increasing, valid DATETIMEs
--   * booked seats     = (n * 13) % 5        -> 0 .. 4 pre-booked seats
--   * remaining_seats  = capacity - booked   -> always 0 .. capacity,
--                          keeps the invariant
--                          remaining = capacity - CONFIRMED count
--   * trip_status      = deterministic mix, mostly SCHEDULED
--                          (n % 50 = 0 -> COMPLETED, n % 97 = 0 ->
--                          CANCELLED, n % 211 = 0 -> IN_PROGRESS)
--   * The second INSERT creates seats 1..booked for each generated
--     trip with unique synthetic passengers, so every generated trip
--     also satisfies the seat-count consistency rule.
--
-- ROWS PRODUCED:
--   trips         : 2,000  (IDs 2001..4000)
--   reservations  : sum of (n*13 % 5) for n=1..2000 = about 4,000
--
-- RE-RUNNABLE: the cleanup block at the top removes any previously
-- generated rows first (seed trips 1001..1010 are untouched).
--
-- Run AFTER  : 02_seed_data.sql
-- Run BEFORE : 04_constraints_indexes.sql
-- MySQL      : 8.4 compatible (uses WITH RECURSIVE)
-- =====================================================================

USE a02_campus_shuttle;

-- The default cte_max_recursion_depth in MySQL 8.4 is 1000; we need
-- 2000 rows. This setting only affects the current session.
SET SESSION cte_max_recursion_depth = 10000;

-- ---------------------------------------------------------------------
-- CLEANUP (safe to re-run): delete previously generated rows only.
-- ---------------------------------------------------------------------
DELETE FROM reservations WHERE trip_id >= 2001;
DELETE FROM trips        WHERE trip_id >= 2001;
-- Keep IDs deterministic on re-run:
ALTER TABLE trips        AUTO_INCREMENT = 2001;
ALTER TABLE reservations AUTO_INCREMENT = 1;

-- =====================================================================
-- STEP 1 - generate 2,000 trips (IDs 2001 .. 4000)
-- =====================================================================
INSERT INTO trips (trip_id, route_id, shuttle_id, departure_time, remaining_seats, trip_status)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 2000
),
base AS (
    SELECT n,
           2000 + n                                        AS trip_id,
           1 + ((n - 1) % 5)                               AS route_id,
           1 + ((n - 1) % 4)                               AS shuttle_id,
           TIMESTAMP('2026-03-02 06:00:00')
             + INTERVAL (n * 47) MINUTE                    AS departure_time
    FROM seq
),
calc AS (
    SELECT b.trip_id,
           b.route_id,
           b.shuttle_id,
           b.departure_time,
           CASE b.shuttle_id
               WHEN 1 THEN 24
               WHEN 2 THEN 30
               WHEN 3 THEN 18
               ELSE 24
           END                                             AS capacity,
           (b.n * 13) % 5                                  AS booked,
           b.n                                             AS n
    FROM base b
)
SELECT trip_id,
       route_id,
       shuttle_id,
       departure_time,
       capacity - booked                                   AS remaining_seats,
       CASE
           WHEN n % 50  = 0 THEN 'COMPLETED'
           WHEN n % 97  = 0 THEN 'CANCELLED'
           WHEN n % 211 = 0 THEN 'IN_PROGRESS'
           ELSE 'SCHEDULED'
       END                                                 AS trip_status
FROM calc;

-- =====================================================================
-- STEP 2 - generate the matching CONFIRMED reservations
--          (seats 1 .. booked for each generated trip)
-- =====================================================================
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 2000
),
nums AS (
    SELECT 1 AS s UNION ALL SELECT 2
    UNION ALL SELECT 3 UNION ALL SELECT 4
),
gen AS (
    SELECT 2000 + n                                        AS trip_id,
           (n * 13) % 5                                    AS booked,
           TIMESTAMP('2026-03-01 09:00:00')
             + INTERVAL (n * 13) MINUTE                    AS rtime,
           n
    FROM seq
)
SELECT g.trip_id,
       CONCAT('GEN Passenger ', LPAD(g.trip_id, 4, '0'), '-', n2.s) AS passenger_name,
       n2.s                                             AS seat_number,
       g.rtime + INTERVAL n2.s SECOND                    AS reservation_time,
       'CONFIRMED'                                       AS reservation_status
FROM gen g
JOIN nums n2 ON n2.s <= g.booked;

-- =====================================================================
-- VERIFICATION
-- =====================================================================
SELECT '--- Generated data counts ---' AS check_group;

SELECT 'trips (total)'        AS metric, COUNT(*) AS value FROM trips
UNION ALL
SELECT 'trips generated (>=2001)',   COUNT(*) FROM trips        WHERE trip_id >= 2001
UNION ALL
SELECT 'reservations (total)',       COUNT(*) FROM reservations
UNION ALL
SELECT 'reservations generated',     COUNT(*) FROM reservations WHERE trip_id >= 2001;

SELECT '--- Every generated trip respects capacity ---' AS check_group;

SELECT COUNT(*) AS trips_failing_capacity_rule
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
WHERE t.trip_id >= 2001
  AND (t.remaining_seats < 0 OR t.remaining_seats > s.total_capacity);
-- Expected: 0

SELECT '--- Every trip still satisfies remaining = capacity - CONFIRMED ---' AS check_group;

SELECT COUNT(*) AS trips_inconsistent
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN (
    SELECT trip_id, COUNT(*) AS confirmed_cnt
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id
) rc ON rc.trip_id = t.trip_id
WHERE t.remaining_seats <> s.total_capacity - IFNULL(rc.confirmed_cnt, 0);
-- Expected: 0

SELECT 'Next run: database/04_constraints_indexes.sql' AS next_step;
