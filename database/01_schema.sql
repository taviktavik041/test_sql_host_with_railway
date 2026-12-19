-- =====================================================================
-- 01_schema.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Create the project database and ALL FIVE tables with their
--           primary keys, foreign keys, NOT NULL / UNIQUE / CHECK
--           constraints.
--
-- Database : a02_campus_shuttle
-- Engine   : InnoDB (required: supports FKs, row locks, transactions)
-- Charset  : utf8mb4
-- MySQL    : 8.4 compatible
--
-- Tables created:
--   1. routes              - shuttle routes (origin / destination)
--   2. shuttles            - shuttle vehicles and capacity
--   3. trips               - one departure of a shuttle on a route
--   4. reservations        - one seat booked on one trip
--   5. trip_lookup_cache   - Cache-Aside simulation (NOT source of truth)
--
-- NOTE (cross-table rule):
--   MySQL CHECK constraints CANNOT reference other tables, so the rule
--   "trips.remaining_seats <= shuttle capacity" and the rule
--   "reservations.seat_number <= shuttle capacity" are enforced by
--   triggers created in 04_constraints_indexes.sql.
--   Inside this file we add every constraint that can be expressed
--   declaratively on a single table.
--
-- Run AFTER  : 00_reset_database.sql (optional)
-- Run BEFORE : 02_seed_data.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- Database
-- ---------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS a02_campus_shuttle
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;

USE a02_campus_shuttle;

-- =====================================================================
-- TABLE 1 - routes
-- A route is a fixed path the university shuttle drives.
-- =====================================================================
CREATE TABLE routes (
  route_id       INT          NOT NULL AUTO_INCREMENT,
  route_name     VARCHAR(150) NOT NULL,
  start_location VARCHAR(100) NOT NULL,
  end_location   VARCHAR(100) NOT NULL,
  created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (route_id)
) ENGINE = InnoDB;

-- =====================================================================
-- TABLE 2 - shuttles
-- A shuttle is a vehicle with a fixed seat capacity.
-- shuttle_status: ACTIVE | MAINTENANCE | INACTIVE
-- =====================================================================
CREATE TABLE shuttles (
  shuttle_id     INT          NOT NULL AUTO_INCREMENT,
  plate_number   VARCHAR(30)  NOT NULL,
  total_capacity INT          NOT NULL,
  shuttle_status ENUM('ACTIVE','MAINTENANCE','INACTIVE') NOT NULL DEFAULT 'ACTIVE',
  created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (shuttle_id),
  UNIQUE KEY uq_shuttles_plate (plate_number),
  -- Capacity must always be a positive number.
  CONSTRAINT chk_shuttles_capacity_positive
    CHECK (total_capacity > 0)
) ENGINE = InnoDB;

