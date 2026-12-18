# Campus Online Store — Final Project (`shop_lab`)

Database design and implementation for the *Database Fundamentals & Systems*
course report. The project uses the concepts taught in the twelve experiments
on one coherent e-commerce database and backs the design with measured and
behavioural tests.

- **DBMS:** MySQL 8.0 (verified on 8.0.44; requires ≥ 8.0.31 for
  `INTERSECT`/`EXCEPT`)
- **Client:** MySQL Workbench 8.0

## Quick links

- **Course report:** [Word](report/Final%20Project%20Report.docx) · [rendered PDF](report/Final%20Project%20Report.pdf)
- **SQL implementation:** `01_schema.sql` … `10_regression_tests.sql`
- **Schema diagram:** [report/figures/fig_er.png](report/figures/fig_er.png)
- **Verification evidence:** `results/selfcheck.txt`, `results/regression_tests.txt`, `results/privileges.txt`, `results/concurrency.txt`

**At a glance:** 11 tables · 14 foreign keys · 21 named CHECK constraints ·
7 views · 4 triggers · 2 stored procedures · 30,030 customers · 500,048 orders ·
1,500,067 order lines · 30/30 self-checks PASS · 22/22 behavioural assertions
PASS · 12.5x measured product-revenue speed-up.

## 1. What the project delivers

| Deliverable | File |
|---|---|
| Schema (DDL, 11 tables, constraints) | `01_schema.sql` |
| Hand-written business data | `02_seed_base.sql` |
| Deterministic bulk data generator | `03_generate_bulk.sql` |
| 22 analysis queries | `04_analysis.sql` |
| Views and `WITH CHECK OPTION` | `05_views.sql` |
| Users, grants and revokes | `05b_privileges.sql` |
| Performance analysis and index inventory | `06_performance.sql` |
| Self-check assertions | `07_selfcheck.sql` |
| Stock and order-total triggers | `08_triggers.sql` |
| Stored procedures, cursor and transactions | `09_procedures.sql` |
| Behavioural trigger/procedure regression tests | `10_regression_tests.sql` |
| Wall-clock benchmark harness | `bench/run_bench.sh` |
| Effective privilege checks | `bench/check_privileges.sh` |
| Concurrent order-placement check | `bench/check_concurrency.sh` |
| Finished report | `report/Final Project Report.docx` |
| Report builder | `report/build_report.py` |

## 2. Schema

The 11 relations are in 3NF, with one deliberate denormalisation:
`orders.total_amount`. Stock and total maintenance are enforced by triggers;
the large reporting query remains fast without recomputing 1.5M line rows.

```
categories ──< products >── suppliers
products ──< supplies >── suppliers
customers ──< orders ──< order_items >── products
orders ──< payments
order_items ──< returns
orders ──< inventory_movements >── products
customers ──< reviews >── products
```

Categories are hierarchical. A product may be assigned to either a parent or
a child category; Q18 exposes the complete paths with a recursive CTE.

## 3. Build and verify

Use a dedicated MySQL 8.0.31+ course instance with fresh demonstration
accounts. A full rebuild replaces project data in `shop_lab`.
Run from the repository root with Bash, Python 3, gzip and the MySQL client.
The examples use a local administrator with authentication configured in
the client option file. The standard connection is root on 127.0.0.1 port
3306. Set `SHOP_SOCKET` to use a local socket instead.

**Build from the SQL files**

The database archive is submitted separately for assessment. Use the included
seed data and deterministic generator to reproduce it locally. Set up the
administrator connection first, then choose two distinct local passwords
of 16–100 letters, digits or `@#%_!+=.-`. Existing users retain their
original passwords and grants.

```bash
read -rsp 'Clerk password ' SHOP_CLERK_PASSWORD; echo
read -rsp 'Analyst password ' SHOP_ANALYST_PASSWORD; echo
export SHOP_CLERK_PASSWORD SHOP_ANALYST_PASSWORD
bash run_all.sh full
unset SHOP_CLERK_PASSWORD SHOP_ANALYST_PASSWORD
```

Run `bash run_all.sh check` to check an existing build. The full build runs
the SQL stages, grants access after creating the procedure and checks the
expected demonstration errors in 05 and 08. Use a dedicated course instance.

## 4. Expected verification results

