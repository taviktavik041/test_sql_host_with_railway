# A02 — Campus Shuttle Seats

A complete, beginner-friendly, executable **MySQL 8.4** course project: schema, sample data, stored procedure, transactions, indexes, read-only reporting account, R1/R2 distribution simulation, Cache-Aside cache simulation, backup/restore, and a PASS/FAIL verification suite.

| | |
|---|---|
| **Project** | A02 — Campus Shuttle Seats |
| **Database** | `a02_campus_shuttle` (MySQL 8.4, InnoDB, utf8mb4) |
| **Tables** | 4 business tables + 1 cache table |
| **Design concept** | Cache-Aside Caching (SQL simulation, not Redis) |
| **Team** | 4 members — **leader: AOV CHEASIN** |
| **Verified on** | MySQL 8.4.4 — full sequence `00 → 14` runs clean, `13_verification.sql` prints `ALL CHECKS PASSED` |

## Repository layout

```
test_sql_host_with_railway/
├── README.md
├── database/
│   ├── 00_reset_database.sql          # OPTIONAL destructive reset
│   ├── 01_schema.sql                  # database + 5 tables, PK/FK/CHECK
│   ├── 02_seed_data.sql               # 5 routes, 5 shuttles, 10 trips, 62 reservations
│   ├── 03_generate_sample_data.sql    # +2,000 trips / +4,000 reservations (deterministic)
│   ├── 04_constraints_indexes.sql     # FK/CHECK verification, capacity triggers, indexes
│   ├── 05_reservation_procedure.sql   # sp_reserve_seat (lock, validate, commit/rollback)
│   ├── 06_transaction_tests.sql       # TEST 1-4: success / duplicate / full / rollback
│   ├── 07_reporting_account.sql       # read-only user (SELECT only, denied writes)
│   ├── 08_report_query.sql            # 3 reports: all trips / one date / by route
│   ├── 09_explain_index_test.sql      # EXPLAIN before vs after index (real output)
│   ├── 10_distribution_test.sql       # R1/R2 alternating reads, fallback, write routing
│   ├── 11_cache_aside.sql             # MISS → populate → HIT → invalidate → refresh
│   ├── 12_backup_restore.sql          # mysqldump commands + restore verification
│   ├── 13_verification.sql            # V01-V12 PASS/FAIL of the whole project
│   └── 14_all_tests.sql               # execution sequence + read-only smoke summary
└── docs/
    ├── SQL_TODO.md                    # checklist with owners, files, expected output, evidence
    ├── SQL_EXECUTION_GUIDE.md         # per-file: what/why/when/command/output/errors
    ├── TABLE_REFERENCE.md             # columns, constraints, ERD, indexes, triggers
    ├── EXPECTED_RESULTS.md            # captured real outputs for every test
    └── PROJECT_SQL_OVERVIEW.md        # scenario, design topics, team, assumptions
```

## Quick start (MySQL CLI)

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

## The business example in one call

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

## Team ownership

| Member | Role | Files |
|---|---|---|
| Member 1 | Setup and Caching | 01, 02, 03, 04, 07, 11 |
| Member 2 | Transactions | 05, 06 |
| Member 3 | Query and Distribution | 08, 09, 10 |
| Member 4 | Backup and Verification + docs | 12, 13, 14, docs/ |
| **AOV CHEASIN** | **Team leader** — consistency review of all scripts | all |

## Documentation map

- [`docs/SQL_TODO.md`](docs/SQL_TODO.md) — phase-by-phase checklist (owner, file, expected output, status, evidence)
- [`docs/SQL_EXECUTION_GUIDE.md`](docs/SQL_EXECUTION_GUIDE.md) — how to run every file, common errors, verification
- [`docs/TABLE_REFERENCE.md`](docs/TABLE_REFERENCE.md) — ERD, columns, constraints, indexes, triggers, procedure
- [`docs/EXPECTED_RESULTS.md`](docs/EXPECTED_RESULTS.md) — captured outputs of every test (real MySQL 8.4.4 run)
- [`docs/PROJECT_SQL_OVERVIEW.md`](docs/PROJECT_SQL_OVERVIEW.md) — scenario, design concepts, team, assumptions

## Security notes

- The only credential in this repo is the **placeholder** reporting password `ChangeMe_Report_2026!` (documented as a placeholder). No real secrets are committed.
- `07_reporting_account.sql` grants `SELECT` only; writes are demonstrated to fail with `ERROR 1142`.
- `00_reset_database.sql` deletes the whole project database — run it only when you mean to.
