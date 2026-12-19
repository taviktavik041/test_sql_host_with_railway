-- =====================================================================
-- 04_constraints_indexes.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Create and VERIFY the constraints that cannot be declared
--           inside 01_schema.sql, and add the useful secondary indexes.
--
--   1. Verify foreign keys              (information_schema)
--   2. Verify the unique seat constraint (one record per trip+seat)
--   3. Verify CHECK constraints
--   4. Create the CROSS-TABLE rules as triggers:
--        - trips.remaining_seats   <= shuttle total_capacity
--        - reservations.seat_number within 1..shuttle total_capacity
--      (MySQL CHECK constraints cannot reference other tables, so
--       these two business rules need triggers.)
--   5. Test the triggers (expected failures are shown as PASS)
--   6. Create the secondary indexes and explain what each one is for
--
-- INDEXES DELIBERATELY NOT CREATED HERE:
--   trips(departure_time) is created in 09_explain_index_test.sql so
--   that the EXPLAIN before/after comparison has a real "before" state.
--   Foreign keys auto-create indexes (documented below), so we do not
--   duplicate them.
--
-- Run AFTER  : 03_generate_sample_data.sql
-- Run BEFORE : 05_reservation_procedure.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- PART 1 - VERIFY FOREIGN KEYS
-- Expected: exactly 3 rows
--   trips        -> routes      (route_id)
--   trips        -> shuttles    (shuttle_id)
--   reservations -> trips       (trip_id)
-- =====================================================================
SELECT '--- PART 1: foreign keys ---' AS check_group;

SELECT kcu.table_name,
       kcu.column_name,
       kcu.referenced_table_name,
       kcu.referenced_column_name,
       kcu.constraint_name
FROM information_schema.KEY_COLUMN_USAGE kcu
WHERE kcu.table_schema = 'a02_campus_shuttle'
  AND kcu.referenced_table_name IS NOT NULL
ORDER BY kcu.table_name, kcu.ordinal_position;
-- Expected: 3 rows (fk_trips_route, fk_trips_shuttle, fk_reservations_trip)

-- =====================================================================
-- PART 2 - VERIFY THE UNIQUE SEAT CONSTRAINT
-- Expected: one non-unique=0 index named uq_reservations_trip_seat
--           covering (trip_id, seat_number)
-- =====================================================================
SELECT '--- PART 2: unique seat constraint ---' AS check_group;

SELECT table_name,
       index_name,
       non_unique,
       seq_in_index,
       column_name
FROM information_schema.STATISTICS
WHERE table_schema = 'a02_campus_shuttle'
  AND table_name = 'reservations'
  AND non_unique = 0
ORDER BY index_name, seq_in_index;

SELECT '--- PART 2b: duplicate CONFIRMED seats (must be 0) ---' AS check_group;

SELECT COUNT(*) AS duplicate_confirmed_seats
FROM (
    SELECT trip_id, seat_number
    FROM reservations
    WHERE reservation_status = 'CONFIRMED'
    GROUP BY trip_id, seat_number
    HAVING COUNT(*) > 1
) d;
-- Expected: 0

-- =====================================================================
-- PART 3 - VERIFY CHECK CONSTRAINTS
-- Expected: chk_shuttles_capacity_positive,
--           chk_trips_remaining_nonnegative,
--           chk_reservations_seat_positive
-- =====================================================================
SELECT '--- PART 3: check constraints ---' AS check_group;

SELECT tc.table_name, tc.constraint_name, cc.check_clause
FROM information_schema.TABLE_CONSTRAINTS tc
JOIN information_schema.CHECK_CONSTRAINTS cc
  ON cc.constraint_schema = tc.constraint_schema
 AND cc.constraint_name   = tc.constraint_name
WHERE tc.constraint_schema = 'a02_campus_shuttle'
  AND tc.constraint_type = 'CHECK'
ORDER BY tc.table_name;

-- =====================================================================
-- PART 4 - CROSS-TABLE RULES AS TRIGGERS
-- =====================================================================
SELECT '--- PART 4: creating triggers ---' AS check_group;

DROP TRIGGER IF EXISTS trg_trips_capacity_check;
DROP TRIGGER IF EXISTS trg_trips_capacity_check_upd;
DROP TRIGGER IF EXISTS trg_reservations_seat_valid;
DROP TRIGGER IF EXISTS trg_reservations_seat_valid_upd;

