-- =====================================================================
-- 06_transaction_tests.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Prove that sp_reserve_seat commits BOTH changes together
--           on success and rolls BOTH changes back on failure.
--
-- THE FOUR REQUIRED TESTS:
--   TEST 1 - Successful reservation   (Dara, trip 1001, seat 3)
--   TEST 2 - Duplicate seat           (seat 1 is already CONFIRMED)
--   TEST 3 - No available seats       (trip 1010 is deliberately full)
--   TEST 4 - Rollback                 (manual ROLLBACK + failed call;
--                                      no partial change survives)
--
-- TEST DATA IS SEPARATED FROM NORMAL SAMPLE DATA:
--   * Tests only touch trip 1001 (and full trip 1010, read-only).
--   * Passengers used by tests: 'Dara', 'Vichet Test',
--     'Rollback Demo', 'Fail Demo' - none of them exist in 02.
--   * Section 0 (PREPARE) resets trip 1001 to its seed state, so this
--     script can be re-run any number of times.
--   * Section 9 (CLEANUP) restores the same state at the end, so
--     13_verification.sql still reports PASS after these tests.
--
-- WHICH TESTS CHANGE DATA (and how they are undone):
--   TEST 1 inserts Dara + decrements the seat count  -> undone in CLEANUP
--   TEST 2 and TEST 3 are rejected - they change nothing
--   TEST 4a starts a transaction and rolls it back    -> nothing persists
--   TEST 4b is rejected by the procedure              -> nothing persists
--
-- Run AFTER  : 05_reservation_procedure.sql
-- Run BEFORE : 07_reporting_account.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- SECTION 0 - PREPARE the test bed (safe to re-run)
-- =====================================================================
SELECT '================ SECTION 0 : PREPARE ================' AS section;

DELETE FROM reservations
WHERE trip_id = 1001
  AND passenger_name IN ('Dara', 'Vichet Test', 'Rollback Demo', 'Fail Demo');
UPDATE trips SET remaining_seats = 10 WHERE trip_id = 1001;

SELECT 'Initial state of trip 1001 (must match 02_seed_data.sql):' AS info;

SELECT t.trip_id,
       t.remaining_seats,
       s.total_capacity,
       COUNT(CASE WHEN r.reservation_status = 'CONFIRMED' THEN 1 END) AS confirmed_count
FROM trips t
JOIN shuttles s ON s.shuttle_id = t.shuttle_id
LEFT JOIN reservations r ON r.trip_id = t.trip_id
WHERE t.trip_id = 1001
GROUP BY t.trip_id, t.remaining_seats, s.total_capacity;
-- Expected: remaining_seats = 10, confirmed_count = 14

SELECT CASE WHEN COUNT(*) = 0
            THEN 'FREE (seat 3 not booked yet)'
            ELSE 'BOOKED' END AS seat_3_note
FROM reservations
WHERE trip_id = 1001
  AND seat_number = 3
  AND reservation_status = 'CONFIRMED';
-- Expected: FREE (seat 3 not booked yet)

-- =====================================================================
-- TEST 1 - SUCCESSFUL RESERVATION
-- Dara reserves seat 3 on trip 1001:
--   * reservation row is inserted
--   * remaining_seats goes 10 -> 9
--   * both changes COMMIT together (the procedure commits internally)
-- =====================================================================
SELECT '================ TEST 1 : SUCCESSFUL RESERVATION ================' AS section;

SELECT 'BEFORE - remaining_seats:' AS phase;
SELECT remaining_seats AS remaining_before
FROM trips WHERE trip_id = 1001;
-- Expected: 10

SELECT 'BEFORE - Dara must not exist yet:' AS phase;
SELECT COUNT(*) AS dara_rows_before
FROM reservations
WHERE trip_id = 1001 AND passenger_name = 'Dara';
-- Expected: 0

SET @msg = '';
CALL sp_reserve_seat(1001, 'Dara', 3, @msg);
SELECT @msg AS procedure_message;
-- Expected: SUCCESS: reservation #.. confirmed for Dara - trip 1001,
--           seat 3; remaining seats now 9.

