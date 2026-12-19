# A02 — SQL Execution Guide

**Project:** A02 — Campus Shuttle Seats · **Database:** `a02_campus_shuttle` · **MySQL 8.4** (verified on 8.4.4)

This guide explains **every SQL file**: what it does, why it exists, when to run it, what must already exist, the exact command, the expected output, common errors, and how to verify success.

---

## 0. Two ways to run every file

### MySQL CLI (command line)

```bash
# from the project root (the folder that contains database/ and docs/)
mysql -u root -p < database/01_schema.sql
```

- `-u root` — replace `root` with your MySQL username.
- `-p` — prompts for the password (never put the password in the command).
- Redirect `<` sends the file to the server statement by statement.
- Windows (PowerShell/cmd): `mysql -u root -p -e "source database/01_schema.sql"` works too.

> **Check your installation first:**
> `mysql --version` must print something like `mysql  Ver 8.4.4 ...`
> If `mysql` is not found, add the MySQL `bin` folder to your `PATH`, or run it with its full path (e.g. `C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe`).

### MySQL Workbench

1. Open Workbench → connect to your MySQL 8.4 instance.
2. **File → Open SQL Script…** → choose the file (e.g. `database/01_schema.sql`).
3. Click the **lightning bolt** (Execute) — or `Ctrl+Shift+Enter` for the whole script.
4. Read the output in the **Action Output** pane at the bottom (green check = OK, red X = error).

**Rule of thumb:** run the files **in numeric order 00 → 14**, once, on a fresh server.

---

## 1. `database/00_reset_database.sql`

| | |
|---|---|
| **What it does** | Drops the entire `a02_campus_shuttle` database and recreates it empty. |
| **Why needed** | Gives the team a safe "start over" button for demos and failed experiments. |
| **When to run** | Only when you *intentionally* want to delete everything. Never automatically. |
| **Previous scripts** | none |
| **Command** | `mysql -u root -p < database/00_reset_database.sql` |

**Expected output**

```
RESET COMPLETE. Next run: database/01_schema.sql
```
plus a listing of the tables that *were* about to be dropped and `tables_in_fresh_schema = 0`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1044` access denied | your user cannot drop databases | run as an admin, or delete the 5 tables manually instead |

**Verify success:** `SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='a02_campus_shuttle';` → `0`.

---

## 2. `database/01_schema.sql`

| | |
|---|---|
| **What it does** | Creates the database and the 5 tables (`routes`, `shuttles`, `trips`, `reservations`, `trip_lookup_cache`) with PKs, FKs, NOT NULL, UNIQUE and CHECK constraints. |
| **Why needed** | Everything else depends on this structure. |
| **When to run** | First (after the optional 00). |
| **Previous scripts** | 00 (optional) |
| **Command** | `mysql -u root -p < database/01_schema.sql` |

**Expected output:** a 5-row table list (`routes, shuttles, trip_lookup_cache, trips, reservations`, engine `InnoDB`), a list of PRIMARY/UNIQUE columns, and `Next run: database/02_seed_data.sql`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1007` database exists | 00 was skipped and the DB already exists | harmless (`IF NOT EXISTS`); to rebuild from zero run 00 first |
| `ERROR 1217/1005` FK problems | old tables still exist | run 00, then 01 again |

**Verify success:** 5 tables exist and every table has a `PRI` column (shown at the end of the script).

---

## 3. `database/02_seed_data.sql`

| | |
|---|---|
| **What it does** | Inserts the readable sample data: 5 routes, 5 shuttles, 10 trips (1001–1010) and 62 reservations. Its cleanup block makes it **re-runnable** (it deletes and re-inserts). |
| **Why needed** | Gives beginners small, understandable data — including trip 1001 from the business example and a deliberately FULL trip (1010). |
| **When to run** | Right after 01. |
| **Previous scripts** | 01 |
| **Command** | `mysql -u root -p < database/02_seed_data.sql` |

