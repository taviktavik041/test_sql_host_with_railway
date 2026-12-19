# API_DOCUMENTATION — A02 Campus Shuttle Seats

Base URL: **`/api/v1`** · Interactive docs: **`GET /api/docs`** (Swagger UI)
Content type: `application/json` · Auth: `Authorization: Bearer <JWT>`

---

## 1. Error contract (every error, same shape)

```json
{
  "statusCode": 409,
  "message": "Seat already reserved",
  "error": "Conflict",
  "timestamp": "2026-12-19T15:34:08.118Z",
  "path": "/api/v1/reservations"
}
```

| Code | When |
|---|---|
| 400 | Validation failed (bad body, unknown field, seat number out of range) — `message` may be an array |
| 401 | Missing/invalid/expired JWT, or wrong email/password |
| 403 | Logged in but wrong role (student → admin route) or not the owner |
| 404 | Record not found (trip, reservation, route…) |
| 409 | Business conflict: duplicate seat, full trip, already cancelled, delete blocked by references |
| 500 | Unexpected server error — generic message only, details go to the server log |

Prisma errors are mapped automatically: `P2002`→409, `P2025`→404, `P2003`→409.

---

## 2. Auth

### POST `/auth/register` — public
Creates a **STUDENT** account (role can never be chosen by the client).
```json
// request
{ "name": "Sophea Chan", "email": "sophea@campus.edu", "password": "Secret123" }
// 201 response
{ "accessToken": "eyJhbGciOi…", "user": { "userId": 3, "email": "sophea@campus.edu", "name": "Sophea Chan", "role": "STUDENT", "createdAt": "…" } }
```
Errors: 400 (validation, password < 8), 409 (email exists).

### POST `/auth/login` — public
```json
// request
{ "email": "student@campus.edu", "password": "Student123!" }
// 201 response: same shape as register
```
Errors: 401 `Invalid email or password` (same message for unknown email and wrong password — no user enumeration).

### GET `/auth/me` — requires login
Returns the profile from the token's `sub`. 401 if the token is invalid or the account was deleted.

**JWT payload:** `{ sub, email, name, role, iat, exp }` — 24 h validity. The server derives `userId`/`role` **only** from this token, never from request bodies.

---

## 3. Routes (browse public, writes ADMIN)

| Method | Path | Auth | Description |
|---|---|---|---|
| GET | `/routes` | public | All routes `[ { routeId, routeName, startLocation, endLocation, createdAt } ]` |
| GET | `/routes/:id` | public | One route · 404 if missing |
| POST | `/routes` | ADMIN | Create → 201 · body `{ routeName, startLocation, endLocation }` |
| PATCH | `/routes/:id` | ADMIN | Partial update |
| DELETE | `/routes/:id` | ADMIN | **409** while any trip still references the route |

Route mutations invalidate trip-lookup cache rows for trips on that route.

---

## 4. Shuttles (browse public, writes ADMIN)

| Method | Path | Auth | Description |
|---|---|---|---|
| GET | `/shuttles` | public | `shuttleStatus`: `ACTIVE \| MAINTENANCE \| INACTIVE` |
| GET | `/shuttles/:id` | public | One shuttle |
| POST | `/shuttles` | ADMIN | `{ plateNumber, totalCapacity, shuttleStatus? }` · 409 duplicate plate |
| PATCH | `/shuttles/:id` | ADMIN | Lowering `totalCapacity` below confirmed bookings → **409** with explanation |
| DELETE | `/shuttles/:id` | ADMIN | **409** while trips reference it |

---

## 5. Trips (browse public, writes ADMIN)

### GET `/trips` — public
Query parameters (all optional):

| Param | Example | Meaning |
|---|---|---|
| `page` | `2` | page number (default 1) |
| `limit` | `10` | page size (default 10) |
| `departureDate` | `2026-01-05` | whole day (00:00 → next midnight) |
| `startLocation` | `main gate` | case-insensitive "contains" |
| `endLocation` | `library` | case-insensitive "contains" |
| `routeId` | `3` | exact route |
| `status` | `SCHEDULED` | `SCHEDULED \| IN_PROGRESS \| COMPLETED \| CANCELLED` |

```json
// 201/200 response
{
  "data": [ { "tripId": 1003, "routeId": 2, "shuttleId": 2, "departureTime": "2026-01-05T08:00:00.000Z",
              "remainingSeats": 15, "tripStatus": "SCHEDULED", "route": { … }, "shuttle": { … } } ],
  "meta": { "page": 1, "limit": 10, "total": 2010, "totalPages": 201 }
}
```

### GET `/trips/:id` — public
Trip with nested `route` + `shuttle` · 404 if missing.

### GET `/trips/:id/seats` — public
Seat map **built from live CONFIRMED reservations** (4 seats per row: 1→A1 … 5→B1):
```json
{ "tripId": 1001, "capacity": 24, "remainingSeats": 10,
  "seats": [ { "seatNumber": 1, "label": "A1", "status": "OCCUPIED" },
             { "seatNumber": 3, "label": "A3", "status": "AVAILABLE" } ] }
```

### POST `/trips` — ADMIN
`{ routeId, shuttleId, departureTime, tripStatus? }` → 201.
`remainingSeats` is **not** accepted — a new trip starts with `remaining = shuttle.totalCapacity`.
Errors: 404 route/shuttle missing, 409 shuttle not ACTIVE.

### PATCH `/trips/:id` — ADMIN
`{ departureTime?, tripStatus? }` — `remainingSeats` is rejected with 400 (only bookings change it).
**Side effect:** invalidates this trip's `trip_lookup_cache` row.

### DELETE `/trips/:id` — ADMIN
Deletes the trip (with its reservations). 404 if missing.

