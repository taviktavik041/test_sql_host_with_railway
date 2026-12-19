# A02 — Campus Shuttle Seats

Two deliverables in one repository:

1. **The SQL course project** — a complete, beginner-friendly, executable **MySQL 8.4** project: schema, sample data, stored procedure, transactions, indexes, read-only reporting account, R1/R2 distribution simulation, Cache-Aside cache simulation, backup/restore, and a PASS/FAIL verification suite. *(frozen — unchanged)*
2. **The full-stack application** — a Vue 3 + TypeScript frontend and a NestJS + Prisma backend that drive the **same live database** through a REST API: browse/search trips, live seat maps, transactional reservations with row locking, cancellation, JWT auth with student/admin roles, and a Cache-Aside demo.

| | |
|---|---|
| **Project** | A02 — Campus Shuttle Seats |
| **Database** | `a02_campus_shuttle` (MySQL 8.4, InnoDB, utf8mb4) — shared by SQL scripts and API |
| **Tables** | 4 business tables + 1 cache table + `users` (API login) + 2 simulation tables |
| **API** | NestJS + Prisma, REST under `/api/v1`, Swagger at `/api/docs` |
| **Frontend** | Vue 3 + TS + Vite + Tailwind + Vue Router + Pinia |
| **Design concept** | Cache-Aside Caching (SQL simulation, not Redis) |
| **Team** | 4 members — **leader: AOV CHEASIN** |
| **Verified on** | MySQL 8.4.4 — SQL sequence `00 → 14` runs clean (`ALL CHECKS PASSED`); API test suite **50/50 passing** incl. a 10-way same-seat race test |

## Repository layout

```
test_sql_host_with_railway/
├── README.md                     # this file
├── package.json                  # convenience scripts (install/dev/test for both apps)
├── database/                     # SQL deliverables — FROZEN, never modified by API work
│   ├── 00_reset_database.sql     # OPTIONAL destructive reset
│   ├── 01_schema.sql             # database + 5 tables, PK/FK/CHECK
│   ├── 02_seed_data.sql          # 5 routes, 5 shuttles, 10 trips, 62 reservations
│   ├── 03_generate_sample_data.sql  # +2,000 trips / +4,000 reservations (deterministic)
│   ├── 04_constraints_indexes.sql
│   ├── 05_reservation_procedure.sql  # sp_reserve_seat (lock, validate, commit/rollback)
│   ├── 06_transaction_tests.sql
│   ├── 07_reporting_account.sql
│   ├── 08_report_query.sql
│   ├── 09_explain_index_test.sql
│   ├── 10_distribution_test.sql
│   ├── 11_cache_aside.sql
│   ├── 12_backup_restore.sql
│   ├── 13_verification.sql       # → ALL CHECKS PASSED
│   └── 14_all_tests.sql
├── backend/                      # NestJS + Prisma REST API
│   ├── prisma/                   # schema.prisma, seed.ts, migrations/
│   ├── src/                      # auth, routes, shuttles, trips, reservations, cache, admin
│   └── test/                     # Jest + Supertest e2e suites (real MySQL)
├── frontend/                     # Vue 3 SPA (student + admin pages)
│   └── src/                      # services, stores, router, components, views
└── docs/
    ├── API_TODO.md               # full-stack checklist: owner / files / expected / test / status
    ├── API_DOCUMENTATION.md      # every endpoint with examples and error codes
    ├── API_TESTING.md            # automated suites + manual script
    ├── SYSTEM_ARCHITECTURE.md    # layers, schema changes, transaction & cache design
    ├── FRONTEND_GUIDE.md         # how the Vue app is structured
    ├── SQL_TODO.md               # SQL checklist (unchanged)
    ├── SQL_EXECUTION_GUIDE.md    # per-file SQL instructions (unchanged)
    ├── TABLE_REFERENCE.md        # columns, constraints, ERD, indexes (unchanged)
    ├── EXPECTED_RESULTS.md       # captured real SQL outputs (unchanged)
    └── PROJECT_SQL_OVERVIEW.md   # scenario, design topics, team (unchanged)
```

---

## Quick start (PowerShell, full stack)

Prerequisites: **Node.js 20+**, **MySQL 8.4** running with database `a02_campus_shuttle`.

```powershell
# 0) install everything (root script installs backend + frontend)
npm run install:all

# 1) database - already created by database/01..03 (see SQL section below if rebuilding)
#    register the Prisma models against the LIVE database (once):
cd backend
npx prisma generate
npx prisma migrate status          # → "Database schema is up to date!"
npx prisma db seed                 # creates the two demo accounts (idempotent)
cd ..

# 2) API on http://localhost:3000/api/v1  (Swagger: http://localhost:3000/api/docs)
npm run dev:backend

# 3) Frontend on http://localhost:5173  (proxies /api → :3000)
npm run dev:frontend
```

Open **http://localhost:5173** and log in with the seeded accounts:

| Role | Email | Password |
|---|---|---|
| ADMIN | `admin@campus.edu` | `Admin123!` |
| STUDENT | `student@campus.edu` | `Student123!` |

```powershell
# tests (backend, runs against the real MySQL - 6 suites / 50 tests)
cd backend
npm test

# production build checks
cd ..\frontend
npm run build        # vue-tsc + vite build must finish with "✓ built"
```