**Expected output:** counts `routes 5 / shuttles 5 / trips 10 / reservations 62`, then a consistency table where **every trip shows `PASS`** (remaining = capacity − confirmed).

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1062 duplicate entry` | seed rows already exist | the cleanup block handles this — make sure you ran the *whole* file |
| `ERROR 1452` FK violation | running without 01 | run 01 first |

**Verify success:** all rows in the final table show `PASS`.

---

## 4. `database/03_generate_sample_data.sql`

| | |
|---|---|
| **What it does** | Deterministically generates 2,000 trips (IDs 2001–4000) + 4,000 matching reservations using a recursive CTE (no `RAND()` — re-running gives identical data). |
| **Why needed** | Reports and the EXPLAIN test need a realistic data volume. |
| **When to run** | After 02. |
| **Previous scripts** | 01, 02 |
| **Command** | `mysql -u root -p < database/03_generate_sample_data.sql` |

**Expected output:** `trips (total) 2010`, `trips generated 2000`, `reservations (total) 4062`, `reservations generated 4000`, `trips_failing_capacity_rule 0`, `trips_inconsistent 0`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 3636 Recursive query aborted after 1001 iterations` | `cte_max_recursion_depth` too low | the script sets `SET SESSION cte_max_recursion_depth = 10000;` — run the whole file including that line |
| `ERROR 1062 duplicate entry '2001'` | previous generated rows not cleaned | run the cleanup block at the top of the file (it is part of the script) |

**Verify success:** `SELECT COUNT(*) FROM trips WHERE trip_id >= 2001;` → `2000`.

---

## 5. `database/04_constraints_indexes.sql`

| | |
|---|---|
| **What it does** | Verifies FKs / unique seat constraint / CHECKs, creates the two cross-table **triggers** (capacity rules), runs 4 trigger tests (invalid data must be rejected, valid data accepted), and creates 2 secondary indexes. |
| **Why needed** | MySQL CHECK constraints cannot reference other tables — triggers close that gap; indexes serve report queries. |
| **When to run** | After 03. |
| **Previous scripts** | 01–03 |
| **Command** | `mysql -u root -p < database/04_constraints_indexes.sql` |

**Expected output:** 3 FK rows; unique index `uq_reservations_trip_seat`; 3 CHECK constraints; 4 triggers; four **`PASS`** rows (`test_a` … `test_d`); `leftover_test_rows = 0`; index list including `idx_trips_status_departure` and `idx_reservations_passenger`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1054 Unknown column 'table_name'` | older `CHECK_CONSTRAINTS` layout | use the `TABLE_CONSTRAINTS JOIN CHECK_CONSTRAINTS` query from this file |
| `ERROR 1061 duplicate key name` | index already exists | the script guards index creation — run the whole file |

**Verify success:** all trigger tests print `PASS` and `leftover_test_rows = 0`.

---

## 6. `database/05_reservation_procedure.sql`

| | |
|---|---|
| **What it does** | Creates `sp_reserve_seat(p_trip_id, p_passenger_name, p_seat_number, OUT p_message)` — validates input, locks the trip row, checks status/shuttle/seat/availability, blocks duplicate seats, inserts (or re-books a cancelled seat), decrements `remaining_seats`, commits on success and rolls back on failure. Includes two smoke tests that **undo themselves**. |
| **Why needed** | This is the heart of the reservation business rule and the transaction demo. |
| **When to run** | After 04. |
| **Previous scripts** | 01–04 |
| **Command** | `mysql -u root -p < database/05_reservation_procedure.sql` |

**Expected output:** procedure listed in `information_schema.ROUTINES`; smoke test 1 `SUCCESS: reservation #… seat 7 … remaining seats now 23.` then restored to 24; smoke test 2 `SUCCESS … seat 20 … remaining seats now 9.` then restored (seat 20 back to `CANCELLED`, remaining 10).

**Calling the procedure yourself:**

