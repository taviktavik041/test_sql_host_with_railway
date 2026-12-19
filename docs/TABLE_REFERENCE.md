# A02 — Table Reference

**Database:** `a02_campus_shuttle` · **Engine:** InnoDB · **Charset:** utf8mb4 · **MySQL:** 8.4

---

## 1. ERD (entity–relationship diagram)

```
+-------------+       +-------------+       +------------------+
|   routes    |       |  shuttles   |       | trip_lookup_cache|
+-------------+       +-------------+       +------------------+
| PK route_id |<---.  | PK shuttle_id|      | PK trip_id       |   (NO foreign key -
| route_name  |    |  | plate_number|  .-->| route_name       |    cache is independent
| start_loc   |    |  | total_cap   |  |   | departure_time   |    by design)
| end_loc     |    |  | status ENUM |  |   | cached_at        |
| created_at  |    |  | created_at  |  |   | expires_at       |
+-------------+    |  +-------------+  |   +------------------+
                   |                   |             ^
                   |   +-----------+   |             | (copies data, never source
                   '---|   trips   |---'             |  of truth)
   1                N  +-----------+                  |
   |  route_id  -------| PK trip_id |                  |
   |                   | FK route_id|                  |
   |                   | FK shuttle |                  |
   |                   | depart_time|                  |
   |                   | remain_sea |                  |
   |                   | status ENUM|                  |
   |                   +-----------+                  |
   |                        | 1                       |
   |                        | trip_id                 |
   |                        | 1                       |
   |                   +-------------+                |
   |                   | reservations|                |
   |                   +-------------+                |
   |                   | PK res_id   |                |
   |                   | FK trip_id  |                |
   |                   | passenger   |                |
   |                   | seat_number |                |
   |                   | status ENUM |                |
   |                   +-------------+                |
   |                                                 |
   +---- trips LEFT JOIN routes : 1 route → N trips --+
         trips LEFT JOIN shuttles: 1 shuttle → N trips
         reservations → trips     : 1 trip → N reservations
```

**Relationships**

| Relationship | Type | Enforced by |
|---|---|---|
| routes → trips | one route, many trips | `fk_trips_route` (trips.route_id) |
| shuttles → trips | one shuttle, many trips | `fk_trips_shuttle` (trips.shuttle_id) |
| trips → reservations | one trip, many reservations | `fk_reservations_trip` (reservations.trip_id) |
| trips → trip_lookup_cache | informational copy only | **no FK** (cache may be rebuilt independently) |

**Cardinality in words:** a route can run many trips; a shuttle can serve many trips; a trip has many reservations; each (trip, seat) has **at most one** reservation record ever (UNIQUE constraint).

---

## 2. Table `routes`

| Column | Type | Null | Key | Default | Notes |
|---|---|---|---|---|---|
| `route_id` | INT | NO | **PRI** | auto_increment | |
| `route_name` | VARCHAR(150) | NO | | | e.g. `Main Gate Loop` |
| `start_location` | VARCHAR(100) | NO | | | |
| `end_location` | VARCHAR(100) | NO | | | |
| `created_at` | TIMESTAMP | NO | | `CURRENT_TIMESTAMP` | |

- Engine InnoDB, no FKs (top of the chain).

## 3. Table `shuttles`

| Column | Type | Null | Key | Default | Notes |
|---|---|---|---|---|---|
| `shuttle_id` | INT | NO | **PRI** | auto_increment | |
| `plate_number` | VARCHAR(30) | NO | **UNI** `uq_shuttles_plate` | | e.g. `SH-1001` |
| `total_capacity` | INT | NO | | | **CHECK > 0** (`chk_shuttles_capacity_positive`) |
| `shuttle_status` | ENUM('ACTIVE','MAINTENANCE','INACTIVE') | NO | | `ACTIVE` | reservations require `ACTIVE` |
| `created_at` | TIMESTAMP | NO | | `CURRENT_TIMESTAMP` | |

