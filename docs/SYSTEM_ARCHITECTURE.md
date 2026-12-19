# SYSTEM_ARCHITECTURE — A02 Campus Shuttle Seats

## 1. Big picture

```
 Browser (Vue 3 SPA)
      │  fetch / axios  ── relative URLs only (/api/v1/...)
      ▼
 Vite dev server :5173
      │  proxy /api  →  http://127.0.0.1:3000
      ▼
 NestJS API :3000
      │  global pipeline: ValidationPipe → JwtAuthGuard → RolesGuard → controller → AllExceptionsFilter
      ▼
 Prisma Client (typed queries + interactive transactions)
      ▼
 MySQL 8.4  —  database a02_campus_shuttle  (the SAME database the SQL course project created)
```

Three rules keep this honest:

1. **No mocks.** Every list, seat map and statistic in the UI is fetched from the API.
2. **No hardcoded records.** The frontend knows only `VITE_API_BASE_URL=/api/v1`.
3. **One source of truth for seats:** `trips.remaining_seats` + `reservations` rows.
   The `trip_lookup_cache` table is a *Cache-Aside demo* for trip lookups and is never consulted for seats.

## 2. Repository layout

```
test_sql_host_with_railway/
├── database/            # SQL course deliverables - FROZEN, never modified by the API work
├── docs/                # SQL docs (frozen) + API docs (API_*, FRONTEND_GUIDE, SYSTEM_ARCHITECTURE)
├── backend/             # NestJS + Prisma
│   ├── prisma/
│   │   ├── schema.prisma            # models mapped 1:1 onto existing tables (@map/@@map)
│   │   ├── seed.ts                  # idempotent demo accounts only
│   │   └── migrations/
│   │       ├── 0_init/                          # baseline (recorded, never re-run)
│   │       └── add_users_and_reservation_owner/ # additive: users + reservations.user_id
│   ├── src/
│   │   ├── main.ts / app.setup.ts / app.module.ts
│   │   ├── prisma/        # PrismaModule + PrismaService (global)
│   │   ├── common/        # decorators, guards, exception filter
│   │   ├── auth/ users/   # JWT register/login/me
│   │   ├── routes/ shuttles/ trips/     # browse (public) + CRUD (ADMIN)
│   │   ├── reservations/  # transactional booking + cancellation
│   │   ├── cache/         # Cache-Aside demo endpoints
│   │   └── admin/         # stats + aggregate queries
│   └── test/              # Jest + Supertest e2e suites (real MySQL, no mocks)
└── frontend/              # Vue 3 + TS + Vite + Tailwind + Router + Pinia
    └── src/
        ├── services/      # api.ts (axios) + types.ts (API shapes)
        ├── stores/        # auth (JWT session) + toast (notifications)
        ├── router/        # guards: requiresAuth / requiresAdmin / guestOnly
        ├── components/    # SeatMap, TripCard, AppHeader, ToastHost, StatusBadge, PaginationBar, ConfirmModal
        └── views/         # Home, trips/, auth/, reservations/, admin/
```

## 3. Data model (existing tables + additive changes)

```
routes 1──* trips *──1 shuttles
                │
                │ 1
                ▼ *
          reservations  *──0..1 users        ← user_id added (nullable)
                │
                │ UNIQUE(trip_id, seat_number)
                ▼
        trip_lookup_cache (trip_id PK, NO foreign keys - rebuildable by design)
        sim_endpoints / sim_read_log         (SQL course tables - kept, never dropped)
```

| Change | What | Why it is safe |
|---|---|---|
| `users` table (new) | `user_id` PK, `email` UNIQUE, `password_hash`, `role ENUM(STUDENT,ADMIN)`, `created_at` | brand-new table, nothing existing is altered |
| `reservations.user_id` | nullable INT + FK → `users` ON DELETE SET NULL + index | existing 4,062 rows simply keep `NULL` ("legacy booking") |
| CHECK constraints | untouched (`chk_trips_remaining_nonnegative`, `chk_shuttles_capacity_positive`, `chk_reservations_seat_positive`) | verified present before **and** after the migration |

Prisma model names are camelCase (`Trip`, `Reservation`, …) but `@map`/`@@map` keep the exact
MySQL names (`trips`, `trip_id`, …) — introspected with `prisma db pull`, then renamed by hand.
**The database itself was never rewritten to match Prisma.**

## 4. Booking transaction (the heart of the system)

```
BEGIN;
  SELECT … FROM trips JOIN shuttles … WHERE trip_id = ? FOR UPDATE;   ← ① lock trip row
       ├─ trip missing?                        → ROLLBACK, 404
       ├─ status ≠ SCHEDULED                   → ROLLBACK, 409
       ├─ shuttle ≠ ACTIVE                     → ROLLBACK, 409
       ├─ seatNumber > capacity                → ROLLBACK, 400
  SELECT … FROM reservations WHERE trip_id=? AND seat_number=? FOR UPDATE;   ← ② lock seat row
       ├─ row is CONFIRMED                     → ROLLBACK, 409 "already reserved"
       ├─ remaining_seats = 0                  → ROLLBACK, 409 "full"
       ├─ row is CANCELLED → UPDATE back to CONFIRMED (reuse the row)
       └─ no row → INSERT new CONFIRMED row
  UPDATE trips SET remaining_seats = remaining_seats - 1
       WHERE trip_id=? AND remaining_seats > 0;   ← must affect exactly 1 row
COMMIT;   ← any error above rolls back EVERYTHING (no partial state)
```