DELIMITER $$

-- Rule A (INSERT): a new trip's remaining_seats may never exceed the
-- capacity of the shuttle assigned to it.
CREATE TRIGGER trg_trips_capacity_check
BEFORE INSERT ON trips
FOR EACH ROW
BEGIN
    DECLARE v_capacity INT;
    SELECT total_capacity INTO v_capacity
    FROM shuttles
    WHERE shuttle_id = NEW.shuttle_id;

    IF v_capacity IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'trips_capacity_check: shuttle_id does not exist';
    END IF;

    IF NEW.remaining_seats > v_capacity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'trips_capacity_check: remaining_seats exceeds shuttle capacity';
    END IF;
END$$

-- Rule A (UPDATE): same rule when a trip's shuttle or seat count changes.
CREATE TRIGGER trg_trips_capacity_check_upd
BEFORE UPDATE ON trips
FOR EACH ROW
BEGIN
    DECLARE v_capacity INT;
    SELECT total_capacity INTO v_capacity
    FROM shuttles
    WHERE shuttle_id = NEW.shuttle_id;

    IF v_capacity IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'trips_capacity_check: shuttle_id does not exist';
    END IF;

    IF NEW.remaining_seats > v_capacity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'trips_capacity_check: remaining_seats exceeds shuttle capacity';
    END IF;
END$$

-- Rule B (INSERT): seat_number must be between 1 and the capacity of
-- the shuttle that serves the reservation's trip.
CREATE TRIGGER trg_reservations_seat_valid
BEFORE INSERT ON reservations
FOR EACH ROW
BEGIN
    DECLARE v_capacity INT;
    SELECT s.total_capacity INTO v_capacity
    FROM trips t
    JOIN shuttles s ON s.shuttle_id = t.shuttle_id
    WHERE t.trip_id = NEW.trip_id;

    IF v_capacity IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'seat_valid_check: trip_id does not exist';
    END IF;

    IF NEW.seat_number < 1 OR NEW.seat_number > v_capacity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'seat_valid_check: seat_number is outside 1..shuttle capacity';
    END IF;
END$$

-- Rule B (UPDATE): same rule when a reservation's seat or trip changes.
CREATE TRIGGER trg_reservations_seat_valid_upd
BEFORE UPDATE ON reservations
FOR EACH ROW
BEGIN
    DECLARE v_capacity INT;
    SELECT s.total_capacity INTO v_capacity
    FROM trips t
    JOIN shuttles s ON s.shuttle_id = t.shuttle_id
    WHERE t.trip_id = NEW.trip_id;

    IF v_capacity IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'seat_valid_check: trip_id does not exist';
    END IF;

    IF NEW.seat_number < 1 OR NEW.seat_number > v_capacity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'seat_valid_check: seat_number is outside 1..shuttle capacity';
    END IF;
END$$

DELIMITER ;

SELECT trigger_name, event_object_table, action_timing, event_manipulation
FROM information_schema.TRIGGERS
WHERE trigger_schema = 'a02_campus_shuttle'
ORDER BY trigger_name;
-- Expected: 4 rows

-- =====================================================================
-- PART 5 - TEST THE TRIGGERS
-- Deliberately invalid statements must be REJECTED. Each test is run
-- inside a transaction that is always rolled back, and the error is
-- caught by the procedure, so this file leaves no data behind and
-- never stops with a client error.
-- Expected output: three PASS rows.
-- =====================================================================
DELIMITER $$

