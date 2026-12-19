# API_TODO — full-stack checklist (Phases 3–9)

> Owner legend (same team as the SQL project): **Member 1** = Frontend foundation,
> **Member 2** = Student features, **Member 3** = Backend/API, **Member 4** = Admin area + QA/docs,
> **AOV CHEASIN** = Team leader (integration review, contract sign-off).
>
> Status legend: `[x]` done & verified · `[~]` done, pending final review · `[ ]` not started.
> "Test" = how the item was (or will be) verified. Everything marked `[x]` was actually executed.

---

## Phase 3 — Backend foundation

- [x] **3.1 NestJS project scaffold**
  - Owner: Member 3 · Files: `backend/package.json`, `tsconfig*.json`, `nest-cli.json`, `.env.example`
  - Expected: `npm install` clean, `npx nest build` produces `dist/main.js`
  - Test: executed — build exit 0 · Status: **done**
- [x] **3.2 Prisma schema mapped from the LIVE database (no data rewritten)**
  - Owner: Member 3 · Files: `backend/prisma/schema.prisma`
  - Expected: introspected via `prisma db pull`, models renamed with `@map`/`@@map` so MySQL stays byte-identical; `sim_*` tables kept so migrations never drop them
  - Test: `prisma generate` OK; queries return seeded rows (2,010 trips) · Status: **done**
- [x] **3.3 Migrations registered without touching existing data**
  - Owner: Member 3 · Files: `backend/prisma/migrations/0_init/`, `.../add_users_and_reservation_owner/`
  - Expected: additive only (`users` table + nullable `reservations.user_id` FK); existing CHECK constraints intact; `prisma migrate status` = up to date
  - Test: applied manually + `migrate resolve`; CHECKs verified before/after (3/3 present) · Status: **done**
  - ⚠ Note: never run `prisma migrate dev` here — Prisma cannot represent MySQL CHECK constraints (see SYSTEM_ARCHITECTURE §5)
- [x] **3.4 JWT auth (register/login/me) + STUDENT/ADMIN roles**
  - Owner: Member 3 · Files: `src/auth/**`, `src/users/**`, `src/common/guards/*`, `src/common/decorators/*`
  - Expected: bcrypt hash, JWT with `sub/email/name/role`, global `JwtAuthGuard` → `RolesGuard`, `@Public()`/`@Roles()` metadata
  - Test: Jest `auth.e2e-spec.ts` (8 tests) + manual curl (401/403) · Status: **done**
- [x] **3.5 Consistent error contract + validation pipe**
  - Owner: Member 3 · Files: `src/common/filters/all-exceptions.filter.ts`, `src/app.setup.ts`
  - Expected: `{statusCode, message, error, timestamp, path}`; whitelist rejects unknown fields; Prisma P2002→409, P2025→404, P2003→409; no stack traces leaked
  - Test: Jest (`app.e2e-spec.ts`, `auth.e2e-spec.ts`) + curl 400/404/409/401/403 · Status: **done**
- [x] **3.6 Swagger at `/api/docs`**
  - Owner: Member 3 · Files: `src/app.setup.ts`
  - Expected: 17 documented paths, Bearer auth, outside the `/api/v1` prefix
  - Test: `GET /api/docs` → 200, `/api/docs-json` → 17 paths · Status: **done**

## Phase 4 — Reservation API (core)

- [x] **4.1 Trip browsing & seat map (public)**
  - Owner: Member 3 · Files: `src/trips/*`, `src/routes/*`, `src/shuttles/*`
  - Expected: list with filters (date/route/locations/status) + pagination `{data, meta}`; `GET /trips/:id/seats` builds labels 4/row from live CONFIRMED reservations
  - Test: Jest `trips.e2e-spec.ts` (8 tests) · Status: **done**
- [x] **4.2 Transactional booking with row locks**
  - Owner: Member 3 · Files: `src/reservations/reservations.service.ts`
  - Expected: one `prisma.$transaction` — lock trip (`SELECT … FOR UPDATE`) → validate status/capacity/seat → lock seat row → duplicate→409, full→409 → insert or flip CANCELLED→CONFIRMED → guarded `remaining_seats - 1` → commit; `userId` from JWT only
  - Test: Jest `reservations.e2e-spec.ts` + live curl booking · Status: **done**
