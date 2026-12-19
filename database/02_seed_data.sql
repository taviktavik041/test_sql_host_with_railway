-- =====================================================================
-- 02_seed_data.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Insert the easy-to-understand starting sample records.
--
--   5 routes, 5 shuttles, 10 trips (IDs 1001-1010) and the matching
--   reservations (62 rows: 60 CONFIRMED + 2 CANCELLED examples).
--
-- DESIGN RULES USED HERE (keep these true when you edit data):
--   * Every foreign-key ID exists (routes 1-5, shuttles 1-5).
--   * For EVERY trip:
--         remaining_seats = shuttle total_capacity - CONFIRMED reservations
--   * No trip has two CONFIRMED reservations for the same seat.
--   * seat_number is always between 1 and the shuttle capacity.
--   * Trip 1001 matches the business example:
--         Main Gate -> Engineering Building, shuttle SH-1001,
--         departs 08:00, capacity 24, remaining 10 (seat 3 still free).
--   * Trip 1010 is deliberately FULL (remaining = 0) so tests can
--     demonstrate the "no seats available" rejection.
--
-- RE-RUNNABLE: the cleanup block at the top deletes the previous seed
-- (and any generated rows from 03) so this script always restores the
-- same starting state. After re-running it, run 03 again to rebuild
-- the ~2,000 generated trips.
--
-- Run AFTER  : 01_schema.sql
-- Run BEFORE : 03_generate_sample_data.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- ---------------------------------------------------------------------
-- CLEANUP (safe to re-run): remove all previous data in child -> parent
-- order so foreign keys are never violated, then reset the auto
-- increment counters so IDs stay deterministic.
-- ---------------------------------------------------------------------
DELETE FROM trip_lookup_cache;
DELETE FROM reservations;
DELETE FROM trips;
DELETE FROM shuttles;
DELETE FROM routes;

ALTER TABLE reservations AUTO_INCREMENT = 1;
ALTER TABLE trips        AUTO_INCREMENT = 1011;   -- next free ID after 1010
ALTER TABLE shuttles     AUTO_INCREMENT = 6;
ALTER TABLE routes       AUTO_INCREMENT = 6;

-- =====================================================================
-- 1) ROUTES (5)
-- =====================================================================
INSERT INTO routes (route_id, route_name, start_location, end_location) VALUES
  (1, 'Main Gate Loop',                 'Main Gate',         'Engineering Building'),
  (2, 'Library-Dormitory Shuttle',      'Central Library',   'Dormitory West'),
  (3, 'Science Hall - Sports Complex',  'Science Hall',      'Sports Complex'),
  (4, 'Student Center Express',         'Student Center',    'Parking Lot A'),
  (5, 'East Campus Dining Run',         'Dormitory East',    'Cafeteria Hall');

-- =====================================================================
-- 2) SHUTTLES (5)
--    SH-1005 is in MAINTENANCE and is intentionally NOT used by any
--    trip, so reservation tests never hit a non-active vehicle.
-- =====================================================================
INSERT INTO shuttles (shuttle_id, plate_number, total_capacity, shuttle_status) VALUES
  (1, 'SH-1001', 24, 'ACTIVE'),
  (2, 'SH-1002', 30, 'ACTIVE'),
  (3, 'SH-1003', 18, 'ACTIVE'),
  (4, 'SH-1004', 24, 'ACTIVE'),
  (5, 'SH-1005', 12, 'MAINTENANCE');

-- =====================================================================
-- 3) TRIPS (10) - IDs 1001 .. 1010
--    remaining_seats = capacity - number of CONFIRMED seats inserted
--    in section 4 below.
-- =====================================================================
INSERT INTO trips (trip_id, route_id, shuttle_id, departure_time, remaining_seats, trip_status) VALUES
-- trip_id | route | shuttle(cap) | departure            | confirmed | remaining | status
  (1001,   1,     1,             '2026-01-05 08:00:00', 10,        'SCHEDULED'), -- cap 24, 14 confirmed
  (1002,   1,     2,             '2026-01-05 10:00:00', 25,        'SCHEDULED'), -- cap 30, 5 confirmed
  (1003,   2,     3,             '2026-01-05 07:30:00', 15,        'SCHEDULED'), -- cap 18, 3 confirmed
  (1004,   2,     1,             '2026-01-06 08:00:00', 24,        'SCHEDULED'), -- cap 24, 0 confirmed
  (1005,   3,     4,             '2026-01-06 09:15:00', 20,        'SCHEDULED'), -- cap 24, 4 confirmed
  (1006,   3,     2,             '2026-01-07 14:00:00', 30,        'SCHEDULED'), -- cap 30, 0 confirmed
  (1007,   4,     3,             '2026-01-07 16:30:00', 16,        'SCHEDULED'), -- cap 18, 2 confirmed
  (1008,   4,     1,             '2026-01-08 08:45:00', 22,        'SCHEDULED'), -- cap 24, 2 confirmed
  (1009,   5,     4,             '2026-01-08 12:00:00', 24,        'SCHEDULED'), -- cap 24, 0 confirmed
  (1010,   5,     2,             '2026-01-09 17:00:00',  0,        'SCHEDULED'); -- FULL, cap 30, 30 confirmed