## 4. Table `trips`

| Column | Type | Null | Key | Default | Notes |
|---|---|---|---|---|---|
| `trip_id` | INT | NO | **PRI** | auto_increment | seed uses 1001–1010; generated 2001–4000 |
| `route_id` | INT | NO | FK `fk_trips_route` → routes.route_id | | auto-index `fk_trips_route` |
| `shuttle_id` | INT | NO | FK `fk_trips_shuttle` → shuttles.shuttle_id | | auto-index `fk_trips_shuttle` |
| `departure_time` | DATETIME | NO | | | indexed by `idx_trips_departure_time` (created in 09) |
| `remaining_seats` | INT | NO | | | **CHECK ≥ 0** (`chk_trips_remaining_nonnegative`) |
| `trip_status` | ENUM('SCHEDULED','IN_PROGRESS','COMPLETED','CANCELLED') | NO | | `SCHEDULED` | only `SCHEDULED` accepts reservations |
| `created_at` | TIMESTAMP | NO | | `CURRENT_TIMESTAMP` | |

**Cross-table rule:** `remaining_seats ≤ shuttle.total_capacity` cannot be a CHECK (MySQL CHECKs may not reference other tables) → enforced by triggers `trg_trips_capacity_check` (INSERT) and `trg_trips_capacity_check_upd` (UPDATE), created in `04_constraints_indexes.sql`.

**Invariant (verified by 13):** `remaining_seats = total_capacity − COUNT(reservations WHERE status='CONFIRMED')`.

**Indexes on trips**

| Index | Columns | Used for |
|---|---|---|
| `PRIMARY` | trip_id | point lookups |
| `fk_trips_route` (auto) | route_id | joins to routes, FK enforcement |
| `fk_trips_shuttle` (auto) | shuttle_id | joins to shuttles, FK enforcement |
| `idx_trips_status_departure` (04) | trip_status, departure_time | "open trips from date X" queries |
| `idx_trips_departure_time` (09) | departure_time | date-range reports, EXPLAIN demo |

## 5. Table `reservations`

| Column | Type | Null | Key | Default | Notes |
|---|---|---|---|---|---|
| `reservation_id` | INT | NO | **PRI** | auto_increment | |
| `trip_id` | INT | NO | FK `fk_reservations_trip` → trips.trip_id | | composite index below doubles as the FK index |
| `passenger_name` | VARCHAR(120) | NO | index `idx_reservations_passenger` (04) | | synthetic names only |
| `seat_number` | INT | NO | part of **UNI** `uq_reservations_trip_seat` | | **CHECK > 0** (`chk_reservations_seat_positive`) |
| `reservation_time` | DATETIME | NO | | `CURRENT_TIMESTAMP` | |
| `reservation_status` | ENUM('CONFIRMED','CANCELLED') | NO | | `CONFIRMED` | only `CONFIRMED` occupies a seat |

**Key constraint:** `UNIQUE (trip_id, seat_number)` — exactly one record per seat per trip, forever.

**Rebooking strategy:** a `CANCELLED` record does **not** occupy the seat (it is excluded from the confirmed count and `remaining_seats` was refunded when it was cancelled). Booking the seat again **flips the same record back to `CONFIRMED`** (`sp_reserve_seat`, step 9) — no constraint violation is possible, and the change is atomic inside the transaction.

**Cross-table rule:** `seat_number ≤ shuttle capacity` (and ≥ 1) → triggers `trg_reservations_seat_valid` / `trg_reservations_seat_valid_upd` (04) plus the procedure's own validation (05).

**Indexes on reservations**

| Index | Columns | Used for |
|---|---|---|
| `PRIMARY` | reservation_id | point lookups |
| `uq_reservations_trip_seat` (UNIQUE) | trip_id, seat_number | duplicate-seat guard + per-trip lookups (also serves the FK) |
| `idx_reservations_passenger` (04) | passenger_name | "bookings of student X" |

