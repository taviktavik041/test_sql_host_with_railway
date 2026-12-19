# A02 — Project SQL Overview

**Project:** A02 — Campus Shuttle Seats
**Database:** MySQL 8.4 (`a02_campus_shuttle`, InnoDB)
**System-design concept:** Cache-Aside Caching (simulated in SQL)
**Team size:** 4 · **Team leader:** AOV CHEASIN

---

## 1. Business scenario

A university campus shuttle reservation system. Students can:

1. view shuttle routes,
2. view available trips,
3. check departure times,
4. reserve a specific seat,
5. and never be able to double-book a seat.

Worked example from the brief (trip **1001**):

```
Trip ID: 1001   Route: Main Gate → Engineering Building
Shuttle: SH-1001   Departure: 08:00   Capacity: 24   Remaining: 10
Dara reserves seat 3
  → reservation row inserted
  → remaining_seats 10 → 9
  → both changes in ONE transaction
  → any failure rolls BOTH changes back
```

All data is synthetic (generated passenger names only).

---

## 2. Schema at a glance

| # | Table | Rows (full build) | Role |
|---|---|---|---|
| 1 | `routes` | 5 | route definitions (start → end) |
| 2 | `shuttles` | 5 | vehicles + capacity + status |
| 3 | `trips` | 2,010 | 10 seed (1001–1010) + 2,000 generated (2001–4000) |
| 4 | `reservations` | 4,062 | one record per (trip, seat) |
| 5 | `trip_lookup_cache` | ≤ few | Cache-Aside simulation — **never** a source of truth |

**Core invariant** (checked by `13_verification.sql`, V11):

```
trips.remaining_seats = shuttle.total_capacity − COUNT(reservations WHERE status='CONFIRMED')
```

**Cross-table rules → triggers** (MySQL CHECK cannot span tables):

- `trg_trips_capacity_check[_upd]` — remaining seats ≤ shuttle capacity
- `trg_reservations_seat_valid[_upd]` — seat number within 1..capacity

**Double-booking defence in depth:**

1. `UNIQUE (trip_id, seat_number)` — the database refuses a second record for the same seat, ever.
2. `sp_reserve_seat` locks the trip row (`SELECT … FOR UPDATE`) so concurrent callers queue up and see fresh seat counts.
3. Cancelled seats are **not** occupied; re-booking flips the same record back to `CONFIRMED` — no constraint violation is possible.

Full column reference: [`TABLE_REFERENCE.md`](TABLE_REFERENCE.md).

---

## 3. The five design topics in this project

### 3.1 Transactions (`05`, `06`)

`sp_reserve_seat` owns its transaction: validate → lock → write reservation → decrement counter → **COMMIT**; any failure → **ROLLBACK** with a clear message. Tests prove: success commits both changes, duplicates are refused, a full trip is refused, and failed operations leave *zero* partial state.

### 3.2 Concurrency (`05`)

Two students pressing *Reserve* at the same time: both try to lock the same trip row; the second waits, then re-reads `remaining_seats` and is correctly rejected if the trip filled up. The unique constraint is the second line of defence for anything that bypasses the procedure. Lock order is always **trips → reservations**, so the procedure cannot deadlock with itself.

### 3.3 Cache-Aside (`11`)

A database-level simulation using `trip_lookup_cache` (**not Redis** — stated in the file):

| Term | Meaning in this project |
|---|---|
| **Cache hit** | lookup finds a live (unexpired) row → serve it, skip the join |
| **Cache miss** | nothing to serve → read `trips JOIN routes`, write the copy with `cached_at`/`expires_at` (TTL 5 min) |
| **Expiration** | `expires_at <= NOW()` counts as a miss; the entry is reloaded |
| **Invalidation** | when `routes.route_name` changes, the cache row is deleted so the next read reloads |
| **Stale data** | demonstrated on purpose: right after the rename, the cache still returns the old name until invalidated |
| **Consistency** | the cache is *eventually* consistent; business tables are strongly consistent |
| **Trade-off** | fewer joins and cheaper reads, in exchange for populate/invalidate writes and a brief stale window |

**Golden rule:** reservations, seat availability and all writes read only `trips` / `shuttles` / `reservations`. The cache can be truncated at any time and rebuilt.

### 3.4 Query optimisation (`08`, `09`)

The date-range report (`departure_time >= X AND < X + 1 day`) is measured with `EXPLAIN` before and after creating `idx_trips_departure_time` on the 2,010-row table:

| | BEFORE | AFTER |
|---|---|---|
| type | `ALL` (full scan) | `range` (index range scan) |
| key | `NULL` | `idx_trips_departure_time` |
| rows | 2,011 | 30 |

No execution times are claimed — EXPLAIN does not print them; only the plan difference is reported.

### 3.5 Read/write distribution (`10`)