-- =====================================================================
-- TABLE 3 - trips
-- One scheduled departure. remaining_seats is a fast counter that must
-- always equal: shuttle capacity - number of CONFIRMED reservations.
-- (verified by 13_verification.sql)
-- =====================================================================
CREATE TABLE trips (
  trip_id         INT       NOT NULL AUTO_INCREMENT,
  route_id        INT       NOT NULL,
  shuttle_id      INT       NOT NULL,
  departure_time  DATETIME  NOT NULL,
  remaining_seats INT       NOT NULL,
  trip_status     ENUM('SCHEDULED','IN_PROGRESS','COMPLETED','CANCELLED')
                    NOT NULL DEFAULT 'SCHEDULED',
  created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (trip_id),
  CONSTRAINT fk_trips_route
    FOREIGN KEY (route_id) REFERENCES routes (route_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_trips_shuttle
    FOREIGN KEY (shuttle_id) REFERENCES shuttles (shuttle_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  -- Seats can never go negative (0 = trip is full).
  CONSTRAINT chk_trips_remaining_nonnegative
    CHECK (remaining_seats >= 0)
  -- remaining_seats <= shuttle capacity is a CROSS-TABLE rule;
  -- it is enforced by trigger trg_trips_capacity_check (see 04).
) ENGINE = InnoDB;

-- =====================================================================
-- TABLE 4 - reservations
-- One seat booking on one trip.
--
-- UNIQUE(trip_id, seat_number)  = a seat can only ever have ONE
-- reservation record per trip. A CANCELLED reservation therefore does
-- not block the seat forever: the record is simply flipped back to
-- CONFIRMED when the seat is re-booked (handled by sp_reserve_seat in
-- 05_reservation_procedure.sql). While it is CANCELLED it is NOT
-- counted as occupied, so the seat is free to sell again.
-- =====================================================================
CREATE TABLE reservations (
  reservation_id     INT       NOT NULL AUTO_INCREMENT,
  trip_id            INT       NOT NULL,
  passenger_name     VARCHAR(120) NOT NULL,
  seat_number        INT       NOT NULL,
  reservation_time   DATETIME  NOT NULL DEFAULT CURRENT_TIMESTAMP,
  reservation_status ENUM('CONFIRMED','CANCELLED') NOT NULL DEFAULT 'CONFIRMED',
  PRIMARY KEY (reservation_id),
  CONSTRAINT fk_reservations_trip
    FOREIGN KEY (trip_id) REFERENCES trips (trip_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  -- A seat number must be a positive integer.
  CONSTRAINT chk_reservations_seat_positive
    CHECK (seat_number > 0),
  -- One record per (trip, seat): the database-level guard that makes
  -- double-booking impossible even under concurrent requests.
  CONSTRAINT uq_reservations_trip_seat
    UNIQUE (trip_id, seat_number)
  -- seat_number <= shuttle capacity is a CROSS-TABLE rule;
  -- enforced by trigger trg_reservations_seat_valid (see 04).
) ENGINE = InnoDB;

-- =====================================================================
-- TABLE 5 - trip_lookup_cache
-- SQL simulation of the team's selected system-design concept:
-- CACHE-ASIDE CACHING.
--
-- WHY IS THE CACHE SEPARATE FROM THE BUSINESS TABLES?
--   1. Source of truth : reservations and seat availability are only
--      ever read/written from trips + reservations. The cache is a
--      disposable copy that can be deleted and rebuilt at any time.
--   2. Different life cycle : the cache rows expire (expires_at) and
--      are invalidated whenever the underlying trip/route changes.
--      Business rows do not expire.
--   3. Different consistency needs : the business tables use strict
--      transactions; the cache is eventually consistent by design and
--      must NEVER be trusted for writes or availability decisions.
--   4. Performance : lookups that only need route name + departure
--      time can be served from one small table without joining trips
--      and routes.
--
-- There is deliberately NO foreign key to trips(trip_id): cache rows
-- may outlive or pre-date the rows they describe and must not block
-- business-table maintenance.
-- =====================================================================
CREATE TABLE trip_lookup_cache (
  trip_id        INT          NOT NULL,
  route_name     VARCHAR(150) NULL,
  departure_time DATETIME     NULL,
  cached_at      DATETIME     NULL,
  expires_at     DATETIME     NULL,
  PRIMARY KEY (trip_id)
) ENGINE = InnoDB;

-- =====================================================================
-- VERIFICATION - confirm everything was created
-- =====================================================================
SELECT 'Tables created' AS step;

SELECT table_name,
       engine,
       table_rows
FROM information_schema.tables
WHERE table_schema = 'a02_campus_shuttle'
ORDER BY table_name;
-- Expected: routes, shuttles, trips, trip_lookup_cache, reservations (5 rows)

SELECT table_name,
       column_name,
       column_key,
       extra
FROM information_schema.columns
WHERE table_schema = 'a02_campus_shuttle'
  AND column_key IN ('PRI', 'UNI')
ORDER BY table_name, ordinal_position;

SELECT 'Next run: database/02_seed_data.sql' AS next_step;
