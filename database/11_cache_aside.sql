-- =====================================================================
-- 11_cache_aside.sql
-- Project : A02 - Campus Shuttle Seats
-- Purpose : Implement and demonstrate the team's selected system
--           design concept: CACHE-ASIDE CACHING, simulated at the
--           database level with the table trip_lookup_cache.
--
-- !!! THIS IS A SQL SIMULATION, NOT REDIS. !!!
--   In production the cache would live in Redis/Memcached and the
--   application would run the same four steps. Here the application
--   is replaced by SQL statements and the cache is a normal MySQL
--   table, so the class can see every step without extra software.
--
-- THE CACHE-ASIDE PATTERN (read for trip 1001):
--   1. LOOK UP the cache.
--   2. HIT  -> return the cached row. Done (fast path).
--   3. MISS -> read the SOURCE OF TRUTH (trips JOIN routes),
--              WRITE the result into the cache with cached_at and
--              expires_at, then return it.
--   4. When the source data CHANGES, the row is INVALIDATED
--      (deleted) so the next lookup misses and reloads fresh data.
--
-- VOCABULARY DEMONSTRATED BELOW
--   Cache hit            : lookup found a live (unexpired) row.
--   Cache miss           : lookup found nothing (or only expired).
--   Cache expiration     : expires_at has passed -> treated as a miss.
--   Cache invalidation   : we DELETE the row when the source changes.
--   Stale data           : cache still returns the OLD value after the
--                          source changed (shown on purpose in STEP 4).
--   Cache consistency    : invalidation keeps cache and source equal;
--                          until it happens the cache is eventually
--                          consistent, never strongly consistent.
--   Performance trade-off: fewer joins / less CPU per read, at the
--                          cost of extra writes (populate, invalidate)
--                          and the risk of briefly serving stale data.
--
-- GOLDEN RULE
--   trip_lookup_cache is NEVER the source of truth. Reservations,
--   seat counts and availability are only ever read from trips /
--   shuttles / reservations (see sp_reserve_seat in 05).
--
-- Run AFTER  : 10_distribution_test.sql
-- Run BEFORE : 12_backup_restore.sql
-- MySQL      : 8.4 compatible
-- =====================================================================

USE a02_campus_shuttle;

-- Re-runnable: always start with an empty cache.
DELETE FROM trip_lookup_cache;

-- =====================================================================
-- STEP 1 - CACHE MISS
-- Trip 1001 is not in the cache (we just cleared it).
-- =====================================================================
SELECT '================ STEP 1 : CACHE MISS ================' AS step;

SELECT CASE WHEN COUNT(*) = 0
            THEN 'CACHE MISS - no live row for trip 1001'
            ELSE 'CACHE HIT' END AS cache_status
FROM trip_lookup_cache
WHERE trip_id = 1001
  AND (expires_at IS NULL OR expires_at > NOW());
-- Expected: CACHE MISS

SELECT 'Full cache contents after STEP 1 (expected: empty):' AS info;
SELECT COUNT(*) AS cache_rows FROM trip_lookup_cache;
-- Expected: 0

-- =====================================================================
-- STEP 2 - POPULATE THE CACHE (the MISS branch of the pattern)
-- Read the source of truth and copy the result into the cache.
-- =====================================================================
SELECT '================ STEP 2 : POPULATE THE CACHE ================' AS step;

INSERT INTO trip_lookup_cache (trip_id, route_name, departure_time, cached_at, expires_at)
SELECT t.trip_id,
       r.route_name,
       t.departure_time,
       NOW(),                       -- when it was cached
       NOW() + INTERVAL 5 MINUTE    -- short TTL: expires in 5 minutes
FROM trips t
JOIN routes r ON r.route_id = t.route_id
WHERE t.trip_id = 1001;

SELECT 'Cache row just written:' AS info;
SELECT trip_id, route_name, departure_time, cached_at, expires_at
FROM trip_lookup_cache
WHERE trip_id = 1001;
-- Expected: 1 row | Main Gate Loop | 2026-01-05 08:00:00 | cached_at = now | expires_at = now + 5 min

-- =====================================================================
-- STEP 3 - CACHE HIT
-- The same lookup as STEP 1 now succeeds: return the cached details
-- WITHOUT joining trips and routes.
-- =====================================================================
SELECT '================ STEP 3 : CACHE HIT ================' AS step;

SELECT CASE WHEN COUNT(*) = 0
            THEN 'CACHE MISS'
            ELSE 'CACHE HIT - serving trip 1001 from cache' END AS cache_status
FROM trip_lookup_cache
WHERE trip_id = 1001
  AND (expires_at IS NULL OR expires_at > NOW());
-- Expected: CACHE HIT

SELECT trip_id, route_name, departure_time, cached_at, expires_at
FROM trip_lookup_cache
WHERE trip_id = 1001
  AND (expires_at IS NULL OR expires_at > NOW());
-- Expected: the cached trip details returned in one single-table read

-- =====================================================================
-- STEP 4 - CACHE REFRESH / INVALIDATION
-- Controlled change: rename the route of trip 1001, show STALE data,
-- invalidate, and reload the fresh value. Finally restore the
-- original name and refresh once more so the project ends consistent.
-- =====================================================================
SELECT '================ STEP 4 : INVALIDATION ON SOURCE CHANGE ================' AS step;

-- 4a) The source of truth changes (controlled test):
UPDATE routes
SET route_name = 'Main Gate Loop (Renamed For Test)'
WHERE route_id = 1;

