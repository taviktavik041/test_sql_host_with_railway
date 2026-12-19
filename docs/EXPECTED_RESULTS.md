# A02 — Expected Results

All outputs below were **captured from a real run on MySQL 8.4.4** (Linux x86_64, InnoDB) with the full sequence `00 → 14`. If your numbers differ, check the "common errors" section of `SQL_EXECUTION_GUIDE.md` first.

**Environment**

> Auto-increment IDs shown below (`#4158`, `#4159`, …) belong to a **fresh full run** of 00 → 14. If you re-run scripts repeatedly, IDs may be higher — the values are cosmetic; row counts and PASS/FAIL results stay identical.

```
mysql> SELECT VERSION();
+-----------+
| VERSION() |
+-----------+
| 8.4.4     |
+-----------+
```

**Standard data state after 01–03**

| Table | Rows |
|---|---|
| routes | 5 |
| shuttles | 5 |
| trips | 2010 (10 seed + 2000 generated) |
| reservations | 4062 (62 seed + 4000 generated) |
| trip_lookup_cache | 0 (filled by 11) |

---

## 02_seed_data.sql — consistency table

Every trip must show `PASS` (`remaining_seats = capacity − CONFIRMED count`):

```
+---------+----------------+-----------------+-----------------+--------------------+--------+
| trip_id | total_capacity | remaining_seats | confirmed_count | expected_remaining | status |
+---------+----------------+-----------------+-----------------+--------------------+--------+
|    1001 |             24 |              10 |              14 |                 10 | PASS   |
|    1002 |             30 |              25 |               5 |                 25 | PASS   |
|    1003 |             18 |              15 |               3 |                 15 | PASS   |
|    1004 |             24 |              24 |               0 |                 24 | PASS   |
|    1005 |             24 |              20 |               4 |                 20 | PASS   |
|    1006 |             30 |              30 |               0 |                 30 | PASS   |
|    1007 |             18 |              16 |               2 |                 16 | PASS   |
|    1008 |             24 |              22 |               2 |                 22 | PASS   |
|    1009 |             24 |              24 |               0 |                 24 | PASS   |
|    1010 |             30 |               0 |              30 |                  0 | PASS   |
+---------+----------------+-----------------+-----------------+--------------------+--------+
```

Seed counts: `routes 5 · shuttles 5 · trips 10 · reservations 62`.

## 03_generate_sample_data.sql

```
+------------------------------------------+-------+
| metric                                   | value |
+------------------------------------------+-------+
| trips (total)                            |  2010 |
| trips generated (>=2001)                 |  2000 |
| reservations (total)                     |  4062 |
| reservations generated                   |  4000 |
+------------------------------------------+-------+

trips_failing_capacity_rule = 0
trips_inconsistent          = 0
```

## 04_constraints_indexes.sql — trigger tests

```
+----------------------------+------------------------------------------------------+
| test_a_over_capacity_rejected | details                                          |
+----------------------------+------------------------------------------------------+
| PASS                       | insert trip with 999 remaining seats on a 24-seat… |
+----------------------------+------------------------------------------------------+
| PASS                       | insert seat 99 on trip 1001 (shuttle capacity 24)  |
| PASS                       | insert seat 0 (CHECK seat_number > 0)              |
| PASS                       | insert trip with remaining_seats = 24 = capacity   |
+----------------------------+------------------------------------------------------+

leftover_test_rows = 0
```

Also: 3 foreign keys, 3 CHECK constraints, 4 triggers, and the index list contains `idx_trips_status_departure` + `idx_reservations_passenger`.

## 05_reservation_procedure.sql — smoke tests

```
SUCCESS: reservation #4158 confirmed for Smoke Test Passenger - trip 1004, seat 7; remaining seats now 23.
remaining_restored = 24            (smoke test undoes itself)

SUCCESS: reservation #15 confirmed for Rebook Smoke Test - trip 1001, seat 20; remaining seats now 9.
seat_20_after = CONFIRMED          (cancelled record was re-used, no new row)
remaining_after_rebook = 9
seat_20_restored = CANCELLED / remaining_restored = 10   (undone)
```

## 06_transaction_tests.sql — the four required tests

**TEST 1 — successful reservation**

```
remaining_before = 10
procedure_message: SUCCESS: reservation #4159 confirmed for Dara - trip 1001, seat 3; remaining seats now 9.

+---------------+---------+-------+-------------+---------------------+------------+
| reservation_id| trip_id | passenger_name | seat_number | reservation_time | status   |
+---------------+---------+-------+-------------+---------------------+------------+
|         4159  |    1001 | Dara           |           3 | (now)             | CONFIRMED |
+---------------+---------+-------+-------------+---------------------+------------+

remaining_after = 9
TEST 1 RESULT: PASS (reservation stored + seat count reduced in one COMMIT)
```

**TEST 2 — duplicate seat**

