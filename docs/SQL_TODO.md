# A02 SQL Implementation TODO

**Project:** A02 — Campus Shuttle Seats
**Database:** MySQL 8.4 (verified on 8.4.4, Linux x86_64)
**Team leader:** AOV CHEASIN

**How to read each item**

- `[x]` = done and verified against a running MySQL 8.4 server
- `[ ]` = still open (human review / evidence capture / submission)
- Each item lists: **Responsible member · SQL filename · Expected output · Status · Evidence filename**

**Team**

| Member | Role | Files |
|---|---|---|
| Member 1 | Setup and Caching | 01, 02, 03, 04, 07, 11 |
| Member 2 | Transactions | 05, 06 |
| Member 3 | Query and Distribution | 08, 09, 10 |
| Member 4 | Backup and Verification (+ docs/integration) | 12, 13, 14, docs/ |
| AOV CHEASIN | Team leader — consistency review of all scripts | all |

---

## Phase 1 — Database foundation

- [x] Confirm MySQL version.
  - Member 1 · — · `SELECT VERSION();` returns `8.4.4` · DONE · `evidence/version.txt`
- [x] Create project database.
  - Member 1 · `database/01_schema.sql` · database `a02_campus_shuttle` exists · DONE · `evidence/01_schema.txt`
- [x] Create routes table.
  - Member 1 · `database/01_schema.sql` · table `routes` with PK `route_id` · DONE · `evidence/01_schema.txt`
- [x] Create shuttles table.
  - Member 1 · `database/01_schema.sql` · table `shuttles`, UNIQUE `plate_number`, CHECK capacity > 0 · DONE · `evidence/01_schema.txt`
- [x] Create trips table.
  - Member 1 · `database/01_schema.sql` · table `trips`, FKs to routes + shuttles, CHECK remaining ≥ 0 · DONE · `evidence/01_schema.txt`
- [x] Create reservations table.
  - Member 1 · `database/01_schema.sql` · table `reservations`, UNIQUE (trip_id, seat_number) · DONE · `evidence/01_schema.txt`
- [x] Create trip_lookup_cache table.
  - Member 1 · `database/01_schema.sql` · table `trip_lookup_cache`, PK trip_id, no FK (cache independence) · DONE · `evidence/01_schema.txt`
- [x] Verify primary keys.
  - Member 1 · `database/01_schema.sql` · 5 rows from `information_schema.columns` with `column_key = PRI` · DONE · `evidence/01_schema.txt`
- [x] Verify foreign keys.
  - Member 1 · `database/04_constraints_indexes.sql` · exactly 3 FK rows · DONE · `evidence/04_constraints.txt`
- [x] Verify constraints.
  - Member 1 · `database/04_constraints_indexes.sql` · 3 CHECK constraints + unique seat index listed, 4 trigger tests PASS · DONE · `evidence/04_constraints.txt`

## Phase 2 — Sample data

- [x] Insert routes.
  - Member 1 · `database/02_seed_data.sql` · 5 rows · DONE · `evidence/02_seed.txt`
- [x] Insert shuttles.
  - Member 1 · `database/02_seed_data.sql` · 5 rows (SH-1001..SH-1005, one MAINTENANCE) · DONE · `evidence/02_seed.txt`
- [x] Insert trips.
  - Member 1 · `database/02_seed_data.sql` · 10 rows, IDs 1001–1010, trip 1001 has 10 seats left · DONE · `evidence/02_seed.txt`
- [x] Insert reservations.
  - Member 1 · `database/02_seed_data.sql` · 62 rows (60 CONFIRMED + 2 CANCELLED), no duplicate seats · DONE · `evidence/02_seed.txt`
- [x] Generate approximately 2,000 reporting rows.
  - Member 1 · `database/03_generate_sample_data.sql` · 2,000 trips (IDs 2001–4000) + 4,000 matching reservations, deterministic · DONE · `evidence/03_generate.txt`
- [x] Verify row counts.
  - Member 1 · `database/03_generate_sample_data.sql` · trips = 2010, reservations = 4062, capacity rule failures = 0 · DONE · `evidence/03_generate.txt`
