-- =====================================================================
-- 09_explain_index_test.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Show, with REAL EXPLAIN output, how a secondary index on
--           trips(departure_time) changes the query plan of the
--           date-range report used in 08_report_query.sql.
--
-- METHOD (the same query and the same data set for both runs):
--   1. Drop the index if it already exists (so the "BEFORE" state is
--      always real, even when this file is re-run).
--   2. Run EXPLAIN  -> capture the plan WITHOUT the index.
--   3. Create the index idx_trips_departure_time.
--   4. Run EXPLAIN  -> capture the plan WITH the index.
--   5. Compare the outputs honestly (type, possible_keys, key, rows,
--      Extra). No execution times are invented: EXPLAIN does not
--      print timings, so we only claim what the plan itself shows.
--
-- Run AFTER  : 08_report_query.sql (and therefore after 03, which
--              creates the ~2,000 rows the plan is measured on)
-- Run BEFORE : 10_distribution_test.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- =====================================================================
-- STEP 0 - make sure we start from a clean "no index" state
-- =====================================================================
SET @idx_exists = (
    SELECT COUNT(*)
    FROM information_schema.STATISTICS
    WHERE table_schema = 'a02_campus_shuttle'
      AND table_name = 'trips'
      AND index_name = 'idx_trips_departure_time'
);

SET @sql = IF(@idx_exists = 1,
    'DROP INDEX idx_trips_departure_time ON trips',
    'SELECT ''(index not present yet - clean BEFORE state)'' AS note');
PREPARE s FROM @sql; EXECUTE s; DEALLOCATE PREPARE s;

-- The query under test: "all trips departing on 2026-03-05"
-- (same shape as REPORT B in 08_report_query.sql).
SET @test_from = '2026-03-05 00:00:00';
SET @test_to   = '2026-03-06 00:00:00';

SELECT '================ STEP 1 : EXPLAIN BEFORE the index ================' AS step;

EXPLAIN
SELECT trip_id, departure_time, remaining_seats
FROM trips
WHERE departure_time >= @test_from
  AND departure_time <  @test_to;
-- Actual BEFORE plan (captured on MySQL 8.4.4, 2010 trips):
--   type  = ALL          (full table scan)
--   key   = NULL         (no index used)
--   rows  = 2011         (InnoDB estimate: essentially every row)
--   filtered = 11.11 %
--   Extra = Using where

SELECT '================ STEP 2 : CREATE the index ================' AS step;

CREATE INDEX idx_trips_departure_time ON trips (departure_time);

SELECT '================ STEP 3 : EXPLAIN AFTER the index ================' AS step;

EXPLAIN
SELECT trip_id, departure_time, remaining_seats
FROM trips
WHERE departure_time >= @test_from
  AND departure_time <  @test_to;
-- Actual AFTER plan (captured on MySQL 8.4.4, 2010 trips):
--   type  = range        (index range scan)
--   key   = idx_trips_departure_time   (key_len = 5)
--   rows  = 30           (only the matching day is inspected)
--   filtered = 100.00 %
--   Extra = Using index condition

SELECT '================ STEP 4 : COMPARE THE TWO PLANS ================' AS step;

SELECT 'Column' AS col,
       'WITHOUT index (BEFORE)' AS before_index,
       'WITH index (AFTER)'     AS after_index,
       'What it means'          AS explanation
UNION ALL SELECT 'type',
       'ALL',
       'range',
       'ALL = full table scan over every row; range = index range scan over only the matching part.'
UNION ALL SELECT 'possible_keys',
       'NULL',
       'idx_trips_departure_time',
       'possible_keys = indexes the optimiser COULD use; NULL means none applies.'
UNION ALL SELECT 'key',
       'NULL',
       'idx_trips_departure_time',
       'key = index ACTUALLY chosen. NULL before, the new index after.'
UNION ALL SELECT 'rows',
       '2011 (estimate)',
       '30 (estimate)',
       'Estimated rows examined. Dropping from all trips to one day proves the index prunes the scan.'
UNION ALL SELECT 'Extra',
       'Using where',
       'Using index condition',
       'Extra shows extra work: row filtering (and index-condition pushdown after indexing).';

-- Honest note: EXPLAIN does NOT print execution times, so we only
-- claim a BETTER PLAN (fewer rows examined, index used) - we do not
-- invent speed-up numbers. To measure real timing yourself, run:
--   SET @t1 = NOW(6);
--   SELECT COUNT(*) FROM trips WHERE departure_time >= @test_from
--     AND departure_time < @test_to;
--   SET @t2 = NOW(6);
--   SELECT TIMESTAMPDIFF(MICROSECOND, @t1, @t2) AS microseconds;

SELECT 'Index also helps every date-range report in 08_report_query.sql (REPORT B).' AS benefit;

SELECT 'Next run: database/10_distribution_test.sql' AS next_step;