```sql
SET @msg = '';
CALL sp_reserve_seat(1001, 'Dara', 3, @msg);
SELECT @msg;
```

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1305 PROCEDURE does not exist` | 04 not run / wrong database | run `USE a02_campus_shuttle;` and 01–04 first |
| Message says caller already inside a transaction | you ran `START TRANSACTION` before the CALL | call the procedure outside an explicit transaction — it manages its own |

**Verify success:** `SHOW PROCEDURE STATUS WHERE Db='a02_campus_shuttle';` lists `sp_reserve_seat`.

---

## 7. `database/06_transaction_tests.sql`

| | |
|---|---|
| **What it does** | Runs TEST 1 (success), TEST 2 (duplicate seat), TEST 3 (full trip), TEST 4 (rollback — manual and via failed calls), then **restores** trip 1001 to its seed state. |
| **Why needed** | Proves the transaction requirements of the brief with visible before/after selects. |
| **When to run** | After 05. |
| **Previous scripts** | 01–05 |
| **Command** | `mysql -u root -p < database/06_transaction_tests.sql` |

**Expected output (key lines):**

```
TEST 1: SUCCESS: reservation #… confirmed for Dara - trip 1001, seat 3; remaining seats now 9.
TEST 1 RESULT: PASS
TEST 2: FAILED: seat 1 on trip 1001 is already reserved (duplicate booking refused).
TEST 2 RESULT: PASS
TEST 3: FAILED: no seats remaining on trip 1010.
TEST 3 RESULT: PASS
TEST 4 RESULT: PASS (all failed operations rolled back completely)
… Trip 1001 restored …10 / 14 / PASS
```

**Data changes:** TEST 1 inserts Dara and lowers the seat count; SECTION 9 puts everything back. The script is safe to re-run.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `TEST 1` says duplicate on seat 3 | a previous run was interrupted before cleanup | delete leftover rows: `DELETE FROM reservations WHERE trip_id=1001 AND passenger_name IN ('Dara','Vichet Test','Rollback Demo','Fail Demo'); UPDATE trips SET remaining_seats=10 WHERE trip_id=1001;` |

**Verify success:** four `TEST … RESULT: PASS` lines and the final restore row shows `PASS`.

---

## 8. `database/07_reporting_account.sql`

| | |
|---|---|
| **What it does** | **PART A** (as admin): creates `shuttle_reporter` (placeholder password `ChangeMe_Report_2026!`) and grants **SELECT only**; shows `SHOW GRANTS`. **PART B** (as the reporter): SELECT works, INSERT/UPDATE/DELETE must fail with `ERROR 1142`. **PART C**: fallback notes for hosts where `CREATE USER` is blocked. |
| **Why needed** | Least-privilege access for people who only run reports. |
| **When to run** | After 06. |
| **Previous scripts** | 01 (database must exist) |
| **Command (PART A, as admin)** | `mysql -u root -p < database/07_reporting_account.sql` |
| **Command (PART B, as reporter)** | `mysql -u shuttle_reporter -p a02_campus_shuttle` then paste the PART B statements one at a time |

**Expected output:** `SHOW GRANTS` prints only `GRANT SELECT ON a02_campus_shuttle.* …`. As the reporter, B1 returns rows; B2/B3/B4 each stop with `ERROR 1142 (42000) … denied to user 'shuttle_reporter'@'localhost'`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1044/1227` during PART A | host forbids `CREATE USER`/`GRANT` | use PART C: an institutional admin or the provider dashboard creates the user |
| `ERROR 1045` access denied on PART B | wrong password | use the placeholder password, or reset it: `ALTER USER 'shuttle_reporter'@'localhost' IDENTIFIED BY '…';` |
| PART B succeeds at INSERT | you are still logged in as root | reconnect as `shuttle_reporter` — that is the whole point of the test |

**Verify success:** `SHOW GRANTS FOR 'shuttle_reporter'@'localhost';` shows SELECT only.

---

## 9. `database/08_report_query.sql`

| | |
|---|---|
| **What it does** | REPORT A: every trip with route, shuttle, capacity, remaining seats, confirmed count. REPORT B: one date (index-friendly range). REPORT C: grouped by route. |
| **Why needed** | The reporting deliverable; REPORT B is the query optimised in 09. |
| **When to run** | After 07 (needs data from 02+03). |
| **Previous scripts** | 01–03 |
| **Command** | `mysql -u root -p < database/08_report_query.sql` |