- **30/30 rows** in `07_selfcheck.sql` print `PASS`.
- The complete verification run records `10_regression_tests`, `cursor_report`,
  `11_privileges` and `12_concurrency` as `PASS` in `test_audit_results`.
- Division by customer returns `103 Chen Wei`; supplier division returns
  supplier 1.
- The seven curated unsold products are
  `107, 110, 111, 210, 302, 303, 304`.
- The `NOT IN` trap returns 0 orders while `NOT EXISTS` returns 500,005
  orders without inventory movements.
- The concurrent stock test accepts exactly one of two requests for 50 units
  of a product with stock 70 and leaves stock 20.

## 5. Coverage of the twelve experiments

| Exp | Topic | Where demonstrated |
|---|---|---|
| 1 | DDL and constraints | `01_schema.sql`, `07_selfcheck.sql` |
| 2 | DML | `02_seed_base.sql`, `03_generate_bulk.sql` |
| 3 | SELECT, LIKE, BETWEEN, IS NULL, DISTINCT, ORDER BY | Q01–Q02 |
| 4 | aggregates and joins | Q03–Q06 |
| 5 | UNION, UNION ALL, NOT and three-valued logic | Q07–Q09, Q21 |
| 6 | INTERSECT and EXCEPT | Q10–Q11 |
| 7 | IN/NOT IN and correlated subqueries | Q12–Q13 |
| 8 | SOME/ALL | Q14 |
| 9 | derived tables, CTEs and CTE + UPDATE | Q15–Q17, bulk rollup |
| 10 | views and `WITH CHECK OPTION` | `05_views.sql`, Q18 |
| 11 | privileges and constraint tests | `01_schema.sql`, `05b_privileges.sql`, `bench/check_privileges.sh` |
| 12 | procedures, cursor and transactions | `09_procedures.sql`, `10_regression_tests.sql` |

## 6. Performance evidence

The preserved Windows benchmark medians are:

| Test | Before | After | Factor | Cause |
|---|---:|---:|---:|---|
| P2 short date-range report | 167 ms | 30 ms | 5.6x | `idx_orders_date` |
| P3 revenue per product | 5,661 ms | 454 ms | 12.5x | covering index and removal of the redundant FK index |
| P4 `line_total > 500` | 412 ms | 83 ms | 5.0x | index on the stored generated column |
| P1 customer history | 31 ms | 31 ms | 1.0x | existing FK index already supports the 17-row lookup |
| P7 correlated / CTE | 2,406 / 2,421 ms | 2,128 / 2,142 ms | about 1.1x | dependent subquery and grouped CTE; no automatic decorrelation claim |
| P8 UNION / UNION ALL | 354 / 329 ms | 356 / 322 ms | about 1.0x | both benchmark states omit the status index |
| P9 analytical view | 326 ms | 325 ms | 1.0x | same underlying aggregation work |

`EXPLAIN ANALYZE` evidence is in `06_performance.sql`; the original wall-clock
runs are in `results/bench_before.txt` and `results/bench_after.txt`.

## 7. Known limits

- Bulk dates follow a deterministic modular pattern; they are benchmark data,
  not a claim of calendar-realistic customer behaviour.
- Inventory movements are synthetic examples and are **not** a reconciled
  opening-balance ledger. A production design needs opening balances and
  return-driven stock events.
- Changing the order or product key on a line is deliberately rejected; use
  `DELETE + INSERT` in one transaction.
- The two-session concurrency result covers overselling of one stock row;
  it does not test every concurrency pattern.
- Procedure creation uses the administrative definer. The clerk receives only
  `EXECUTE` on `sp_place_order`, while analyst access is view-only through a
  restricted reporting definer.

- MySQL cascades skip line triggers. To return stock, delete the lines
  explicitly before deleting the order header in one transaction.
- The historical Windows timings are preserved. The separate three-run
  status-index comparison is in `results/index_negative_result.txt`.
  Running `bench/run_bench.sh before` drops indexes. Restore them with
  `06_performance.sql` before measuring the after state.

## 8. Produce the electronic database file

```bash
bash export.sh -u root
```

The export script writes a compressed archive with portable object definers.
Run `bash run_all.sh access` after import to bind the reporting views to the
locked account. The report files are the final edited versions. The Python
scripts in `report/` are editable drafts and may produce different pagination.