```
existing booking: Sokha / seat 1 / CONFIRMED
procedure_message: FAILED: seat 1 on trip 1001 is already reserved (duplicate booking refused).
after: Sokha unchanged, vichet_rows = 0, remaining = 9
TEST 2 RESULT: PASS (duplicate seat rejected, nothing changed)
```

**TEST 3 — no available seats**

```
trip 1010 before: remaining_seats = 0, confirmed_count = 30
procedure_message: FAILED: no seats remaining on trip 1010.
after: remaining_seats = 0, sophea_rows = 0
TEST 3 RESULT: PASS (full trip rejected, nothing changed)
```

**TEST 4 — rollback**

```
--- manual transaction ---
remaining_before_4a = 9
INSIDE transaction: remaining = 8, Rollback Demo row (seat 16) visible
AFTER ROLLBACK: remaining_after_rollback = 9, rollback_demo_rows = 0

--- failed procedure calls ---
FAILED: seat_number 99 is outside the valid range 1..24.
FAILED: seat_number must be a positive number.
FAILED: trip 99999 does not exist.
after: remaining = 9, fail_demo_rows = 0
TEST 4 RESULT: PASS (all failed operations rolled back completely)
```

**Cleanup**

```
Trip 1001 restored: remaining 10, confirmed 14 -> PASS
ALL FOUR TRANSACTION TESTS COMPLETED.
```

## 07_reporting_account.sql

**As admin (PART A):**

```
GRANT SELECT ON `a02_campus_shuttle`.* TO 'shuttle_reporter'@'localhost'
GRANT SELECT ON `a02_campus_shuttle`.* TO 'shuttle_reporter'@'127.0.0.1'
```

**As `shuttle_reporter` (PART B):**

```
B1 SELECT  -> returns rows, e.g.
    +---------+---------------------+-----------------+
    | trip_id | departure_time      | remaining_seats |
    +---------+---------------------+-----------------+
    |    1001 | 2026-01-05 08:00:00 |              10 |
    +---------+---------------------+-----------------+

B2 INSERT  -> ERROR 1142 (42000): INSERT command denied to user 'shuttle_reporter'@'localhost' for table 'reservations'
B3 UPDATE  -> ERROR 1142 (42000): UPDATE command denied to user 'shuttle_reporter'@'localhost' for table 'trips'
B4 DELETE  -> ERROR 1142 (42000): DELETE command denied to user 'shuttle_reporter'@'localhost' for table 'reservations'
```

## 08_report_query.sql

- **REPORT A** — 2010 rows; first seed row:
  `1001 | Main Gate Loop | Main Gate -> Engineering Building | 2026-01-05 08:00:00 | SH-1001 | 24 | 10 | 14 | AVAILABLE`
- **REPORT B** (`@report_date = '2026-01-05'`) — 3 rows: trips **1001, 1002, 1003**.
- **REPORT C** — 5 rows (one per route) with `total_trips`, `total_offered_seats`, `total_remaining_seats`, `total_confirmed_reservations`.

## 09_explain_index_test.sql — real EXPLAIN plans

**BEFORE** (no index):

```
+----+-------------+-------+------------+------+---------------+------+---------+------+------+----------+-------------+
| id | select_type | table | partitions | type | possible_keys | key  | key_len | ref  | rows | filtered | Extra       |
+----+-------------+-------+------------+------+---------------+------+---------+------+------+----------+-------------+
|  1 | SIMPLE      | trips | NULL       | ALL  | NULL          | NULL | NULL    | NULL | 2011 |    11.11 | Using where |
+----+-------------+-------+------------+------+---------------+------+---------+------+------+----------+-------------+
```

**AFTER** (`CREATE INDEX idx_trips_departure_time ON trips (departure_time)`):

```
+----+-------------+-------+------------+-------+--------------------------+--------------------------+---------+------+------+----------+-----------------------+
| id | select_type | table | partitions | type  | possible_keys            | key                      | key_len | ref  | rows | filtered | Extra                 |
+----+-------------+-------+------------+-------+--------------------------+--------------------------+---------+------+------+----------+-----------------------+
|  1 | SIMPLE      | trips | NULL       | range | idx_trips_departure_time | idx_trips_departure_time | 5       | NULL |   30 |   100.00 | Using index condition |
+----+-------------+-------+------------+-------+--------------------------+--------------------------+---------+------+------+----------+-----------------------+
```

**Honest claim:** the plan improves from a full scan of ~2011 rows to an index range scan of ~30 rows. EXPLAIN prints no timings, so no speed-up factor is claimed.

## 10_distribution_test.sql

```
+----------+---------+--------------------+------------------+------------+
| test_round | op_type | endpoint_requested | endpoint_served | operations |
+----------+---------+--------------------+------------------+------------+
|        1 | READ    | R1                 | R1               |          3 |
|        1 | READ    | R2                 | R2               |          3 |
|        2 | READ    | R1                 | R1               |          3 |
|        2 | READ    | R2                 | R1               |          3 |   <- fallback
|        3 | WRITE   | R1                 | R1               |          2 |
+----------+---------+--------------------+------------------+------------+

round 1: reads_logged = 6, exactly_six = PASS
round 2: reads_logged = 6, exactly_six = PASS
PASS: all 6 outage reads fell back to R1
PASS: both writes routed to PRIMARY R1
```