-- =====================================================================
-- 4) RESERVATIONS
--    All synthetic passenger names. Seats are unique per trip.
--    Two CANCELLED examples are included to show that a cancelled
--    reservation does not occupy a seat.
-- =====================================================================

-- Trip 1001: 14 CONFIRMED seats (1,2,4..15). Seat 3 is FREE for the
-- business example ("Dara reserves seat 3 -> remaining 10 becomes 9").
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1001, 'Sokha',     1,  '2026-01-04 10:00:00', 'CONFIRMED'),
  (1001, 'Ratanak',   2,  '2026-01-04 10:01:00', 'CONFIRMED'),
  (1001, 'Chanvy',    4,  '2026-01-04 10:02:00', 'CONFIRMED'),
  (1001, 'Bopha',     5,  '2026-01-04 10:03:00', 'CONFIRMED'),
  (1001, 'Pisey',     6,  '2026-01-04 10:04:00', 'CONFIRMED'),
  (1001, 'Sothea',    7,  '2026-01-04 10:05:00', 'CONFIRMED'),
  (1001, 'Chanthou',  8,  '2026-01-04 10:06:00', 'CONFIRMED'),
  (1001, 'Maly',      9,  '2026-01-04 10:07:00', 'CONFIRMED'),
  (1001, 'Borin',     10, '2026-01-04 10:08:00', 'CONFIRMED'),
  (1001, 'Sreyneang', 11, '2026-01-04 10:09:00', 'CONFIRMED'),
  (1001, 'Vanna',     12, '2026-01-04 10:10:00', 'CONFIRMED'),
  (1001, 'Kimhak',    13, '2026-01-04 10:11:00', 'CONFIRMED'),
  (1001, 'Rithy',     14, '2026-01-04 10:12:00', 'CONFIRMED'),
  (1001, 'Sopanha',   15, '2026-01-04 10:13:00', 'CONFIRMED'),
  -- cancelled example: seat 20 is NOT occupied and can be re-booked
  (1001, 'Seyha',     20, '2026-01-04 10:14:00', 'CANCELLED');

-- Trip 1002: 5 confirmed (seats 1-5)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1002, 'Pheakdey', 1, '2026-01-04 11:00:00', 'CONFIRMED'),
  (1002, 'Chhorda',  2, '2026-01-04 11:01:00', 'CONFIRMED'),
  (1002, 'Lyda',     3, '2026-01-04 11:02:00', 'CONFIRMED'),
  (1002, 'Nita',     4, '2026-01-04 11:03:00', 'CONFIRMED'),
  (1002, 'Sareth',   5, '2026-01-04 11:04:00', 'CONFIRMED');

-- Trip 1003: 3 confirmed (seats 1-3)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1003, 'Vireak', 1, '2026-01-04 12:00:00', 'CONFIRMED'),
  (1003, 'Chanda', 2, '2026-01-04 12:01:00', 'CONFIRMED'),
  (1003, 'Bora',   3, '2026-01-04 12:02:00', 'CONFIRMED');

-- Trip 1004: no confirmed seats; one cancelled example (seat 5)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1004, 'Rith', 5, '2026-01-04 12:30:00', 'CANCELLED');

-- Trip 1005: 4 confirmed (seats 1-4)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1005, 'Sopheap', 1, '2026-01-04 13:00:00', 'CONFIRMED'),
  (1005, 'Dany',    2, '2026-01-04 13:01:00', 'CONFIRMED'),
  (1005, 'Vandy',   3, '2026-01-04 13:02:00', 'CONFIRMED'),
  (1005, 'Kunthea', 4, '2026-01-04 13:03:00', 'CONFIRMED');

-- Trip 1007: 2 confirmed (seats 1-2)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1007, 'Pichra', 1, '2026-01-04 14:00:00', 'CONFIRMED'),
  (1007, 'Ravy',   2, '2026-01-04 14:01:00', 'CONFIRMED');

-- Trip 1008: 2 confirmed (seats 1-2)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1008, 'Sormany', 1, '2026-01-04 15:00:00', 'CONFIRMED'),
  (1008, 'Virak',   2, '2026-01-04 15:01:00', 'CONFIRMED');

