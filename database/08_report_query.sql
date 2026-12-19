-- =====================================================================
-- 08_report_query.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Reporting queries for the campus shuttle system.
--           Three reports are provided:
--             A) ALL trips            (one row per trip)
--             B) One specific DATE    (index-friendly date range)
--             C) GROUPED BY route     (aggregated statistics)
--
-- Each report shows:
--   Trip ID, Route name, Departure time, Shuttle plate number,
--   Total capacity, Remaining seats, Confirmed reservation count.
--
-- NOTE: the confirmed count comes from the reservations table (LEFT
-- JOIN + filter), NEVER from the cache table - reports must read the
-- source of truth.
--
-- Run AFTER  : 07_reporting_account.sql
-- Run BEFORE : 09_explain_index_test.sql
-- MySQL      : 8.4 compatible (ONLY_FULL_GROUP_BY safe: every
--              non-aggregated column appears in GROUP BY)
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- REPORT A - ALL TRIPS
-- One row per trip with its route, shuttle and booking numbers.
-- =====================================================================
SELECT '================ REPORT A : ALL TRIPS ================' AS report;

SELECT t.trip_id                                                        AS trip_id,
       r.route_name                                                     AS route_name,
       CONCAT(r.start_location, ' -> ', r.end_location)                AS route,
       t.departure_time                                                 AS departure_time,
       s.plate_number                                                   AS shuttle_plate,
       s.total_capacity                                                 AS total_capacity,
       t.remaining_seats                                                AS remaining_seats,
       COUNT(res.reservation_id)                                        AS confirmed_reservations,
       CASE WHEN t.remaining_seats = 0 THEN 'FULL'
            WHEN t.remaining_seats <= 3 THEN 'ALMOST FULL'
            ELSE 'AVAILABLE' END                                        AS seat_status
FROM trips t
JOIN routes r      ON r.route_id  = t.route_id
JOIN shuttles s    ON s.shuttle_id = t.shuttle_id
LEFT JOIN reservations res
       ON res.trip_id = t.trip_id
      AND res.reservation_status = 'CONFIRMED'
GROUP BY t.trip_id, r.route_name, r.start_location, r.end_location,
         t.departure_time, s.plate_number, s.total_capacity,
         t.remaining_seats
ORDER BY t.departure_time, t.trip_id;
-- Expected: 2010 rows (10 seed trips + 2000 generated trips).
-- Seed example: trip 1001 | Main Gate Loop | SH-1001 | 24 cap |
--               10 remaining | 14 confirmed | AVAILABLE

-- =====================================================================
-- REPORT B - ONE SPECIFIC DATE
-- Change @report_date to any date you like.
-- The filter uses a half-open range (>= start, < start+1 day) instead
-- of DATE(departure_time) so that an index on departure_time can be
-- used (see 09_explain_index_test.sql).
-- =====================================================================
SELECT '================ REPORT B : ONE SPECIFIC DATE ================' AS report;

SET @report_date = '2026-01-05';

SELECT t.trip_id                                                        AS trip_id,
       r.route_name                                                     AS route_name,
       t.departure_time                                                 AS departure_time,
       s.plate_number                                                   AS shuttle_plate,
       s.total_capacity                                                 AS total_capacity,
       t.remaining_seats                                                AS remaining_seats,
       COUNT(res.reservation_id)                                        AS confirmed_reservations
FROM trips t
JOIN routes r      ON r.route_id  = t.route_id
JOIN shuttles s    ON s.shuttle_id = t.shuttle_id
LEFT JOIN reservations res
       ON res.trip_id = t.trip_id
      AND res.reservation_status = 'CONFIRMED'
WHERE t.departure_time >= @report_date
  AND t.departure_time <  @report_date + INTERVAL 1 DAY
GROUP BY t.trip_id, r.route_name, t.departure_time, s.plate_number,
         s.total_capacity, t.remaining_seats
ORDER BY t.departure_time, t.trip_id;
-- Expected for 2026-01-05: trips 1001, 1002, 1003
-- (generated trips start on 2026-03-02).

-- =====================================================================
-- REPORT C - GROUPED BY ROUTE
-- One row per route: how many trips it has, how many seats it offers,
-- how many are still free and how many are confirmed.
-- =====================================================================
SELECT '================ REPORT C : GROUPED BY ROUTE ================' AS report;

SELECT r.route_id                                                       AS route_id,
       r.route_name                                                     AS route_name,
       CONCAT(r.start_location, ' -> ', r.end_location)                AS route,
       COUNT(DISTINCT t.trip_id)                                        AS total_trips,
       IFNULL(SUM(s.total_capacity), 0)                                 AS total_offered_seats,
       IFNULL(SUM(t.remaining_seats), 0)                                AS total_remaining_seats,
       IFNULL(SUM(conf.cnt), 0)                                         AS total_confirmed_reservations
FROM routes r
LEFT JOIN trips t ON t.route_id = r.route_id
LEFT JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN (
    SELECT trip_id, COUNT(*) AS cnt
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id
) conf ON conf.trip_id = t.trip_id
GROUP BY r.route_id, r.route_name, r.start_location, r.end_location
ORDER BY r.route_id;
-- Expected: 5 rows (one per seed route), all with sensible totals.

SELECT 'Next run: database/09_explain_index_test.sql' AS next_step;