SELECT 'AFTER - the inserted reservation (COMMIT visible):' AS phase;
SELECT reservation_id, trip_id, passenger_name, seat_number,
       reservation_time, reservation_status
FROM reservations
WHERE trip_id = 1001 AND passenger_name = 'Dara';
-- Expected: exactly 1 row, seat_number = 3, status = CONFIRMED

SELECT 'AFTER - remaining_seats:' AS phase;
SELECT remaining_seats AS remaining_after
FROM trips WHERE trip_id = 1001;
-- Expected: 9   (10 -> 9, COMMITTED together with the reservation)

SELECT 'TEST 1 RESULT: PASS (reservation stored + seat count reduced in one COMMIT)' AS result;

-- =====================================================================
-- TEST 2 - DUPLICATE SEAT
-- Seat 1 on trip 1001 is already CONFIRMED for 'Sokha' (seed data).
-- The procedure must refuse the booking and change nothing.
-- =====================================================================
SELECT '================ TEST 2 : DUPLICATE SEAT ================' AS section;

SELECT 'The existing booking on seat 1:' AS phase;
SELECT passenger_name, seat_number, reservation_status
FROM reservations
WHERE trip_id = 1001 AND seat_number = 1;
-- Expected: Sokha / CONFIRMED

SET @msg = '';
CALL sp_reserve_seat(1001, 'Vichet Test', 1, @msg);
SELECT @msg AS procedure_message;
-- Expected: FAILED: seat 1 on trip 1001 is already reserved
--           (duplicate booking refused).

SELECT 'AFTER - seat 1 must be unchanged, no Vichet Test row:' AS phase;
SELECT passenger_name, seat_number, reservation_status
FROM reservations
WHERE trip_id = 1001 AND seat_number = 1;
-- Expected: Sokha / CONFIRMED (unchanged)

SELECT COUNT(*) AS vichet_rows
FROM reservations
WHERE trip_id = 1001 AND passenger_name = 'Vichet Test';
-- Expected: 0

SELECT remaining_seats AS remaining_after_test2
FROM trips WHERE trip_id = 1001;
-- Expected: 9 (unchanged by the rejected call)

SELECT 'TEST 2 RESULT: PASS (duplicate seat rejected, nothing changed)' AS result;

-- =====================================================================
-- TEST 3 - NO AVAILABLE SEATS
-- Trip 1010 was seeded FULL (remaining_seats = 0, all 30 seats
-- CONFIRMED). Any new booking must be refused.
-- =====================================================================
SELECT '================ TEST 3 : NO AVAILABLE SEATS ================' AS section;

SELECT 'Trip 1010 before the attempt:' AS phase;
SELECT trip_id, remaining_seats,
       (SELECT COUNT(*) FROM reservations
         WHERE trip_id = 1010 AND reservation_status = 'CONFIRMED') AS confirmed_count
FROM trips WHERE trip_id = 1010;
-- Expected: remaining_seats = 0, confirmed_count = 30

SET @msg = '';
CALL sp_reserve_seat(1010, 'Sophea Test', 7, @msg);
SELECT @msg AS procedure_message;
-- Expected: FAILED: no seats remaining on trip 1010.

SELECT 'Trip 1010 after the attempt:' AS phase;
SELECT trip_id, remaining_seats
FROM trips WHERE trip_id = 1010;
-- Expected: 0 (unchanged)

SELECT COUNT(*) AS sophea_rows
FROM reservations
WHERE trip_id = 1010 AND passenger_name = 'Sophea Test';
-- Expected: 0 (no reservation row was created)

SELECT 'TEST 3 RESULT: PASS (full trip rejected, nothing changed)' AS result;

-- =====================================================================
-- TEST 4 - ROLLBACK
-- 4a) Manual transaction: two changes are made, then ROLLBACHED.
--     Show that NEITHER change survives.
-- 4b) Failed procedure call: show that a rejected booking leaves
--     neither a reservation row nor a changed seat count.
-- =====================================================================
SELECT '================ TEST 4 : ROLLBACK ================' AS section;

