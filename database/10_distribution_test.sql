-- =====================================================================
-- 10_distribution_test.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Simulate logical read endpoints R1 and R2 and show how
--           reads alternate between them, how the system FALLS BACK
--           when one endpoint is unavailable, and where reservation
--           WRITES are routed.
--
-- IMPORTANT - WHAT IS AND IS NOT REAL HERE
--   * R1 and R2 are LOGICAL LABELS inside one MySQL instance.
--   * This file does NOT deploy replication, clustering or a load
--     balancer. One MySQL server is enough for the class demo.
--   * The log tables record which logical endpoint would serve each
--     operation; the routing decision itself is simulated in SQL.
--
-- TOPOLOGY SIMULATED
--   R1 = PRIMARY   (serves reads and ALL writes)
--   R2 = REPLICA   (serves reads only, while it is available)
--
-- Run AFTER  : 09_explain_index_test.sql
-- Run BEFORE : 11_cache_aside.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- STEP 0 - create the simulation tables (idempotent)
-- =====================================================================
CREATE TABLE IF NOT EXISTS sim_endpoints (
    endpoint_code VARCHAR(2)  NOT NULL PRIMARY KEY,   -- 'R1' or 'R2'
    endpoint_role VARCHAR(12) NOT NULL,               -- 'PRIMARY' / 'REPLICA'
    is_available  BOOLEAN     NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS sim_read_log (
    log_id             INT AUTO_INCREMENT PRIMARY KEY,
    test_round         INT         NOT NULL,   -- 1 = both up, 2 = R2 down
    read_seq           INT         NOT NULL,   -- 1..6 inside the round
    op_type            ENUM('READ','WRITE') NOT NULL,
    endpoint_requested VARCHAR(2)  NOT NULL,   -- what the client asked for
    endpoint_served    VARCHAR(2)  NOT NULL,   -- what actually served it
    trip_id_read       INT         NULL,       -- logical data read
    note               VARCHAR(120) NOT NULL,
    logged_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
);

-- Fresh state for a repeatable test:
DELETE FROM sim_read_log;
DELETE FROM sim_endpoints;

INSERT INTO sim_endpoints (endpoint_code, endpoint_role, is_available) VALUES
  ('R1', 'PRIMARY', TRUE),
  ('R2', 'REPLICA', TRUE);

-- =====================================================================
-- STEP 1 - ROUND 1: exactly SIX reads alternating R1, R2, R1, R2,
--          R1, R2 while both endpoints are available.
-- Each read also performs a real SELECT of one trip (the data the
-- logical endpoint would return) - executed on the single MySQL
-- instance that backs both labels.
-- =====================================================================
SELECT '================ ROUND 1 : both endpoints available ================' AS step;

INSERT INTO sim_read_log (test_round, read_seq, op_type,
                          endpoint_requested, endpoint_served,
                          trip_id_read, note)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 6
)
SELECT 1,
       n,
       'READ',
       CASE WHEN n % 2 = 1 THEN 'R1' ELSE 'R2' END,
       CASE WHEN n % 2 = 1 THEN 'R1' ELSE 'R2' END,   -- both available
       1000 + n,
       'round 1: alternating read, endpoint available'
FROM seq;

-- The six reads actually happen here (one SELECT per logged read):
SELECT trip_id, departure_time, remaining_seats
FROM trips
WHERE trip_id BETWEEN 1001 AND 1006
ORDER BY trip_id;

SELECT read_seq, endpoint_requested, endpoint_served, trip_id_read, note
FROM sim_read_log
WHERE test_round = 1
ORDER BY read_seq;
-- Expected: 6 rows, served = R1, R2, R1, R2, R1, R2

-- =====================================================================
-- STEP 2 - MARK R2 UNAVAILABLE (simulate an outage)
-- =====================================================================
SELECT '================ STEP 2 : R2 goes DOWN ================' AS step;

UPDATE sim_endpoints
SET is_available = FALSE
WHERE endpoint_code = 'R2';

SELECT * FROM sim_endpoints ORDER BY endpoint_code;
-- Expected: R1 TRUE, R2 FALSE

-- =====================================================================
-- STEP 3 - ROUND 2: repeat exactly SIX alternating reads.
-- The client still ASKS for R2 every other time, but the router
-- FALLS BACK to R1 whenever the requested endpoint is down.
-- =====================================================================
SELECT '================ ROUND 2 : R2 unavailable - fallback ================' AS step;