SELECT 'Source of truth now says:' AS info;
SELECT route_name FROM routes WHERE route_id = 1;
-- Expected: Main Gate Loop (Renamed For Test)

-- 4b) STALE DATA: the cache was NOT told about the change, so it
--     still returns the OLD value. This is exactly the risk caches
--     introduce - we show it on purpose.
SELECT 'STALE LOOKUP - cache still has the old value:' AS info;
SELECT route_name AS cached_route_name, cached_at, expires_at,
       'STALE (source changed after this row was cached)' AS warning
FROM trip_lookup_cache
WHERE trip_id = 1001;
-- Expected: Main Gate Loop  <- OLD name, stale!

-- 4c) INVALIDATION: the application deletes the cache row as part of
--     the same change (in production: right after the UPDATE
--     succeeds, or via cache TTL if the app misses the event).
DELETE FROM trip_lookup_cache WHERE trip_id = 1001;

SELECT CASE WHEN COUNT(*) = 0
            THEN 'CACHE MISS after invalidation - stale row removed'
            ELSE 'CACHE HIT (unexpected!)' END AS cache_status
FROM trip_lookup_cache
WHERE trip_id = 1001
  AND (expires_at IS NULL OR expires_at > NOW());
-- Expected: CACHE MISS after invalidation - stale row removed

-- 4d) Next lookup misses, so the pattern reloads FRESH data:
INSERT INTO trip_lookup_cache (trip_id, route_name, departure_time, cached_at, expires_at)
SELECT t.trip_id, r.route_name, t.departure_time, NOW(), NOW() + INTERVAL 5 MINUTE
FROM trips t
JOIN routes r ON r.route_id = t.route_id
WHERE t.trip_id = 1001;

SELECT 'Fresh lookup after refresh:' AS info;
SELECT route_name AS cached_route_name,
       'FRESH (matches the source of truth again)' AS status
FROM trip_lookup_cache
WHERE trip_id = 1001;
-- Expected: Main Gate Loop (Renamed For Test) / FRESH

-- 4e) Restore the original route name and refresh the cache one last
--     time so cache and source are consistent for later scripts.
UPDATE routes
SET route_name = 'Main Gate Loop'
WHERE route_id = 1;

DELETE FROM trip_lookup_cache WHERE trip_id = 1001;

INSERT INTO trip_lookup_cache (trip_id, route_name, departure_time, cached_at, expires_at)
SELECT t.trip_id, r.route_name, t.departure_time, NOW(), NOW() + INTERVAL 5 MINUTE
FROM trips t
JOIN routes r ON r.route_id = t.route_id
WHERE t.trip_id = 1001;

SELECT 'Cache restored to the original value:' AS info;
SELECT trip_id, route_name, departure_time
FROM trip_lookup_cache
WHERE trip_id = 1001;
-- Expected: 1001 | Main Gate Loop | 2026-01-05 08:00:00

-- =====================================================================
-- STEP 5 - CACHE EXPIRATION (TTL)
-- Force the row to be already expired: the next lookup must treat it
-- as a MISS, and the pattern reloads it.
-- =====================================================================
SELECT '================ STEP 5 : EXPIRATION ================' AS step;

UPDATE trip_lookup_cache
SET expires_at = NOW() - INTERVAL 1 SECOND
WHERE trip_id = 1001;

SELECT CASE WHEN COUNT(*) = 0
            THEN 'CACHE MISS - row expired (expires_at in the past)'
            ELSE 'CACHE HIT' END AS cache_status
FROM trip_lookup_cache
WHERE trip_id = 1001
  AND (expires_at IS NULL OR expires_at > NOW());
-- Expected: CACHE MISS - row expired

-- Reload (same populate statement as STEP 2 - first remove the
-- expired row, which is what a cache-aside writer does before
-- inserting the fresh copy):
DELETE FROM trip_lookup_cache WHERE trip_id = 1001;

INSERT INTO trip_lookup_cache (trip_id, route_name, departure_time, cached_at, expires_at)
SELECT t.trip_id, r.route_name, t.departure_time, NOW(), NOW() + INTERVAL 5 MINUTE
FROM trips t
JOIN routes r ON r.route_id = t.route_id
WHERE t.trip_id = 1001;

SELECT CASE WHEN COUNT(*) = 1
            THEN 'CACHE HIT - reloaded after expiration'
            ELSE 'CACHE MISS (unexpected!)' END AS cache_status
FROM trip_lookup_cache
WHERE trip_id = 1001
  AND (expires_at IS NULL OR expires_at > NOW());
-- Expected: CACHE HIT - reloaded after expiration

-- =====================================================================
-- STEP 6 - PROOF THAT THE CACHE IS NOT THE SOURCE OF TRUTH
-- The reservation procedure and every report read trips / routes /
-- reservations only. This query shows both copies side by side; they
-- must agree after the refresh above.
-- =====================================================================
SELECT '================ STEP 6 : cache vs source of truth ================' AS step;

SELECT t.trip_id,
       r.route_name        AS source_route_name,
       c.route_name        AS cached_route_name,
       t.departure_time    AS source_departure,
       c.departure_time    AS cached_departure,
       CASE WHEN r.route_name = c.route_name
             AND t.departure_time = c.departure_time
            THEN 'CONSISTENT' ELSE 'DIVERGED - refresh cache' END AS status
FROM trips t
JOIN routes r ON r.route_id = t.route_id
JOIN trip_lookup_cache c ON c.trip_id = t.trip_id
WHERE t.trip_id = 1001;
-- Expected: CONSISTENT

SELECT 'Next run: database/12_backup_restore.sql' AS next_step;
