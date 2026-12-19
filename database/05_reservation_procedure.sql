-- =====================================================================
-- 05_reservation_procedure.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Create the stored procedure that books one seat safely.
--
--   PROCEDURE : sp_reserve_seat(p_trip_id, p_passenger_name,
--                               p_seat_number, OUT p_message)
--
-- WHAT IT DOES, IN ORDER:
--    1. Validates the three input parameters.
--    2. Checks that the trip exists (locked row read).
--    3. Checks that the trip is open for reservations (SCHEDULED).
--    4. Checks that the assigned shuttle is ACTIVE.
--    5. Checks that seat_number is within 1 .. shuttle capacity.
--    6. Verifies remaining_seats > 0 (checked while the trip row lock
--       is held, so the value is always fresh).
--    7. Locks any existing reservation row for that (trip, seat) and
--       rejects the call if the seat is already CONFIRMED.
--    8. (The trip row lock from step 2 keeps concurrent callers for
--       the same trip serialised - no race can over-sell the trip or
--       double-book one seat.)
--    9. Inserts the reservation - OR, if a CANCELLED record already
--       exists for that seat, flips it back to CONFIRMED (rebooking).
--   10. Decrements remaining_seats with a "never below 0" guard.
--   11. COMMITs on success.
--   12. ROLLBACKs on any failure (nothing is half-applied).
--   13. Returns a clear message in the OUT parameter p_message.
--
-- HOW THE UNIQUE CONSTRAINT AND THE TRANSACTION WORK TOGETHER:
--   * The UNIQUE (trip_id, seat_number) constraint is the DATABASE's
--     final guarantee: even if some other program tried to insert the
--     same seat directly, InnoDB would reject it with error 1062 and
--     the handler would roll back.
--   * The transaction + SELECT ... FOR UPDATE lock is the CONCURRENCY
--     guarantee: two students pressing "Reserve" at the same time on
--     the same trip queue up on the trip row, so the second caller
--     sees the updated remaining_seats and is rejected correctly if
--     the trip became full.
--   * Together: the lock prevents the race, the constraint catches
--     anything that slips past the procedure.
--
-- CANCELLED SEATS / REBOOKING STRATEGY:
--   There is exactly ONE record per (trip, seat) thanks to the UNIQUE
--   constraint. A CANCELLED record does not occupy the seat (it is not
--   counted as CONFIRMED and remaining_seats was refunded when it was
--   cancelled). Re-booking that seat simply flips the same record back
--   to CONFIRMED for the new passenger - safe, atomic, no constraint
--   violation possible.
--
-- CACHE RULE:
--   This procedure reads ONLY trips / shuttles / reservations.
--   It NEVER reads trip_lookup_cache - cached data must never be the
--   source of truth for a write.
--
-- HOW TO CALL (always OUTSIDE an explicit transaction):
--   SET @msg = '';
--   CALL sp_reserve_seat(1001, 'Dara', 3, @msg);
--   SELECT @msg AS result;
--
-- Run AFTER  : 04_constraints_indexes.sql
-- Run BEFORE : 06_transaction_tests.sql
-- MySQL      : 8.4 compatible (uses DELIMITER, SIGNAL-free design:
--              all failures are reported through p_message)
-- =====================================================================

USE a02_campus_shuttle;

DROP PROCEDURE IF EXISTS sp_reserve_seat;

DELIMITER $$