- [x] Verify relationships.
  - Member 1 · `database/03_generate_sample_data.sql` · `trips_inconsistent = 0` · DONE · `evidence/03_generate.txt`

## Phase 3 — Reservation transaction

- [x] Create stored procedure.
  - Member 2 · `database/05_reservation_procedure.sql` · `sp_reserve_seat` created, smoke tests self-undo · DONE · `evidence/05_procedure.txt`
- [x] Test successful reservation.
  - Member 2 · `database/06_transaction_tests.sql` · TEST 1: Dara seat 3, remaining 10 → 9, one COMMIT · DONE · `evidence/06_test1_success.txt`
- [x] Test duplicate seat.
  - Member 2 · `database/06_transaction_tests.sql` · TEST 2: `FAILED: seat 1 ... already reserved`, nothing changed · DONE · `evidence/06_test2_duplicate.txt`
- [x] Test unavailable seats.
  - Member 2 · `database/06_transaction_tests.sql` · TEST 3: `FAILED: no seats remaining on trip 1010.` · DONE · `evidence/06_test3_full.txt`
- [x] Test rollback.
  - Member 2 · `database/06_transaction_tests.sql` · TEST 4: manual ROLLBACK removes both changes; failed calls leave no partial row · DONE · `evidence/06_test4_rollback.txt`
- [x] Test concurrent booking behavior.
  - Member 2 · `database/05_reservation_procedure.sql` · `SELECT ... FOR UPDATE` on the trip row serialises callers; unique constraint is the second line of defence (explained in the file header; requires two sessions to demo live) · DONE (design + code review) · `evidence/05_concurrency_notes.txt`

## Phase 4 — Access control

- [x] Create reporting user.
  - Member 1 · `database/07_reporting_account.sql` · `shuttle_reporter`@localhost and @127.0.0.1 created (placeholder password) · DONE · `evidence/07_account.txt`
- [x] Grant SELECT.
  - Member 1 · `database/07_reporting_account.sql` · `SHOW GRANTS` prints only `GRANT SELECT ON a02_campus_shuttle.*` · DONE · `evidence/07_account.txt`
- [x] Test allowed read.
  - Member 1 · `database/07_reporting_account.sql` (PART B) · `SELECT` from `trips` returns rows when connected as `shuttle_reporter` · DONE · `evidence/07_read_allowed.txt`
- [x] Test denied write.
  - Member 1 · `database/07_reporting_account.sql` (PART B) · `ERROR 1142` for INSERT, UPDATE and DELETE · DONE · `evidence/07_write_denied.txt`

## Phase 5 — Query optimization

- [x] Create report query.
  - Member 3 · `database/08_report_query.sql` · 3 reports (all trips / one date / by route) with aliases · DONE · `evidence/08_reports.txt`
- [x] Capture EXPLAIN before index.
  - Member 3 · `database/09_explain_index_test.sql` · `type=ALL`, `key=NULL`, `rows=2011`, `Extra=Using where` · DONE · `evidence/09_explain_before.txt`
- [x] Create secondary index.
  - Member 3 · `database/09_explain_index_test.sql` · `idx_trips_departure_time` on `trips(departure_time)` · DONE · `evidence/09_explain_after.txt`
- [x] Capture EXPLAIN after index.
  - Member 3 · `database/09_explain_index_test.sql` · `type=range`, `key=idx_trips_departure_time`, `rows=30`, `Extra=Using index condition` · DONE · `evidence/09_explain_after.txt`
- [x] Compare actual plans.
  - Member 3 · `database/09_explain_index_test.sql` · STEP 4 comparison table matches the real outputs above (no invented timings) · DONE · `evidence/09_compare.txt`

## Phase 6 — Distribution

- [x] Test six alternating reads.
  - Member 3 · `database/10_distribution_test.sql` · round 1: 6 reads, served R1,R2,R1,R2,R1,R2 · DONE · `evidence/10_round1.txt`
- [x] Simulate R1 unavailable.
  - Member 3 · `database/10_distribution_test.sql` · **R2** marked unavailable (R1 stays primary); log records the outage · DONE · `evidence/10_r2_down.txt`
- [x] Repeat reads.
  - Member 3 · `database/10_distribution_test.sql` · round 2: exactly 6 reads, all served by R1 (fallback) · DONE · `evidence/10_round2_fallback.txt`