---

## 6. Reservations (login required)

### POST `/reservations` — login
```json
// request (userId is FORBIDDEN - it comes from the JWT)
{ "tripId": 1004, "passengerName": "Sophea Chan", "seatNumber": 10 }
// 201 response: reservation + nested trip + user {userId,email,name,role}
```
**Server-side flow (one MySQL transaction):**
1. `SELECT … FOR UPDATE` locks the trip row (concurrent bookings queue here)
2. trip must exist (404), `SCHEDULED` (409), shuttle `ACTIVE` (409), `seatNumber ≤ capacity` (400)
3. lock the seat row: already `CONFIRMED` → **409 Seat already reserved**
4. `remaining_seats > 0` else **409**
5. insert row, or **flip** an existing `CANCELLED` row back to `CONFIRMED` (one row per seat forever — `UNIQUE(trip_id, seat_number)` preserved)
6. `UPDATE trips SET remaining_seats = remaining_seats - 1 WHERE … AND remaining_seats > 0` (must affect exactly 1 row)
7. commit — any failure rolls back everything

**Race guarantee (tested):** 10 parallel bookings of the same seat → exactly **one 201**, nine 409, one row, seats −1 once.

### GET `/reservations/my` — login
All reservations of the logged-in user (newest first), with nested `trip` and `user`.

### GET `/reservations/:id` — owner or ADMIN
403 for other students.

### PATCH `/reservations/:id/cancel` — owner or ADMIN
Atomic exactly-once cancellation: locks trip → locks reservation → `CONFIRMED→CANCELLED` conditional update (count must be 1, else **409**) → `remaining_seats + 1` guarded by shuttle capacity.
- first call → 200 with `reservationStatus: "CANCELLED"`
- second call → **409 already cancelled** (seat never restored twice)
- trips `IN_PROGRESS`/`COMPLETED` → 409 (cannot cancel a departed trip)

### GET `/reservations` — ADMIN only
Filters: `tripId`, `status`, `passengerName` (contains), `page`, `limit` → `{ data, meta }`.

---

## 7. Cache-Aside demo (`trip_lookup_cache`)

TTL = **5 minutes**. The cache stores **lookup metadata only** — never seat counts.

| Method | Path | Auth | Description |
|---|---|---|---|
| GET | `/cache/trips/:tripId` | public | See flow below |
| POST | `/cache/trips/:tripId/refresh` | ADMIN | Force rebuild, returns `source: "REFRESH"` |
| DELETE | `/cache/trips/:tripId` | ADMIN | Remove the row (404 if absent) · students → 403 |

**GET flow:**
```
row missing?            → MISS   (load from trips JOIN routes, upsert with expires_at = now+5min)
row expired?            → EXPIRED (same rebuild, note explains the refresh)
row fresh?              → HIT
```
```json
{ "source": "HIT",
  "note": "Cache entry is fresh - served without touching trips/routes again",
  "trip": { "tripId": 1001, "routeName": "Main Gate Loop", "departureTime": "…" },
  "cachedAt": "…", "expiresAt": "…" }
```
**Invalidation:** every admin `PATCH /trips/:id`, `DELETE /trips/:id`, route create/update/delete clears the affected cache rows automatically, so the next GET is a MISS.

---

## 8. Admin

### GET `/admin/stats` — ADMIN only
```json
{ "totalRoutes": 5, "totalShuttles": 5, "totalTrips": 2010, "totalReservations": 4062,
  "confirmedReservations": 4060, "availableSeats": 42475, "upcomingTrips": 0 }
```
`availableSeats` = SUM of `remaining_seats` over `SCHEDULED` trips; `upcomingTrips` = trips with `departure_time >= NOW()`.

---

## 9. Demo accounts (seeded)

| Role | Email | Password |
|---|---|---|
| ADMIN | `admin@campus.edu` | `Admin123!` |
| STUDENT | `student@campus.edu` | `Student123!` |

Created idempotently by `npx prisma db seed` (backend folder).

## 10. Endpoint summary (17 paths)

```
POST   /api/v1/auth/register          PUBLIC
POST   /api/v1/auth/login             PUBLIC
GET    /api/v1/auth/me                LOGIN
GET    /api/v1/routes                 PUBLIC      GET    /api/v1/routes/:id          PUBLIC
POST   /api/v1/routes                 ADMIN       PATCH  /api/v1/routes/:id          ADMIN
DELETE /api/v1/routes/:id             ADMIN
GET    /api/v1/shuttles               PUBLIC      GET    /api/v1/shuttles/:id        PUBLIC
POST   /api/v1/shuttles               ADMIN       PATCH  /api/v1/shuttles/:id        ADMIN
DELETE /api/v1/shuttles/:id           ADMIN
GET    /api/v1/trips                  PUBLIC      GET    /api/v1/trips/:id           PUBLIC
GET    /api/v1/trips/:id/seats        PUBLIC      POST   /api/v1/trips               ADMIN
PATCH  /api/v1/trips/:id              ADMIN       DELETE /api/v1/trips/:id           ADMIN
POST   /api/v1/reservations           LOGIN       GET    /api/v1/reservations/my     LOGIN
GET    /api/v1/reservations           ADMIN       GET    /api/v1/reservations/:id    OWNER/ADMIN
PATCH  /api/v1/reservations/:id/cancel OWNER/ADMIN
GET    /api/v1/cache/trips/:tripId    PUBLIC      POST   /api/v1/cache/trips/:tripId/refresh  ADMIN
DELETE /api/v1/cache/trips/:tripId    ADMIN
GET    /api/v1/admin/stats            ADMIN
GET    /api/docs                      PUBLIC (Swagger UI)
```