CREATE PROCEDURE sp_reserve_seat(
    IN  p_trip_id        INT,
    IN  p_passenger_name VARCHAR(120),
    IN  p_seat_number    INT,
    OUT p_message        VARCHAR(300)
)
proc_body: BEGIN

    DECLARE v_trip_status    VARCHAR(20)  DEFAULT NULL;
    DECLARE v_remaining      INT          DEFAULT NULL;
    DECLARE v_capacity       INT          DEFAULT NULL;
    DECLARE v_shuttle_status VARCHAR(20)  DEFAULT NULL;
    DECLARE v_res_status     VARCHAR(20)  DEFAULT NULL;
    DECLARE v_reservation_id INT          DEFAULT NULL;
    DECLARE v_sql_error      VARCHAR(200) DEFAULT '';

    -- ------------------------------------------------------------
    -- Safety net: ANY unexpected SQL error (including the unique
    -- constraint firing with error 1062) rolls back the whole
    -- transaction and reports the reason.
    -- ------------------------------------------------------------
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_sql_error = MESSAGE_TEXT;
        ROLLBACK;
        SET p_message = CONCAT('ERROR: unexpected database error - ', v_sql_error);
    END;

    SET p_message = 'FAILED: procedure did not complete.';

    -- This procedure owns the transaction. Callers must NOT already
    -- be inside an explicit START TRANSACTION (MySQL would silently
    -- commit that transaction when we call START TRANSACTION here).
    START TRANSACTION;

    -- ============================================================
    -- 1) INPUT VALIDATION
    -- ============================================================
    IF p_trip_id IS NULL OR p_trip_id <= 0 THEN
        ROLLBACK;
        SET p_message = 'FAILED: p_trip_id must be a positive number.';
        LEAVE proc_body;
    END IF;

    IF p_passenger_name IS NULL OR TRIM(p_passenger_name) = '' THEN
        ROLLBACK;
        SET p_message = 'FAILED: passenger name must not be empty.';
        LEAVE proc_body;
    END IF;

    IF p_seat_number IS NULL OR p_seat_number <= 0 THEN
        ROLLBACK;
        SET p_message = 'FAILED: seat_number must be a positive number.';
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 2) + 7) FIND THE TRIP AND LOCK IT (SELECT ... FOR UPDATE).
    -- The lock serialises concurrent reservations for this trip.
    -- The JOIN also gives us shuttle capacity and shuttle status.
    -- ============================================================
    SELECT t.trip_status,
           t.remaining_seats,
           s.total_capacity,
           s.shuttle_status
    INTO   v_trip_status,
           v_remaining,
           v_capacity,
           v_shuttle_status
    FROM trips t
    JOIN shuttles s ON s.shuttle_id = t.shuttle_id
    WHERE t.trip_id = p_trip_id
    FOR UPDATE;

    -- SELECT INTO found no row -> variables stay NULL.
    IF v_trip_status IS NULL THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: trip ', p_trip_id, ' does not exist.');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 3) IS THE TRIP OPEN FOR RESERVATIONS?
    -- ============================================================
    IF v_trip_status <> 'SCHEDULED' THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: trip ', p_trip_id,
                               ' is not open for reservations (status: ',
                               v_trip_status, ').');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 4) IS THE SHUTTLE ACTIVE?
    -- ============================================================
    IF v_shuttle_status <> 'ACTIVE' THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: shuttle is not ACTIVE (status: ',
                               v_shuttle_status, '). Reservation refused.');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 5) IS THE SEAT NUMBER VALID FOR THIS SHUTTLE?
    -- ============================================================
    IF p_seat_number > v_capacity THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: seat_number ', p_seat_number,
                               ' is outside the valid range 1..', v_capacity, '.');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 6) ARE SEATS LEFT?  (checked AFTER the trip lock, so the value
    --    is fresh even under concurrency; never goes below 0)
    --    A full trip is rejected here, before anything else.
    -- ============================================================
    IF v_remaining <= 0 THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: no seats remaining on trip ',
                               p_trip_id, '.');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 7) DOES A RESERVATION RECORD FOR THIS SEAT ALREADY EXIST?
    -- Lock that row too, so a concurrent rebooking of the same
    -- seat waits here instead of racing us.
    -- ============================================================
    SELECT r.reservation_status,
           r.reservation_id
    INTO   v_res_status,
           v_reservation_id
    FROM reservations r
    WHERE r.trip_id = p_trip_id
      AND r.seat_number = p_seat_number
    FOR UPDATE;

    IF v_res_status = 'CONFIRMED' THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: seat ', p_seat_number, ' on trip ',
                               p_trip_id, ' is already reserved (duplicate booking refused).');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 9) WRITE THE RESERVATION
    --    * no record yet              -> INSERT a new CONFIRMED row
    --    * record exists, CANCELLED   -> flip it back to CONFIRMED
    --                                    (rebooking strategy)
    -- ============================================================
    IF v_res_status = 'CANCELLED' THEN
        UPDATE reservations
        SET passenger_name     = TRIM(p_passenger_name),
            reservation_status = 'CONFIRMED',
            reservation_time   = NOW()
        WHERE trip_id     = p_trip_id
          AND seat_number = p_seat_number;
        -- v_reservation_id was read in step 6 above.
    ELSE
        INSERT INTO reservations (trip_id, passenger_name, seat_number,
                                  reservation_time, reservation_status)
        VALUES (p_trip_id, TRIM(p_passenger_name), p_seat_number,
                NOW(), 'CONFIRMED');
        SET v_reservation_id = LAST_INSERT_ID();
    END IF;

    -- ============================================================
    -- 10) DECREASE remaining_seats - guarded so it can never drop
    --     below zero (belt and braces on top of the CHECK).
    -- ============================================================
    UPDATE trips
    SET remaining_seats = remaining_seats - 1
    WHERE trip_id = p_trip_id
      AND remaining_seats > 0;

    IF ROW_COUNT() <> 1 THEN
        ROLLBACK;
        SET p_message = CONCAT('FAILED: seat count could not be updated for trip ',
                               p_trip_id, ' - all changes rolled back.');
        LEAVE proc_body;
    END IF;

    -- ============================================================
    -- 11) SUCCESS -> COMMIT both changes together:
    --     the reservation row AND the seat counter.
    -- ============================================================
    COMMIT;

    SET p_message = CONCAT('SUCCESS: reservation #', v_reservation_id,
                           ' confirmed for ', TRIM(p_passenger_name),
                           ' - trip ', p_trip_id, ', seat ', p_seat_number,
                           '; remaining seats now ', v_remaining - 1, '.');