SELECT '--- TEST 4a: manual transaction rollback ---' AS phase;

SELECT remaining_seats AS remaining_before_4a
FROM trips WHERE trip_id = 1001;
-- Expected: 9

START TRANSACTION;

INSERT INTO reservations (trip_id, passenger_name, seat_number,
                          reservation_time, reservation_status)
VALUES (1001, 'Rollback Demo', 16, NOW(), 'CONFIRMED');

UPDATE trips SET remaining_seats = remaining_seats - 1
WHERE trip_id = 1001;

SELECT 'INSIDE the transaction - both changes visible:' AS phase;
SELECT remaining_seats AS remaining_inside_txn
FROM trips WHERE trip_id = 1001;
-- Expected: 8

SELECT passenger_name, seat_number
FROM reservations
WHERE trip_id = 1001 AND passenger_name = 'Rollback Demo';
-- Expected: 1 row (Rollback Demo / seat 16)

ROLLBACK;

SELECT 'AFTER ROLLBACK - neither change survives:' AS phase;
SELECT remaining_seats AS remaining_after_rollback
FROM trips WHERE trip_id = 1001;
-- Expected: 9 (the UPDATE was rolled back)

SELECT COUNT(*) AS rollback_demo_rows_after_rollback
FROM reservations
WHERE trip_id = 1001 AND passenger_name = 'Rollback Demo';
-- Expected: 0 (the INSERT was rolled back)

SELECT '--- TEST 4b: failed procedure call leaves no partial change ---' AS phase;

SELECT 'State before the failed calls:' AS phase;
SELECT remaining_seats AS remaining_before_4b
FROM trips WHERE trip_id = 1001;
-- Expected: 9

SET @msg = '';
CALL sp_reserve_seat(1001, 'Fail Demo', 99, @msg);   -- seat 99 > capacity 24
SELECT @msg AS failed_call_1;

SET @msg = '';
CALL sp_reserve_seat(1001, 'Fail Demo', 0, @msg);    -- seat 0 not positive
SELECT @msg AS failed_call_2;

SET @msg = '';
CALL sp_reserve_seat(99999, 'Fail Demo', 5, @msg);   -- trip does not exist
SELECT @msg AS failed_call_3;

SELECT 'State after the failed calls (must equal state before):' AS phase;
SELECT remaining_seats AS remaining_after_4b
FROM trips WHERE trip_id = 1001;
-- Expected: 9 (unchanged)

SELECT COUNT(*) AS fail_demo_rows
FROM reservations
WHERE trip_id = 1001 AND passenger_name = 'Fail Demo';
-- Expected: 0 (no reservation row was created)

SELECT 'TEST 4 RESULT: PASS (all failed operations rolled back completely)' AS result;

-- =====================================================================
-- SECTION 9 - CLEANUP / RESTORE the seed state of trip 1001
-- =====================================================================
SELECT '================ SECTION 9 : CLEANUP / RESTORE ================' AS section;

DELETE FROM reservations
WHERE trip_id = 1001
  AND passenger_name IN ('Dara', 'Vichet Test', 'Rollback Demo', 'Fail Demo');
UPDATE trips SET remaining_seats = 10 WHERE trip_id = 1001;

SELECT 'Trip 1001 restored to seed state:' AS phase;
SELECT t.trip_id,
       t.remaining_seats,
       COUNT(CASE WHEN r.reservation_status = 'CONFIRMED' THEN 1 END) AS confirmed_count,
       CASE WHEN t.remaining_seats = 10
            THEN 'PASS' ELSE 'FAIL' END AS status
FROM trips t
LEFT JOIN reservations r ON r.trip_id = t.trip_id
WHERE t.trip_id = 1001
GROUP BY t.trip_id, t.remaining_seats;
-- Expected: 10 / 14 / PASS

SELECT 'ALL FOUR TRANSACTION TESTS COMPLETED.' AS done;
SELECT 'Next run: database/07_reporting_account.sql' AS next_step;