`sim_endpoints` + `sim_read_log` simulate two **logical** endpoints on one MySQL instance (no replication is deployed, and the file says so):

- Round 1: exactly six reads alternate R1, R2, R1, R2, R1, R2 — all served.
- R2 is marked unavailable.
- Round 2: exactly six reads; every one **falls back to R1** — no read fails.
- Writes (reservation INSERT, seat-count UPDATE) always go to the **PRIMARY (R1)** — replicas must never accept writes.

### 3.6 Access control (`07`)

`shuttle_reporter` (placeholder password) receives **SELECT only**; INSERT/UPDATE/DELETE return `ERROR 1142`. A PART C fallback documents what to do on hosts that forbid `CREATE USER`.

---

## 4. Team ownership

| Member | Role | Files |
|---|---|---|
| **Member 1** | Setup and Caching | `01_schema.sql`, `02_seed_data.sql`, `03_generate_sample_data.sql`, `04_constraints_indexes.sql`, `07_reporting_account.sql`, `11_cache_aside.sql` |
| **Member 2** | Transactions | `05_reservation_procedure.sql`, `06_transaction_tests.sql` |
| **Member 3** | Query and Distribution | `08_report_query.sql`, `09_explain_index_test.sql`, `10_distribution_test.sql` |
| **Member 4** | Backup and Verification + documentation/integration | `12_backup_restore.sql`, `13_verification.sql`, `14_all_tests.sql`, `docs/` |
| **AOV CHEASIN** | Team leader — consistency review across all scripts, ensures everyone can execute the project | reviews all files |

Consistency rules everyone follows: same database name `a02_campus_shuttle`, same table/column names as `TABLE_REFERENCE.md`, no undefined objects, no hardcoded real secrets, deterministic sample data.

---

## 5. Execution order

```
00 (optional, destructive) → 01 → 02 → 03 → 04 → 05 → 06 → 07
→ 08 → 09 → 10 → 11 → [shell: mysqldump + restore] → 12 → 13 → 14
```

Details per file: [`SQL_EXECUTION_GUIDE.md`](SQL_EXECUTION_GUIDE.md).
Checklist: [`SQL_TODO.md`](SQL_TODO.md). Expected outputs: [`EXPECTED_RESULTS.md`](EXPECTED_RESULTS.md).

**Restore after experiments:** run `00 → 01 → 02 → 03` (or just `02 → 03` to rebuild data without dropping the schema).

---

## 6. Assumptions and limitations (honesty notes)

1. **Verified environment:** scripts were executed end-to-end on **MySQL 8.4.4** (Linux, InnoDB) and every check in `13_verification.sql` printed `ALL CHECKS PASSED`. On other 8.4.x builds results should be identical; on 8.0.x the recursive-CTE and `GET DIAGNOSTICS` features also exist, but 8.4 is the course target.
2. **Trip IDs:** seed trips are 1001–1010 (matching the brief's example), generated trips 2001–4000.
3. **R1/R2 are labels**, not servers: no replication, clustering or load balancer is deployed — only the *routing behaviour* is simulated in SQL.
4. **The cache is a SQL table**, not Redis: it demonstrates the Cache-Aside algorithm, not cache performance.
5. **Backup** covers the four business tables only; `trip_lookup_cache` is excluded on purpose (rebuildable via `11`). The dump file contains no `CREATE DATABASE` — the restore schema is created separately (shown in `12`).
6. **Cross-table capacity rules use triggers** because MySQL `CHECK` constraints cannot reference other tables.
7. **Placeholder credentials only** (`ChangeMe_Report_2026!`): no real passwords appear anywhere in this repository.
8. **Auto-increment IDs** in sample outputs belong to a fresh 00 → 14 run; re-running scripts may raise them. This changes nothing about counts or PASS/FAIL results.

---

## 7. Verification status

| Gate | Command | Result |
|---|---|---|
| Full sequence 00 → 14 | `mysql <` each file in order | all 15 exit code 0, no errors |
| Transaction tests | `06_transaction_tests.sql` | TEST 1–4 all `PASS`, state restored |
| Index experiment | `09_explain_index_test.sql` | `ALL → range`, `rows 2011 → 30` |
| Distribution | `10_distribution_test.sql` | 6+6 reads, fallback + write routing `PASS` |
| Cache-Aside | `11_cache_aside.sql` | MISS → HIT → stale → invalidate → fresh → `CONSISTENT` |
| Backup/restore | `mysqldump` + `12` | 4× row-count `PASS`, known record `PASS` |
| Final verification | `13_verification.sql` | **`ALL CHECKS PASSED`** (V01–V12) |
| Read-only account | connect as `shuttle_reporter` | SELECT ok; INSERT/UPDATE/DELETE → `ERROR 1142` |