**Expected output:** REPORT A = 2010 rows (first seed row `1001 | Main Gate Loop | … | 10 | 14 | AVAILABLE`); REPORT B for `2026-01-05` = 3 rows (1001–1003); REPORT C = 5 rows.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1054 unknown column` | column renamed somewhere | keep column names identical across all files |
| REPORT A shows only 10 rows | 03 not run | run 03 |

**Verify success:** row counts above; confirmed counts match 02's consistency table.

---

## 10. `database/09_explain_index_test.sql`

| | |
|---|---|
| **What it does** | Drops `idx_trips_departure_time` if present → `EXPLAIN` (BEFORE) → creates the index → `EXPLAIN` (AFTER) → comparison table of `type`, `possible_keys`, `key`, `rows`, `Extra`. |
| **Why needed** | Demonstrates query optimisation with real plans — no invented timings. |
| **When to run** | After 08 (needs the 2,000 generated trips from 03). |
| **Previous scripts** | 01–03 |
| **Command** | `mysql -u root -p < database/09_explain_index_test.sql` |

**Expected output (captured on MySQL 8.4.4 with 2010 trips):**

| | BEFORE | AFTER |
|---|---|---|
| type | `ALL` | `range` |
| possible_keys | `NULL` | `idx_trips_departure_time` |
| key | `NULL` | `idx_trips_departure_time` |
| rows | `2011` | `30` |
| Extra | `Using where` | `Using index condition` |

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| AFTER plan also shows `ALL` | too few rows (03 not run) or a different query | run 03 first; keep the query exactly as written |
| `ERROR 1061 duplicate key name` on re-run | index drop failed | run the whole file — the guarded DROP runs first |

**Verify success:** `type` changes `ALL → range` and `key` changes `NULL → idx_trips_departure_time`.

---

## 11. `database/10_distribution_test.sql`

| | |
|---|---|
| **What it does** | Creates `sim_endpoints` + `sim_read_log`, logs **exactly 6 alternating reads** (R1/R2), marks **R2 unavailable**, logs 6 more reads (all fall back to R1), logs 2 writes (always R1), prints a PASS/FAIL summary. |
| **Why needed** | Shows read distribution, failover fallback and write routing — as a *simulation* on one MySQL instance. |
| **When to run** | After 09. |
| **Previous scripts** | 01–03 (tables), any time after that |
| **Command** | `mysql -u root -p < database/10_distribution_test.sql` |

**Expected output:** round 1 six rows served `R1,R2,R1,R2,R1,R2`; round 2 six rows all `R1`; `exactly_six = PASS` for both rounds; `PASS: all 6 outage reads fell back to R1`; `PASS: both writes routed to PRIMARY R1`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1062 duplicate` on sim tables | partial previous run | the script deletes `sim_*` rows first — run the whole file |

**Verify success:** the three PASS lines at the end.

> Reminder: R1/R2 are **logical labels in one instance** — no replication or load balancer is deployed by this script.

---

## 12. `database/11_cache_aside.sql`

| | |
|---|---|
| **What it does** | Full Cache-Aside walkthrough on `trip_lookup_cache`: MISS → populate → HIT → controlled route rename (shows **stale** value) → invalidate → MISS → fresh HIT → restore → expiration (TTL) demo → consistency check vs source of truth. |
| **Why needed** | Implements the team's selected design concept at SQL level (explicitly **not Redis**). |
| **When to run** | After 10. |
| **Previous scripts** | 01–03 (needs trip 1001) |
| **Command** | `mysql -u root -p < database/11_cache_aside.sql` |

**Expected output:** `CACHE MISS - no live row for trip 1001` → cache row written (`expires_at = now + 5 min`) → `CACHE HIT - serving trip 1001 from cache` → stale row showing `Main Gate Loop` while source says `Main Gate Loop (Renamed For Test)` → `CACHE MISS after invalidation` → fresh `FRESH (matches the source of truth again)` → `CACHE HIT - reloaded after expiration` → final `CONSISTENT`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1062 duplicate entry '1001'` | inserting while a (possibly expired) row still exists | run the whole file — it DELETEs before each populate |
| Route name stuck as "Renamed For Test" | script interrupted mid-way | `UPDATE routes SET route_name='Main Gate Loop' WHERE route_id=1; DELETE FROM trip_lookup_cache;` |

**Verify success:** last query prints `CONSISTENT`.

---

## 13. `database/12_backup_restore.sql`

| | |
|---|---|
| **What it does** | PART A documents the exact `mysqldump` / `mysql` shell commands to back up the 4 core tables and restore them into a **separate empty schema** `a02_restore`. PART B (SQL) compares row counts source vs restored and checks a known reservation — with a friendly `SKIP` message if the restore has not been done yet. |
| **Why needed** | Recovery story for the project; the cache is deliberately excluded from the backup. |
| **When to run** | After 11. The PART A commands run in your **terminal**, then re-run this file for PART B. |
| **Previous scripts** | data must exist (01–03 minimum) |

**Commands (terminal):**

```bash
# A1 - create the backup file (from the project root)
mysqldump -u root -p a02_campus_shuttle \
    routes shuttles trips reservations > backup_core_tables.sql

# A2 - create the EMPTY restore schema
mysql -u root -p -e "CREATE DATABASE a02_restore DEFAULT CHARACTER SET utf8mb4;"

