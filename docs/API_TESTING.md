# API_TESTING — how the backend is verified

Two layers: an **automated Jest + Supertest suite** (runs against the real MySQL database)
and a **manual script** for demos. Nothing is mocked anywhere.

---

## 1. Automated suite

```powershell
# from repository root - MySQL must be running and backend/.env pointing at it
cd backend
npm install
npx prisma generate
npm test                # = jest --runInBand
```

Expected tail:

```
Test Suites: 6 passed, 6 total
Tests:       50 passed, 50 total
```

| Suite | File | Tests | What it proves |
|---|---|---|---|
| App basics | `test/app.e2e-spec.ts` | 6 | public browsing, 404/401 contract incl. `timestamp`, student→admin 403, unknown JSON field → 400, Swagger UI up |
| Auth | `test/auth.e2e-spec.ts` | 8 | register (no hash leaked), duplicate email 409, login ok/bad-password/unknown-user (same 401 message), `/auth/me`, garbage token 401 |
| Trips | `test/trips.e2e-spec.ts` | 8 | pagination `{data,meta}` (≥2,010), date/location/status filters, nested detail, seat map ↔ `remaining` consistency, 4-per-row labels, 404 |
| Reservations | `test/reservations.e2e-spec.ts` | 13 | booking in a transaction, JWT-owned `userId`, duplicate 409, **10-parallel same-seat race**, invalid seat 400, ghost trip 404, `/my` isolation, cross-user 403 (read + cancel), exactly-once cancel, cancelled-seat flip reuses the row |
| Cache | `test/cache.e2e-spec.ts` | 7 | MISS→populate, HIT, no seat fields in cache responses, EXPIRED→auto-refresh, admin PATCH invalidates (next read MISS), DELETE 403 student / 200 admin, rebuild after delete |
| Admin | `test/admin.e2e-spec.ts` | 8 | stats equal live DB counts, route/shuttle/trip CRUD, role gates 401/403, `remainingSeats` rejected 400, delete-with-references 409, reservation filters |

### How the fixtures work (why tests never corrupt the seeded data)

- Each suite logs in (or promotes) its own users with `@campus.test` emails.
- Admin-only actions in tests use an account created through the public register endpoint and
  then promoted to `ADMIN` in the database (the API never allows self-minted admins).
- Route/shuttle/trip fixtures are created via the API in `beforeAll` and deleted in `afterAll`
  (children first: reservations → trip → route → shuttle).
- `cleanupTestUsers(app)` deletes every `*@campus.test` account at the end of each suite.

After any run the database is back to its pristine state:

```
routes = 5 · shuttles = 5 · trips = 2010 · reservations = 4062 · users = 2 (seed accounts)
```

### The race test in detail (`reservations.e2e-spec.ts`)

```
10 different logged-in users POST /reservations for the SAME trip & SAME seat, in parallel
        │
        ▼
exactly one request → 201        (its transaction won the row lock)
nine requests       → 409        ("Seat already reserved")
        │
        ▼
database assertions:
  · exactly 1 row for (tripId, seat), status CONFIRMED
  · trips.remaining_seats decreased by exactly 1
```

This is only possible because booking runs `SELECT … FOR UPDATE` on the trip row inside one
transaction — the losers queue at the lock and re-read the fresh state.

### Error-path tests you can point at during the defense

| Scenario | Expected | Covered by |
|---|---|---|
| no token on a protected route | 401 `Authentication required` | app/auth suites |
| student calls `/admin/stats` | 403 `Permission denied` | app suite |
| unknown field in body (`role`, `userId`) | 400 `should not exist` | app suite |
| duplicate seat | 409 `Seat already reserved` | reservations suite |
| cancel twice | 200 then 409, seats restored once | reservations suite |
| delete route with trips | 409 | admin suite |
| cache DELETE as student | 403 | cache suite |

---

## 2. Manual test script (curl / PowerShell)

Backend on `:3000`, frontend on `:5173`. The same calls work through **either** port —
`:5173/api/...` goes through the Vite proxy.

```powershell
$B = "http://localhost:3000/api/v1"

# 1. public browse
Invoke-RestMethod "$B/routes"                       # 5 routes
Invoke-RestMethod "$B/trips?limit=3"                # { data, meta } with total 2010

# 2. login (student)
$login = Invoke-RestMethod -Method Post "$B/auth/login" `
  -ContentType "application/json" `
  -Body '{"email":"student@campus.edu","password":"Student123!"}'
$S = $login.accessToken

# 3. seat map
Invoke-RestMethod "$B/trips/1001/seats"             # capacity 24, occupied = 24 - remaining

# 4. book a seat (pick one that is AVAILABLE)
Invoke-RestMethod -Method Post "$B/reservations" -Headers @{Authorization="Bearer $S"} `
  -ContentType "application/json" `
  -Body '{"tripId":1004,"passengerName":"Manual Test","seatNumber":20}'   # → 201

# 5. same seat again → 409 (duplicate)
# 6. my reservations → shows the new row (userId from JWT)
Invoke-RestMethod "$B/reservations/my" -Headers @{Authorization="Bearer $S"}

# 7. cancel it → 200 ; cancel again → 409
# 8. cache demo: first GET = MISS, second = HIT
Invoke-RestMethod "$B/cache/trips/1002"
Invoke-RestMethod "$B/cache/trips/1002"

# 9. admin
$A = (Invoke-RestMethod -Method Post "$B/auth/login" -ContentType "application/json" `
      -Body '{"email":"admin@campus.edu","password":"Admin123!"}').accessToken
Invoke-RestMethod "$B/admin/stats" -Headers @{Authorization="Bearer $A"}
```

Swagger playground: open `http://localhost:3000/api/docs`, press **Authorize**, paste a token
from `/auth/login`, and execute any endpoint from the UI.

---

## 3. What "green" means for this project

1. `npm test` in `backend/` really ran (6 suites / 50 tests) — re-run it yourself.
2. The race test's four assertions (1×201, 9×409, one row, −1 seat) pass against live MySQL.
3. `prisma migrate status` reports *"Database schema is up to date!"* and all three CHECK
   constraints still exist (`information_schema.CHECK_CONSTRAINTS`).
4. Manual journey through the frontend proxy ends with the pristine row counts
   (5/5/2010/4062).