- [x] **4.3 Concurrency race: same seat, 10 parallel bookings → exactly one 201**
  - Owner: Member 3 · Files: `test/reservations.e2e-spec.ts` ("concurrent same-seat bookings")
  - Expected: 1×201, 9×409, exactly 1 CONFIRMED row, `remaining_seats` −1 exactly once
  - Test: **executed — all four assertions pass** · Status: **done**
- [x] **4.4 Atomic exactly-once cancellation**
  - Owner: Member 3 · Files: `src/reservations/reservations.service.ts` (`cancel`)
  - Expected: lock trip→lock reservation→conditional CONFIRMED→CANCELLED (`updateMany` count must be 1, else 409) → `remaining + 1` guarded by capacity; repeat cancel = 409, seat restored once
  - Test: Jest cancel tests + curl double-cancel (200 then 409, seats stable) · Status: **done**
- [x] **4.5 Ownership rules**
  - Owner: Member 3 · Files: `src/reservations/*`
  - Expected: `/my` and `/:id` limited to owner (403 for others), admin sees all; cancel same rule
  - Test: Jest ownership tests · Status: **done**

## Phase 5 — Cache-Aside API

- [x] **5.1 `GET /cache/trips/:tripId` with HIT/MISS/EXPIRED metadata**
  - Owner: Member 3 · Files: `src/cache/cache.service.ts`, `src/cache/cache.controller.ts`
  - Expected: reads `trip_lookup_cache` → MISS (upsert populate), HIT (within TTL 5 min), EXPIRED (auto refresh, renew `expires_at`); returns `{source, note, trip, cachedAt, expiresAt}`
  - Test: Jest `cache.e2e-spec.ts` (7 tests) + curl MISS→HIT · Status: **done**
- [x] **5.2 Admin refresh & invalidation**
  - Owner: Member 3 · Files: `src/cache/*`, calls in `trips.service`/`routes.service`
  - Expected: `POST …/refresh` and `DELETE` = ADMIN only (403 for students); admin trip/route mutations auto-invalidate affected cache rows
  - Test: Jest (DELETE 403 student → 200 admin; PATCH trip → next read MISS) · Status: **done**
- [x] **5.3 Cache never holds seat truth**
  - Owner: Member 3 · Files: `src/cache/cache.service.ts`
  - Expected: cache rows contain only lookup fields (route name, departure); seat counts always come from `trips`/`reservations`
  - Test: Jest asserts cache response has no `remainingSeats`/`seats` · Status: **done**

## Phase 6 — Frontend

- [x] **6.1 Vue 3 + TS + Vite + Tailwind + Router + Pinia scaffold**
  - Owner: Member 1 · Files: `frontend/package.json`, `vite.config.ts`, `src/main.ts`, `src/App.vue`, `src/router/index.ts`, `src/style.css`
  - Expected: dev server on :5173, `/api` proxied to :3000, route guards (auth/admin/guest)
  - Test: `npm run build` (vue-tsc + vite) exit 0; dev server serves preview host · Status: **done**
- [x] **6.2 API client + auth store + toasts**
  - Owner: Member 1 · Files: `src/services/api.ts`, `src/services/types.ts`, `src/stores/auth.ts`, `src/stores/toast.ts`
  - Expected: one axios instance, JWT attached from localStorage, 401 → auto-logout+redirect, `errorMessage()` helper
  - Test: login through proxy returns role; type-check passes · Status: **done**
- [x] **6.3 Student pages: home, trip search, trip details + seat map, booking**
  - Owner: Member 2 · Files: `src/views/HomeView.vue`, `src/views/trips/*`, `src/components/SeatMap.vue`, `TripCard.vue`
  - Expected: filters from URL query, seat map from `GET /trips/:id/seats`, booking posts `{tripId, passengerName, seatNumber}` (never userId), cache status panel
  - Test: build + full journey through proxy (browse→book→409 dup→cancel) · Status: **done**
- [x] **6.4 Auth pages (login/register) + My reservations + detail/cancel**
  - Owner: Member 2 · Files: `src/views/auth/*`, `src/views/reservations/*`
  - Expected: redirect-after-login, confirm modal before cancel, status badges
  - Test: build + proxy journey (login→my list→cancel→double cancel 409) · Status: **done**
