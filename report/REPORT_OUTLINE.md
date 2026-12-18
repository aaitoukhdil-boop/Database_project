# Course Report — source outline

The submitted report is based on this package. The content follows the
course template and uses only results supported by the current SQL scripts and
verification evidence.

## Required structure

1. Introduction
   - database development
   - database-system development
   - frontier research
2. Database applications
3. Specific application case
   - requirements and scope
   - conceptual design
   - logical design and normalisation
   - physical design and DDL
   - query implementation
   - views and security
   - stock and order-total triggers
   - procedures and transactions
   - verification and known limits
4. Performance analysis
5. Conclusions
6. References

## Formatting

- A4 portrait, except the landscape physical-schema page
- Times New Roman text; 1.25× paragraph spacing
- table of contents
- abstract of 150–300 words and five keywords
- more than 3,000 words
- electronic database dump submitted separately

## Verification evidence

- `results/selfcheck.txt`: 30/30 project assertions pass
- `results/regression_tests.txt`: 22 behavioural assertions pass
- `results/privileges.txt`: effective clerk/analyst permissions pass
- `results/concurrency.txt`: two-session overselling test passes
- `results/bench_before.txt` and `results/bench_after.txt`: preserved
  Windows benchmark medians

## Important implementation claims

- The product-revenue aggregation is 12.5× faster after the covering index
  replaces the redundant single-column FK index.
- The short date-range query uses the date index and touches seven rows in
  the supplied deterministic data.
- P7 compares a dependent subquery with a grouped CTE; it does **not**
  claim automatic decorrelation.
- The low-selectivity `status` index is a documented rejected hypothesis.
- Inventory data is synthetic and disclosed as non-reconciled; stock and
  order totals are maintained for the tested order-line operations.