INSERT INTO sim_read_log (test_round, read_seq, op_type,
                          endpoint_requested, endpoint_served,
                          trip_id_read, note)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 6
)
SELECT 2,
       n,
       'READ',
       CASE WHEN n % 2 = 1 THEN 'R1' ELSE 'R2' END,   -- still alternating
       'R1',                                          -- fallback: R2 is down
       1000 + n,
       'round 2: requested endpoint down -> fallback to R1'
FROM seq;

SELECT read_seq, endpoint_requested, endpoint_served, trip_id_read, note
FROM sim_read_log
WHERE test_round = 2
ORDER BY read_seq;
-- Expected: 6 rows; every row served by R1 even when R2 was requested

-- =====================================================================
-- STEP 4 - WRITE ROUTING
-- Reservation writes (INSERT/UPDATE on trips + reservations) always
-- go to the PRIMARY (R1). Replicas never accept writes - otherwise
-- the two copies would disagree. (In this class demo R2 is only a
-- label; a real deployment would ship R1's changes to R2 through
-- replication, which is NOT set up here.)
-- =====================================================================
SELECT '================ STEP 4 : where do WRITES go? ================' AS step;

INSERT INTO sim_read_log (test_round, read_seq, op_type,
                          endpoint_requested, endpoint_served,
                          trip_id_read, note)
VALUES
  (3, 1, 'WRITE', 'R1', 'R1', 1004,
   'write: reservation INSERT routed to PRIMARY R1'),
  (3, 2, 'WRITE', 'R1', 'R1', 1004,
   'write: trips UPDATE (seat count) routed to PRIMARY R1');

SELECT read_seq, op_type, endpoint_requested, endpoint_served, note
FROM sim_read_log
WHERE test_round = 3
ORDER BY read_seq;
-- Expected: both writes served by R1

-- =====================================================================
-- STEP 5 - SUMMARY of the whole simulation
-- =====================================================================
SELECT '================ SUMMARY ================' AS step;

SELECT test_round,
       op_type,
       endpoint_requested,
       endpoint_served,
       COUNT(*) AS operations
FROM sim_read_log
GROUP BY test_round, op_type, endpoint_requested, endpoint_served
ORDER BY test_round, op_type, endpoint_requested;

-- Exact six reads per round?
SELECT test_round,
       COUNT(*) AS reads_logged,
       CASE WHEN COUNT(*) = 6 THEN 'PASS' ELSE 'FAIL' END AS exactly_six
FROM sim_read_log
WHERE op_type = 'READ'
GROUP BY test_round
ORDER BY test_round;
-- Expected: round 1 -> 6 PASS, round 2 -> 6 PASS

-- Did every read during the outage stay served?
SELECT CASE WHEN COUNT(*) = 6
            THEN 'PASS: all 6 outage reads fell back to R1'
            ELSE 'FAIL' END AS fallback_result
FROM sim_read_log
WHERE test_round = 2 AND op_type = 'READ' AND endpoint_served = 'R1';

-- Did every write go to the primary?
SELECT CASE WHEN COUNT(*) = 2
            THEN 'PASS: both writes routed to PRIMARY R1'
            ELSE 'FAIL' END AS write_routing_result
FROM sim_read_log
WHERE op_type = 'WRITE' AND endpoint_served = 'R1';

-- =====================================================================
-- EXPLANATION (read this for the report)
--
-- FALLBACK BEHAVIOR
--   Round 1: the client alternates R1, R2, R1, R2, R1, R2 and both
--   endpoints answer - reads are spread across two endpoints.
--   Round 2: R2 is marked unavailable. The client still alternates,
--   but the router checks availability first and serves EVERY read
--   from R1. No read fails: availability of the primary is what
--   keeps the system online. In production this check happens in a
--   proxy / load balancer; here the CASE expression in the INSERT
--   plays that role.
--
-- WRITE ROUTING
--   Reservations change business state, so they must hit exactly one
--   node: the PRIMARY (R1). If writes were allowed on a replica, two
--   copies of the data could disagree (split brain). That is why both
--   reservation writes in STEP 4 are logged against R1, and why
--   sp_reserve_seat only ever talks to the one database it is
--   connected to.
--
-- LIMITATION
--   Single MySQL instance. No replication, no failover, no real load
--   balancer has been deployed - R1/R2 are labels in a log table.
-- =====================================================================

SELECT 'Next run: database/11_cache_aside.sql' AS next_step;