- [x] Explain write routing.
  - Member 3 · `database/10_distribution_test.sql` · both reservation writes logged against PRIMARY R1; explanation in the file header · DONE · `evidence/10_writes.txt`

## Phase 7 — Caching

- [x] Empty cache.
  - Member 1 · `database/11_cache_aside.sql` · `DELETE FROM trip_lookup_cache` at start · DONE · `evidence/11_cache.txt`
- [x] Demonstrate MISS.
  - Member 1 · `database/11_cache_aside.sql` · STEP 1 prints `CACHE MISS - no live row for trip 1001` · DONE · `evidence/11_cache.txt`
- [x] Populate cache.
  - Member 1 · `database/11_cache_aside.sql` · STEP 2 inserts route name + departure with `cached_at`/`expires_at` (TTL 5 min) · DONE · `evidence/11_cache.txt`
- [x] Demonstrate HIT.
  - Member 1 · `database/11_cache_aside.sql` · STEP 3 prints `CACHE HIT - serving trip 1001 from cache` · DONE · `evidence/11_cache.txt`
- [x] Demonstrate refresh.
  - Member 1 · `database/11_cache_aside.sql` · STEP 4: rename route → stale value shown → invalidate → MISS → fresh value; STEP 5 expiration demo · DONE · `evidence/11_refresh.txt`
- [x] Explain stale data risk.
  - Member 1 · `database/11_cache_aside.sql` · STALE row printed on purpose + vocabulary section in the header · DONE · `evidence/11_stale.txt`

## Phase 8 — Recovery

- [x] Create backup.
  - Member 4 · `database/12_backup_restore.sql` (PART A) · `mysqldump ... routes shuttles trips reservations > backup_core_tables.sql` · DONE · `evidence/12_backup.txt`
- [x] Create separate empty restore schema.
  - Member 4 · `database/12_backup_restore.sql` (PART A) · `CREATE DATABASE a02_restore` · DONE · `evidence/12_restore.txt`
- [x] Restore backup.
  - Member 4 · `database/12_backup_restore.sql` (PART A) · `mysql a02_restore < backup_core_tables.sql` succeeds · DONE · `evidence/12_restore.txt`
- [x] Compare row counts.
  - Member 4 · `database/12_backup_restore.sql` (PART B) · 4 × `PASS` (5 / 5 / 2010 / 4062) · DONE · `evidence/12_verify.txt`
- [x] Verify known reservation.
  - Member 4 · `database/12_backup_restore.sql` (PART B) · trip 1001 seat 1 = `Sokha` / `CONFIRMED` → `PASS` · DONE · `evidence/12_verify.txt`

## Phase 9 — Final verification

- [x] Run all SQL scripts.
  - All members · all files 00–14 · full sequence 00 → 14 exits with no errors · DONE · `evidence/full_run_log.txt`
- [x] Verify all requirements.
  - Member 4 · `database/13_verification.sql` · `ALL CHECKS PASSED` (V01–V12) · DONE · `evidence/13_verification.txt`
- [ ] Save evidence.
  - All members · — · each member saves their `evidence/*.txt` / screenshots listed above · TODO · `evidence/`
- [ ] Review scripts (leader consistency pass).
  - AOV CHEASIN · all files · every file uses `a02_campus_shuttle`, same column names, no undefined objects · TODO · `evidence/leader_review.md`
- [ ] Prepare submission.
  - All members · — · zip + screenshots + report assembled · TODO · `evidence/submission/`

---

### Quick status summary

| Phase | Items | Done | Open |
|---|---|---|---|
| 1 Foundation | 10 | 10 | 0 |
| 2 Sample data | 7 | 7 | 0 |
| 3 Transaction | 6 | 6 | 0 |
| 4 Access control | 4 | 4 | 0 |
| 5 Optimization | 5 | 5 | 0 |
| 6 Distribution | 4 | 4 | 0 |
| 7 Caching | 6 | 6 | 0 |
| 8 Recovery | 5 | 5 | 0 |
| 9 Final | 5 | 3 | 2 |
| **Total** | **52** | **50** | **2** |