> **Never run `npx prisma migrate dev`** on this database — Prisma cannot represent the MySQL
> CHECK constraints and a generated migration could drop them. Future schema changes:
> generate SQL with `prisma migrate diff --from-schema-datamodel … --to-schema-datamodel …`,
> review it (must be additive), apply manually, then `prisma migrate resolve --applied <name>`.
> Details: [`docs/SYSTEM_ARCHITECTURE.md`](docs/SYSTEM_ARCHITECTURE.md) §5.

---

## The SQL project (unchanged deliverables)

### Run the scripts (MySQL CLI)

```bash
# 1. run the scripts in order (00 is optional/destructive)
mysql -u root -p < database/01_schema.sql
mysql -u root -p < database/02_seed_data.sql
mysql -u root -p < database/03_generate_sample_data.sql
mysql -u root -p < database/04_constraints_indexes.sql
mysql -u root -p < database/05_reservation_procedure.sql
mysql -u root -p < database/06_transaction_tests.sql
mysql -u root -p < database/07_reporting_account.sql
mysql -u root -p < database/08_report_query.sql
mysql -u root -p < database/09_explain_index_test.sql
mysql -u root -p < database/10_distribution_test.sql
mysql -u root -p < database/11_cache_aside.sql
# terminal: follow PART A of 12_backup_restore.sql (mysqldump + restore)
mysql -u root -p < database/12_backup_restore.sql
mysql -u root -p < database/13_verification.sql      # -> ALL CHECKS PASSED
mysql -u root -p < database/14_all_tests.sql
```

**MySQL Workbench:** open each file in order and press the lightning-bolt *Execute*.

Full instructions, expected outputs and troubleshooting per file: **[`docs/SQL_EXECUTION_GUIDE.md`](docs/SQL_EXECUTION_GUIDE.md)**.

### The business example in one call

```sql
SET @msg = '';
CALL sp_reserve_seat(1001, 'Dara', 3, @msg);
SELECT @msg;
-- SUCCESS: reservation #… confirmed for Dara - trip 1001, seat 3; remaining seats now 9.
```

- reservation inserted **and** `remaining_seats` 10 → 9 in **one transaction**
- duplicate seat → `FAILED: seat … already reserved`
- full trip → `FAILED: no seats remaining on trip 1010.`
- any failure → **everything rolled back**, no partial rows

The API implements the same strategy in application code (`SELECT … FOR UPDATE` + guarded
counter updates) so the web app can book seats safely — see
[`docs/SYSTEM_ARCHITECTURE.md`](docs/SYSTEM_ARCHITECTURE.md) §4.

---

## Team ownership

| Member | Role | SQL files | Full-stack areas |
|---|---|---|---|
| Member 1 | Setup and Caching | 01, 02, 03, 04, 07, 11 | Frontend foundation (scaffold, router, stores, components) |
| Member 2 | Transactions | 05, 06 | Student features (search, seat map, booking pages) |
| Member 3 | Query and Distribution | 08, 09, 10 | Backend API (Nest modules, Prisma, transactions, cache) |
| Member 4 | Backup and Verification + docs | 12, 13, 14, docs/ | Admin pages + QA/docs |
| **AOV CHEASIN** | **Team leader** — consistency review of all scripts, integration sign-off | all | API contract, end-to-end verification |

## Documentation map

**Full-stack**

- [`docs/API_TODO.md`](docs/API_TODO.md) — phase-by-phase checklist (owner, files, expected output, test, status)
- [`docs/API_DOCUMENTATION.md`](docs/API_DOCUMENTATION.md) — every endpoint, examples, error contract
- [`docs/API_TESTING.md`](docs/API_TESTING.md) — automated suites, the race test, manual script
- [`docs/SYSTEM_ARCHITECTURE.md`](docs/SYSTEM_ARCHITECTURE.md) — layers, schema changes, transaction & cache design
- [`docs/FRONTEND_GUIDE.md`](docs/FRONTEND_GUIDE.md) — Vue app structure and conventions

**SQL (unchanged)**

- [`docs/SQL_TODO.md`](docs/SQL_TODO.md) — phase-by-phase checklist (owner, file, expected output, status, evidence)
- [`docs/SQL_EXECUTION_GUIDE.md`](docs/SQL_EXECUTION_GUIDE.md) — how to run every file, common errors, verification
- [`docs/TABLE_REFERENCE.md`](docs/TABLE_REFERENCE.md) — ERD, columns, constraints, indexes, triggers, procedure
- [`docs/EXPECTED_RESULTS.md`](docs/EXPECTED_RESULTS.md) — captured outputs of every test (real MySQL 8.4.4 run)
- [`docs/PROJECT_SQL_OVERVIEW.md`](docs/PROJECT_SQL_OVERVIEW.md) — scenario, design concepts, team, assumptions

## Security notes

- No real secrets are committed: `backend/.env` and `frontend/.env` are git-ignored;
  `.env.example` files carry placeholders only. The JWT secret in local dev is a throwaway value.
- The only credential in the SQL scripts is the **placeholder** reporting password
  `ChangeMe_Report_2026!` (documented as a placeholder).
- `07_reporting_account.sql` grants `SELECT` only; writes fail with `ERROR 1142`.
- `00_reset_database.sql` deletes the whole project database — run it only when you mean to.
- API auth: bcrypt password hashes, JWT bearer tokens, role checks server-side;
  clients can never choose their own `userId`/`role` (rejected with 400).