CREATE PROCEDURE tmp_test_triggers()
BEGIN
    DECLARE v_error_occurred INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION SET v_error_occurred = 1;

    START TRANSACTION;

    -- TEST A: remaining_seats (999) > shuttle 1 capacity (24) -> must fail
    SET v_error_occurred = 0;
    INSERT INTO trips (route_id, shuttle_id, departure_time, remaining_seats, trip_status)
    VALUES (1, 1, '2026-06-01 08:00:00', 999, 'SCHEDULED');
    SELECT IF(v_error_occurred = 1, 'PASS', 'FAIL') AS test_a_over_capacity_rejected,
           'insert trip with 999 remaining seats on a 24-seat shuttle' AS details;

    -- TEST B: seat_number 99 > shuttle capacity -> must fail
    SET v_error_occurred = 0;
    INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_status)
    VALUES (1001, 'Trigger Test', 99, 'CONFIRMED');
    SELECT IF(v_error_occurred = 1, 'PASS', 'FAIL') AS test_b_invalid_seat_rejected,
           'insert seat 99 on trip 1001 (shuttle capacity 24)' AS details;

    -- TEST C: seat_number 0 -> must fail (CHECK constraint)
    SET v_error_occurred = 0;
    INSERT INTO reservations (trip_id, passenger_name, seat_number, reservation_status)
    VALUES (1001, 'Trigger Test', 0, 'CONFIRMED');
    SELECT IF(v_error_occurred = 1, 'PASS', 'FAIL') AS test_c_zero_seat_rejected,
           'insert seat 0 (CHECK seat_number > 0)' AS details;

    -- TEST D: a VALID trip insert must succeed (proves triggers do not
    -- block legal data). Rolled back with the transaction below.
    SET v_error_occurred = 0;
    INSERT INTO trips (route_id, shuttle_id, departure_time, remaining_seats, trip_status)
    VALUES (1, 1, '2026-06-02 08:00:00', 24, 'SCHEDULED');
    SELECT IF(v_error_occurred = 0, 'PASS', 'FAIL') AS test_d_valid_trip_accepted,
           'insert trip with remaining_seats = 24 = capacity' AS details;

    ROLLBACK;
END$$

DELIMITER ;

CALL tmp_test_triggers();
DROP PROCEDURE tmp_test_triggers;

-- Confirm nothing was left behind:
SELECT COUNT(*) AS leftover_test_rows
FROM trips
WHERE departure_time >= '2026-06-01';
-- Expected: 0

-- =====================================================================
-- PART 6 - SECONDARY INDEXES
-- Each index is created only if it does not already exist, so this
-- file can be re-run safely.
-- =====================================================================
SELECT '--- PART 6: secondary indexes ---' AS check_group;

-- Index 1: trips (trip_status, departure_time)
-- Used by: "list all SCHEDULED trips from today onwards" style queries
--          (filter on trip_status + range on departure_time).
SET @sql = (
    SELECT IF(COUNT(*) = 0,
        'CREATE INDEX idx_trips_status_departure ON trips (trip_status, departure_time)',
        'SELECT ''idx_trips_status_departure already exists'' AS note')
    FROM information_schema.STATISTICS
    WHERE table_schema = 'a02_campus_shuttle'
      AND table_name = 'trips'
      AND index_name = 'idx_trips_status_departure'
);
PREPARE s FROM @sql; EXECUTE s; DEALLOCATE PREPARE s;

-- Index 2: reservations (passenger_name)
-- Used by: "find all bookings of one student" style queries.
SET @sql = (
    SELECT IF(COUNT(*) = 0,
        'CREATE INDEX idx_reservations_passenger ON reservations (passenger_name)',
        'SELECT ''idx_reservations_passenger already exists'' AS note')
    FROM information_schema.STATISTICS
    WHERE table_schema = 'a02_campus_shuttle'
      AND table_name = 'reservations'
      AND index_name = 'idx_reservations_passenger'
);
PREPARE s FROM @sql; EXECUTE s; DEALLOCATE PREPARE s;

-- Show every index that exists now.
SELECT table_name,
       index_name,
       non_unique,
       GROUP_CONCAT(column_name ORDER BY seq_in_index) AS columns
FROM information_schema.STATISTICS
WHERE table_schema = 'a02_campus_shuttle'
GROUP BY table_name, index_name, non_unique
ORDER BY table_name, index_name;

-- Explanation of what EXISTS (do not add duplicates of these):
--   * PRIMARY keys on every table.
--   * uq_shuttles_plate            - UNIQUE plate number.
--   * uq_reservations_trip_seat    - UNIQUE (trip_id, seat_number).
--   * InnoDB automatically creates an index for every FOREIGN KEY
--     column that has no suitable index yet:
--       trips(route_id), trips(shuttle_id), reservations(trip_id).
--   * idx_trips_status_departure   - created above  (index 1)
--   * idx_reservations_passenger   - created above  (index 2)
--   * idx_trips_departure_time     - created in 09_explain_index_test.sql
--     on purpose, so that file can show EXPLAIN before and after.

SELECT 'Next run: database/05_reservation_procedure.sql' AS next_step;