- [x] **6.5 Reusable components**
  - Owner: Member 1 · Files: `AppHeader`, `ToastHost`, `StatusBadge`, `PaginationBar`, `ConfirmModal`, `SeatMap`, `TripCard`
  - Expected: no duplicated table/modal/toast code in pages
  - Test: used across ≥2 pages each; type-check clean · Status: **done**

## Phase 7 — Integration (frontend → API → Prisma → MySQL)

- [x] **7.1 No mock data anywhere in the final frontend**
  - Owner: Member 2 · Files: all `frontend/src/**`
  - Expected: every list/stat/seat map comes from the API; `.env` only sets `VITE_API_BASE_URL=/api/v1`
  - Test: grep for hardcoded datasets + live proxy calls return seeded DB rows · Status: **done**
- [x] **7.2 End-to-end journey verified through the Vite proxy**
  - Owner: AOV CHEASIN · Files: —
  - Expected: browse 2,010 trips → login → seat map → book (201) → duplicate (409) → my reservations → cancel (200) → cancel again (409) → cache MISS→HIT
  - Test: **executed against :5173, all 11 steps pass, DB restored to pristine counts** · Status: **done**
- [x] **7.3 Backend + frontend both bind 0.0.0.0 for the preview environment**
  - Owner: Member 1 · Files: `vite.config.ts`, `backend/src/main.ts`
  - Expected: preview host accepted (`allowedHosts: true`), API reachable via relative URLs only
  - Test: preview host returns 200 · Status: **done**

## Phase 8 — Documentation

- [x] **8.1 `docs/API_DOCUMENTATION.md`** — every endpoint, auth, params, examples, error codes · Owner: Member 4 · Status: **done**
- [x] **8.2 `docs/SYSTEM_ARCHITECTURE.md`** — layers, schema changes, transaction & cache design · Owner: Member 4 · Status: **done**
- [x] **8.3 `docs/FRONTEND_GUIDE.md`** — structure, pages, how to add a page · Owner: Member 1 · Status: **done**
- [x] **8.4 `docs/API_TESTING.md`** — automated suites + manual script · Owner: Member 4 · Status: **done**
- [x] **8.5 `docs/API_TODO.md`** — this file · Owner: AOV CHEASIN · Status: **done**
- [x] **8.6 Root `README.md` updated (PowerShell commands, full-stack layout, SQL content preserved)** · Owner: AOV CHEASIN · Status: **done**

## Phase 9 — Quality check

- [x] **9.1 TypeScript compiles clean on both sides**
  - Test: `backend npx tsc -p tsconfig.build.json --noEmit` = 0 errors; `frontend npm run build` (vue-tsc) = 0 errors · Status: **done**
- [x] **9.2 Full automated test suite green**
  - Test: `cd backend && npm test` → **6 suites, 50/50 tests pass** (incl. race test) · Status: **done**
- [x] **9.3 Tests leave the database pristine**
  - Test: after every run: 5 routes / 5 shuttles / 2,010 trips / 4,062 reservations / 2 seed users (test accounts auto-deleted) · Status: **done**
- [x] **9.4 No secrets committed**
  - Test: `.env` git-ignored, `.env.example` placeholders only; JWT secret is a dev placeholder · Status: **done**
- [x] **9.5 Existing SQL deliverables untouched**
  - Test: `database/*.sql` and existing `docs/SQL_*` files byte-identical to commit `d1ea9ec` · Status: **done**
- [x] **9.6 Final commit & push to GitHub**
  - Owner: AOV CHEASIN · Expected: one reviewable commit, token only in the push command (never in files/remotes)
  - Test: commit `d89d23f` pushed; `main` and `test_sql_host_with_railway` both at `d89d23f`; `git status` clean; secrets scan found no `.env` in the commit · Status: **done**

---

## Known limitations (honest list)

1. `prisma migrate dev` is intentionally avoided (CHECK-constraint limitation) — future schema changes should be generated with `prisma migrate diff --from-schema-datamodel … --to-schema-datamodel …`, reviewed, applied manually, then `migrate resolve`.
2. Legacy seed reservations have `user_id = NULL` (no account); they appear in admin lists as "legacy booking" and are invisible in `/reservations/my`.
3. `admin/stats.upcomingTrips` counts trips with `departure_time >= NOW()`; the seeded timetable is dated Jan/Mar 2026, so on a later machine this may show 0 — the number is truthful, not a bug.
4. Deployment to a real host is optional/not part of this submission; local dev + sandbox preview are the supported targets.