END$$

DELIMITER ;

-- =====================================================================
-- VERIFICATION - the procedure exists
-- =====================================================================
SELECT '--- Procedure created ---' AS check_group;

SELECT routine_name, routine_type, dtd_identifier AS return_or_param_type
FROM information_schema.ROUTINES
WHERE routine_schema = 'a02_campus_shuttle'
  AND routine_name = 'sp_reserve_seat';

-- =====================================================================
-- SMOKE TEST 1 - a successful reservation, then undo it so the seed
-- state is preserved for the tests in 06.
-- =====================================================================
SELECT '--- Smoke test: book seat 7 on empty trip 1004, then undo ---' AS check_group;

SELECT remaining_seats AS remaining_before
FROM trips WHERE trip_id = 1004;

SET @msg = '';
CALL sp_reserve_seat(1004, 'Smoke Test Passenger', 7, @msg);
SELECT @msg AS result;

SELECT remaining_seats AS remaining_after
FROM trips WHERE trip_id = 1004;
-- Expected: 24 -> 23

-- Undo (keeps 02_seed_data.sql verification true):
DELETE FROM reservations
WHERE trip_id = 1004 AND passenger_name = 'Smoke Test Passenger';
UPDATE trips SET remaining_seats = 24 WHERE trip_id = 1004;

SELECT remaining_seats AS remaining_restored
FROM trips WHERE trip_id = 1004;
-- Expected: 24

-- =====================================================================
-- SMOKE TEST 2 - rebooking a CANCELLED seat (trip 1001, seat 20 is
-- the cancelled seed record), then restore it.
-- =====================================================================
SELECT '--- Smoke test: rebook cancelled seat 20 on trip 1001, then undo ---' AS check_group;

SELECT reservation_status AS seat_20_before
FROM reservations WHERE trip_id = 1001 AND seat_number = 20;
-- Expected: CANCELLED

SET @msg = '';
CALL sp_reserve_seat(1001, 'Rebook Smoke Test', 20, @msg);
SELECT @msg AS result;
-- Expected: SUCCESS ... seat 20 ... remaining seats now 9

SELECT reservation_status AS seat_20_after,
       passenger_name     AS passenger_after
FROM reservations WHERE trip_id = 1001 AND seat_number = 20;
-- Expected: CONFIRMED / 'Rebook Smoke Test' (same row reused, no new row)

SELECT remaining_seats AS remaining_after_rebook
FROM trips WHERE trip_id = 1001;
-- Expected: 9

-- Undo (restore the cancelled seed record):
UPDATE reservations
SET passenger_name     = 'Seyha',
    reservation_status = 'CANCELLED',
    reservation_time   = '2026-01-04 10:14:00'
WHERE trip_id = 1001 AND seat_number = 20;
UPDATE trips SET remaining_seats = 10 WHERE trip_id = 1001;

SELECT reservation_status AS seat_20_restored,
       remaining_seats     AS remaining_restored
FROM reservations r JOIN trips t ON t.trip_id = r.trip_id
WHERE r.trip_id = 1001 AND r.seat_number = 20;
-- Expected: CANCELLED / 10

SELECT 'Next run: database/06_transaction_tests.sql' AS next_step;