-- Trip 1010: FULL - all 30 seats confirmed (used by TEST 3 in 06)
INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_time, reservation_status) VALUES
  (1010, 'Passenger 01', 1,  '2026-01-04 16:00:00', 'CONFIRMED'),
  (1010, 'Passenger 02', 2,  '2026-01-04 16:01:00', 'CONFIRMED'),
  (1010, 'Passenger 03', 3,  '2026-01-04 16:02:00', 'CONFIRMED'),
  (1010, 'Passenger 04', 4,  '2026-01-04 16:03:00', 'CONFIRMED'),
  (1010, 'Passenger 05', 5,  '2026-01-04 16:04:00', 'CONFIRMED'),
  (1010, 'Passenger 06', 6,  '2026-01-04 16:05:00', 'CONFIRMED'),
  (1010, 'Passenger 07', 7,  '2026-01-04 16:06:00', 'CONFIRMED'),
  (1010, 'Passenger 08', 8,  '2026-01-04 16:07:00', 'CONFIRMED'),
  (1010, 'Passenger 09', 9,  '2026-01-04 16:08:00', 'CONFIRMED'),
  (1010, 'Passenger 10', 10, '2026-01-04 16:09:00', 'CONFIRMED'),
  (1010, 'Passenger 11', 11, '2026-01-04 16:10:00', 'CONFIRMED'),
  (1010, 'Passenger 12', 12, '2026-01-04 16:11:00', 'CONFIRMED'),
  (1010, 'Passenger 13', 13, '2026-01-04 16:12:00', 'CONFIRMED'),
  (1010, 'Passenger 14', 14, '2026-01-04 16:13:00', 'CONFIRMED'),
  (1010, 'Passenger 15', 15, '2026-01-04 16:14:00', 'CONFIRMED'),
  (1010, 'Passenger 16', 16, '2026-01-04 16:15:00', 'CONFIRMED'),
  (1010, 'Passenger 17', 17, '2026-01-04 16:16:00', 'CONFIRMED'),
  (1010, 'Passenger 18', 18, '2026-01-04 16:17:00', 'CONFIRMED'),
  (1010, 'Passenger 19', 19, '2026-01-04 16:18:00', 'CONFIRMED'),
  (1010, 'Passenger 20', 20, '2026-01-04 16:19:00', 'CONFIRMED'),
  (1010, 'Passenger 21', 21, '2026-01-04 16:20:00', 'CONFIRMED'),
  (1010, 'Passenger 22', 22, '2026-01-04 16:21:00', 'CONFIRMED'),
  (1010, 'Passenger 23', 23, '2026-01-04 16:22:00', 'CONFIRMED'),
  (1010, 'Passenger 24', 24, '2026-01-04 16:23:00', 'CONFIRMED'),
  (1010, 'Passenger 25', 25, '2026-01-04 16:24:00', 'CONFIRMED'),
  (1010, 'Passenger 26', 26, '2026-01-04 16:25:00', 'CONFIRMED'),
  (1010, 'Passenger 27', 27, '2026-01-04 16:26:00', 'CONFIRMED'),
  (1010, 'Passenger 28', 28, '2026-01-04 16:27:00', 'CONFIRMED'),
  (1010, 'Passenger 29', 29, '2026-01-04 16:28:00', 'CONFIRMED'),
  (1010, 'Passenger 30', 30, '2026-01-04 16:29:00', 'CONFIRMED');

-- =====================================================================
-- VERIFICATION - run these after the inserts
-- =====================================================================
SELECT '--- Seed row counts (expected) ---' AS check_group;

SELECT 'routes'      AS table_name, COUNT(*) AS actual_rows, 5 AS expected_rows FROM routes
UNION ALL
SELECT 'shuttles',    COUNT(*), 5    FROM shuttles
UNION ALL
SELECT 'trips',       COUNT(*), 10   FROM trips
UNION ALL
SELECT 'reservations',COUNT(*), 62   FROM reservations;

SELECT '--- Consistency: remaining_seats = capacity - CONFIRMED count ---' AS check_group;

SELECT t.trip_id,
       s.total_capacity,
       t.remaining_seats,
       COUNT(CASE WHEN r.reservation_status = 'CONFIRMED' THEN 1 END) AS confirmed_count,
       s.total_capacity - COUNT(CASE WHEN r.reservation_status = 'CONFIRMED' THEN 1 END)
           AS expected_remaining,
       CASE WHEN t.remaining_seats =
                 s.total_capacity - COUNT(CASE WHEN r.reservation_status = 'CONFIRMED' THEN 1 END)
            THEN 'PASS' ELSE 'FAIL' END AS status
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN reservations r ON r.trip_id = t.trip_id
GROUP BY t.trip_id, s.total_capacity, t.remaining_seats
ORDER BY t.trip_id;
-- Expected: every row shows PASS (10 rows)

SELECT 'Next run: database/03_generate_sample_data.sql' AS next_step;