(Exactly six reads per round — 3 of each requested endpoint per round, because the six alternating reads hit each endpoint three times.)

## 11_cache_aside.sql — status sequence

```
STEP 1: CACHE MISS - no live row for trip 1001
STEP 2: cache row written (cached_at = now, expires_at = now + 5 min)
STEP 3: CACHE HIT - serving trip 1001 from cache
STEP 4: source renamed -> cached value still 'Main Gate Loop'  = STALE
         invalidate    -> CACHE MISS after invalidation - stale row removed
         reload        -> 'Main Gate Loop (Renamed For Test)' = FRESH
         restore route + refresh -> 'Main Gate Loop'
STEP 5: expires_at forced to past -> CACHE MISS - row expired
         reload                   -> CACHE HIT - reloaded after expiration
STEP 6: source vs cache -> CONSISTENT
```

## 12_backup_restore.sql

Shell part (your terminal):

```bash
mysqldump -u root -p a02_campus_shuttle routes shuttles trips reservations > backup_core_tables.sql
mysql -u root -p -e "CREATE DATABASE a02_restore DEFAULT CHARACTER SET utf8mb4;"
mysql -u root -p a02_restore < backup_core_tables.sql
```

SQL part (PART B) output:

```
+-----------------------+--------------+----------------+--------+
| check_type            | table_name   | source_rows    | restored_rows | status |
+-----------------------+--------------+----------------+--------+
| row count comparison  | routes       |              5 |        5     | PASS   |
| row count comparison  | shuttles     |              5 |        5     | PASS   |
| row count comparison  | trips        |           2010 |     2010     | PASS   |
| row count comparison  | reservations |           4062 |     4062     | PASS   |
+-----------------------+--------------+----------------+--------+

known reservation in a02_restore: trip 1001 | Sokha | seat 1 | CONFIRMED | PASS
tables inside a02_restore: reservations, routes, shuttles, trips
```

Without `a02_restore` the file prints `SKIP: database a02_restore not found` (never a hard error).

## 13_verification.sql — full result

```
+----------+------------------------------------------------------------------------+--------------+----------+--------+
| check_id | check_name                                                             | actual_value | expected | status |
+----------+------------------------------------------------------------------------+--------------+----------+--------+
| V01      | all five tables exist                                                  | 5            | 5        | PASS   |
| V02      | routes = 5                                                             | 5            | 5        | PASS   |
| V02      | shuttles = 5                                                           | 5            | 5        | PASS   |
| V02      | trips >= 2010 (10 seed + 2000 generated)                               | 2010         | >= 2010  | PASS   |
| V02      | reservations >= 4062 (62 seed + 4000 generated)                        | 4062         | >= 4062  | PASS   |
| V03      | generated trips present (trip_id >= 2001)                              | 2000         | 2000     | PASS   |
| V04      | foreign keys defined (trips->routes, trips->shuttles, reservations->trips) | 3        | 3        | PASS   |
| V05      | duplicate CONFIRMED seats on one trip                                  | 0            | 0        | PASS   |
| V06      | seat_number outside 1..shuttle capacity                                | 0            | 0        | PASS   |
| V07      | remaining_seats negative or above capacity                             | 0            | 0        | PASS   |
| V08      | trips without a valid route or shuttle                                 | 0            | 0        | PASS   |
| V09      | cache rows pointing at a missing trip                                  | 0            | 0        | PASS   |
| V10      | cache rows currently expired (normal, not an error)                    | 0            | INFO     | INFO   |
| V11      | trips where remaining_seats <> capacity - CONFIRMED count              | 0            | 0        | PASS   |
| V12      | stored procedure sp_reserve_seat exists                                | 1            | 1        | PASS   |
+----------+------------------------------------------------------------------------+--------------+----------+--------+

overall_result: ALL CHECKS PASSED
FAILURE DETAILS section: (empty - healthy)
```

## 14_all_tests.sql — smoke summary

```
1. core row counts        : routes 5, shuttles 5, trips 2010, reservations 4062, cache_rows 1
2. objects                : procedures 1, triggers 4, departure_index 1, reporter_accounts 2
3. seat consistency       : inconsistent_trips 0
4. business example       : remaining_seats 10, seat_3_confirmed 0
5. distribution + cache   : distribution_log_rows 14, logged_reads 12, cache_rows 1
SEQUENCE COMPLETE
```

---

### Saving your own evidence

Run each test with output redirection so you can attach the file to the submission:

```bash
mysql -u root -p --table < database/06_transaction_tests.sql > evidence/06_transaction_tests.txt
mysql -u root -p --table < database/09_explain_index_test.sql > evidence/09_explain.txt
mysql -u root -p --table < database/13_verification.sql > evidence/13_verification.txt
```