Why this design:

- **Lock order is always trips → reservations** in both booking and cancellation, so the two
  operations can never deadlock each other.
- **`UNIQUE(trip_id, seat_number)`** keeps one row per seat *forever*; a cancellation flips the
  row to `CANCELLED`, re-booking flips it back — no partial-index needed (MySQL has none).
- **Guarded counter updates** (`> 0` / `< capacity` + rowcount check) make overselling or
  double-restore impossible even if business logic had a bug.
- **Cancellation mirrors the same order:** lock trip → lock reservation → conditional
  `CONFIRMED→CANCELLED` (`updateMany` count must be 1, else 409) → `remaining + 1` guarded by
  capacity → commit. A repeated cancel fails at the condition, so the seat is restored **once**.

This is the same strategy as the course stored procedure `sp_reserve_seat` (untouched in
`database/05_reservation_procedure.sql`) — implemented in application code so the API can use it.

## 5. Cache-Aside design (`trip_lookup_cache`)

```
GET /cache/trips/42
   │
   ├─ row fresh (expires_at > now)?  ── HIT ──────────────────────────────► return metadata
   ├─ row expired?                   ── EXPIRED ─ rebuild + renew TTL ────► return metadata
   └─ no row                        ── MISS  ─ load trips JOIN routes,
                                                UPSERT row (expires_at = now + 5 min) ─► return
```

- **Populate on read** (upsert keyed by `trip_id`), **invalidate on write**: every admin trip/route
  mutation deletes the affected rows, so the next read is a MISS.
- The row stores only `{trip_id, route_name, departure_time, cached_at, expires_at}` —
  seat counts are **not** in the cache and the API response has no seat fields.
- ⚠ **Operational rule:** do not run `prisma migrate dev` against this database. Prisma cannot
  represent MySQL CHECK constraints and a generated migration could drop them. Future schema
  changes: `npx prisma migrate diff --from-schema-datamodel old.prisma --to-schema-datamodel prisma/schema.prisma --script`,
  review the SQL (it must be additive), apply it manually with the mysql client, then
  `npx prisma migrate resolve --applied <name>`. The two existing migrations were produced this way.

## 6. Security model

| Concern | Solution |
|---|---|
| Passwords | bcryptjs, 10 rounds, only the hash is stored/returned |
| Session | JWT (HS256, 24 h) in `Authorization: Bearer` — verified by the global `JwtAuthGuard` |
| Roles | `RolesGuard` reads `@Roles('ADMIN')`; registration can never mint an admin |
| Identity | `userId` is taken from the JWT `sub` — sending `userId`/`role` in a body is rejected (400, whitelist) |
| Ownership | `/reservations/:id` and cancel check `reservation.userId === token.sub` (admins bypass) |
| Input | `ValidationPipe` with `whitelist + forbidNonWhitelisted + transform` |
| Errors | one filter → stable JSON contract, 500s logged server-side only (no SQL/stack traces to clients) |
| Secrets | `.env` git-ignored; `.env.example` carries placeholders only |
| CORS | restricted to `FRONTEND_URL` (default `http://localhost:5173`) |

## 7. Request lifecycle (example: student books seat 10)

```
1. Vue page  →  POST /api/v1/reservations {tripId, passengerName, seatNumber}
2. axios      →  adds Authorization: Bearer <JWT from localStorage>
3. Vite proxy →  forwards /api → 127.0.0.1:3000 (browser never sees :3000)
4. Nest       →  ValidationPipe (400 on bad body)
               →  JwtAuthGuard   (401 without/invalid token)
               →  RolesGuard     (no @Roles here - any logged-in user)
               →  ReservationsService.create → transaction (see §4)
               →  201 {reservation + trip + user}
5. Vue        →  toast "Seat reserved", reloads GET /trips/:id/seats (live map)
```

## 8. Testing architecture

- **Jest + Supertest** boot the *real* `AppModule` in memory and speak HTTP to it — the same
  `configureApp()` as production (`src/app.setup.ts`), the same MySQL database, zero mocks.
- Suites: `app`, `auth`, `trips`, `reservations`, `cache`, `admin` → **50 tests**.
- Fixtures (route/shuttle/trip) are created per suite and removed afterwards; test accounts
  (`*@campus.test`) are deleted in `afterAll`, so a run always leaves the database pristine
  (5 / 5 / 2,010 / 4,062).
- The race test fires 10 parallel bookings of the same seat and asserts exactly one 201.
  See `docs/API_TESTING.md`.