# A3 - restore the file INTO that schema
mysql -u root -p a02_restore < backup_core_tables.sql

# then run the SQL part:
mysql -u root -p < database/12_backup_restore.sql
```

**Expected output (PART B):** four `PASS` rows (`routes 5/5`, `shuttles 5/5`, `trips 2010/2010`, `reservations 4062/4062`) and `known reservation … Sokha … PASS`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `SKIP: database a02_restore not found` | PART A shell commands not run yet | run A1–A3, then re-run this file |
| `ERROR 1064` on mysqldump line continuation | Windows cmd uses `^` not `\` | adjust the continuation character, or put the command on one line |
| restore says `ERROR 1062` | restore schema already has tables | `DROP DATABASE a02_restore;` then redo A2–A3 |

**Verify success:** all comparison rows show `PASS`.

---

## 14. `database/13_verification.sql`

| | |
|---|---|
| **What it does** | Runs checks V01–V12 (tables, row counts, generated data, FKs, duplicate seats, seat ranges, counters, orphans, cache integrity, seat-count consistency, procedure existence) into a temp table; prints PASS/FAIL rows, an **OVERALL** verdict, and detail queries that are empty when healthy. |
| **Why needed** | One command proves the whole project is consistent. |
| **When to run** | Last before the smoke summary. |
| **Previous scripts** | 01–12 |
| **Command** | `mysql -u root -p < database/13_verification.sql` |

**Expected output:** every check `PASS` (V10 shows `INFO` — expired cache rows are normal) and:

```
ALL CHECKS PASSED
```

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `V02 trips` FAIL | 03 not run | run 03 |
| `V11` FAIL with rows listed | data edited by hand broke the invariant | fix the listed trips: `remaining = capacity - confirmed` |
| `V12` FAIL | procedure missing | run 05 |

**Verify success:** `overall_result = ALL CHECKS PASSED` and no detail rows.

---

## 15. `database/14_all_tests.sql`

| | |
|---|---|
| **What it does** | The beginner-friendly execution sequence (documentation inside the file) plus a **read-only smoke summary**: row counts, object counts, consistency, the business example, distribution/cache evidence. Contains **no destructive statements**. |
| **Why needed** | One safe script anyone can run at the end to see the project state. |
| **When to run** | Any time after 13. |
| **Previous scripts** | 01–13 for full values |
| **Command** | `mysql -u root -p < database/14_all_tests.sql` |

**Expected output:** `routes 5 · shuttles 5 · trips 2010 · reservations 4062 · cache_rows 1`; `procedures 1 · triggers 4 · departure_index 1 · reporter_accounts 2`; `inconsistent_trips 0`; `remaining_seats 10 · seat_3_confirmed 0`; `distribution_log_rows 14 · logged_reads 12`.

**Common errors**

| Error | Cause | Fix |
|---|---|---|
| `ERROR 1142 SELECT command denied on 'mysql.user'` | non-admin user | ignore that one cell, or run `SHOW GRANTS FOR 'shuttle_reporter'@'localhost';` instead |
| `cache_rows 0` | 11 not run yet | run 11 |

**Verify success:** the numbers above and the closing line `SEQUENCE COMPLETE`.

---

## Quick reference — full order

```bash
mysql -u root -p < database/00_reset_database.sql        # OPTIONAL, destructive
mysql -u root -p < database/01_schema.sql
mysql -u root -p < database/02_seed_data.sql
mysql -u root -p < database/03_generate_sample_data.sql
mysql -u root -p < database/04_constraints_indexes.sql
mysql -u root -p < database/05_reservation_procedure.sql
mysql -u root -p < database/06_transaction_tests.sql
mysql -u root -p < database/07_reporting_account.sql     # PART A as admin
mysql -u root -p < database/08_report_query.sql
mysql -u root -p < database/09_explain_index_test.sql
mysql -u root -p < database/10_distribution_test.sql
mysql -u root -p < database/11_cache_aside.sql
# terminal: mysqldump ... && CREATE DATABASE a02_restore && mysql a02_restore < backup...
mysql -u root -p < database/12_backup_restore.sql
mysql -u root -p < database/13_verification.sql
mysql -u root -p < database/14_all_tests.sql
```

**To restore the initial sample state later:** run `00 → 01 → 02 → 03` again (or just `02 → 03` to rebuild data without dropping the schema).