## 6. Table `trip_lookup_cache` (Cache-Aside simulation)

| Column | Type | Null | Key | Default | Notes |
|---|---|---|---|---|---|
| `trip_id` | INT | NO | **PRI** | | deliberately **no FK** to trips |
| `route_name` | VARCHAR(150) | YES | | NULL | copy of `routes.route_name` |
| `departure_time` | DATETIME | YES | | NULL | copy of `trips.departure_time` |
| `cached_at` | DATETIME | YES | | NULL | when the row was written |
| `expires_at` | DATETIME | **YES** | | NULL | TTL; `NULL` or future = live |

**Read rule used everywhere:** `WHERE trip_id = ? AND (expires_at IS NULL OR expires_at > NOW())`.
Rows failing that rule are **expired** → treated as a cache miss.

**Why separate from the business tables**

1. **Source of truth** — reservations/seat counts never read this table; it can be truncated and rebuilt at any time.
2. **Different life cycle** — cache rows expire (`expires_at`); business rows do not.
3. **Different consistency** — business data is strongly consistent (transactions); the cache is *eventually* consistent and may briefly hold stale values.
4. **Different access pattern** — single-table reads without joins; cheap and fast.
5. **No FK** — a cache row must never block maintenance of `trips`.

---

## 7. Stored procedure `sp_reserve_seat`

```sql
CALL sp_reserve_seat(
    IN  p_trip_id        INT,
    IN  p_passenger_name VARCHAR(120),
    IN  p_seat_number    INT,
    OUT p_message        VARCHAR(300)   -- 'SUCCESS: …' or 'FAILED: …' / 'ERROR: …'
);
```

Validation order (each failure → `ROLLBACK` + message): input sanity → trip exists (row locked `FOR UPDATE`) → status `SCHEDULED` → shuttle `ACTIVE` → seat ∈ 1..capacity → `remaining_seats > 0` → existing record must not be `CONFIRMED` → INSERT or re-book → guarded decrement → `COMMIT`.

## 8. Triggers (created in `04_constraints_indexes.sql`)

| Trigger | Table | Timing | Rule |
|---|---|---|---|
| `trg_trips_capacity_check` | trips | BEFORE INSERT | `remaining_seats ≤ shuttle capacity` |
| `trg_trips_capacity_check_upd` | trips | BEFORE UPDATE | same rule on update |
| `trg_reservations_seat_valid` | reservations | BEFORE INSERT | `1 ≤ seat_number ≤ shuttle capacity` |
| `trg_reservations_seat_valid_upd` | reservations | BEFORE UPDATE | same rule on update |

## 9. Support tables for the simulations

| Table | Purpose | Written by |
|---|---|---|
| `sim_endpoints` | R1 (PRIMARY) / R2 (REPLICA) availability flags | `10_distribution_test.sql` |
| `sim_read_log` | every simulated read/write with requested + served endpoint | `10_distribution_test.sql` |
| `trip_lookup_cache` | cache-aside rows | `11_cache_aside.sql` |

---

## 10. Seed data quick reference

| Entity | IDs | Notes |
|---|---|---|
| routes | 1–5 | `1 = Main Gate Loop (Main Gate → Engineering Building)` |
| shuttles | 1–5 | caps 24/30/18/24/12; #5 `SH-1005` is `MAINTENANCE` and has no trips |
| trips (seed) | 1001–1010 | **1001**: 08:00, cap 24, remaining **10**, seat 3 free · **1010**: FULL (remaining 0) |
| trips (generated) | 2001–4000 | 2,000 rows, departures 2026-03-02 → +65 days |
| reservations (seed) | 62 rows | 60 CONFIRMED + 2 CANCELLED (1001/seat 20, 1004/seat 5) |
| reservations (generated) | 4,000 rows | seats 1..booked (0–4 per trip), passengers `GEN Passenger nnnn-s` |
