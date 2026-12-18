-- ============================================================================
-- File 06 - Performance analysis (report section 4)
-- ============================================================================
-- Measurement methodology
--   1. same schema, same data, same server (MySQL 8.0, InnoDB)
--   2. each workload statement is captured with EXPLAIN ANALYZE (server-side
--      actual time, so client start-up overhead is excluded)
--   3. indexes are created afterwards and the identical statements are rerun
--   4. bench/run_bench.sh adds wall-clock medians of 5 runs per state
--
-- Measured on the delivery machine (MySQL 8.0.44, Windows, median of 5 runs;
-- client round-trip overhead ~30 ms):
--   P2  month range            167 ms  ->   30 ms   (5.6x)  date index
--   P3  revenue per product   5661 ms  ->  454 ms  (12.5x)  covering index +
--                                                           removal of the
--                                                           redundant FK index
--   P4  filtered line scan     412 ms  ->   83 ms   (5.0x)  generated-column
--                                                           index
--   P1  customer history        31 ms  ->   31 ms   (no change: the FK index
--                                                    already served it and the
--                                                    sort is only ~50 rows)
--   P5  product price band      30 ms  ->   32 ms   (no change: 3k-row table)
--   P6  IN / EXISTS / JOIN      identical plans and timings (optimiser
--                               normalises all three formulations)
--   P7  correlated vs CTE      2406/2421 ms -> 2128/2142 ms (both improve,
--                               the CTE no longer has an advantage)
--   P8  status index           measured: 29/30 ms WITH the index versus
--                               29/31 ms WITHOUT it -> no benefit, so the index
--                               was removed (a 6-value column is too coarse to
--                               index). In a smaller-buffer containerised test
--                               the same index was actively harmful (522 ms vs
--                               358 ms), which is why this is documented as a
--                               rejected hypothesis rather than a speed-up.
-- ============================================================================

USE shop_lab;

-- ----------------------------------------------------------------------------
-- A. Dataset size (context for every number below)
-- ----------------------------------------------------------------------------
SELECT table_name,
       table_rows,
       ROUND(data_length / 1024 / 1024, 1) AS data_mb,
       ROUND(index_length / 1024 / 1024, 1) AS index_mb
FROM information_schema.tables
WHERE table_schema = 'shop_lab'
ORDER BY table_rows DESC;

-- ============================================================================
-- B. BASELINE (no secondary indexes)
-- ============================================================================

-- P1 | customer order history: equality + sort + limit
--      (the FK index already serves the equality; the question is whether the
--       composite index removes the filesort - see section D)
EXPLAIN ANALYZE
SELECT order_id, order_date, status, total_amount
FROM orders
WHERE customer_id = 1005
ORDER BY order_date DESC
LIMIT 10;

-- P2 | one month of orders: date-range reporting
EXPLAIN ANALYZE
SELECT COUNT(*) AS orders_in_month, ROUND(SUM(total_amount), 2) AS revenue
FROM orders
WHERE order_date >= '2026-12-01'
  AND order_date <  '2027-01-01';

-- P3 | revenue per product over all order lines: full-table aggregate
EXPLAIN ANALYZE
SELECT product_id, ROUND(SUM(line_total), 2) AS revenue
FROM order_items
GROUP BY product_id
ORDER BY revenue DESC
LIMIT 10;

-- P4 | selective predicate on the STORED generated column
EXPLAIN ANALYZE
SELECT COUNT(*) AS expensive_lines
FROM order_items
WHERE line_total > 500;

-- P5 | category price band (products is small: index should NOT matter)
EXPLAIN ANALYZE
SELECT product_id, product_name, unit_price
FROM products
WHERE category_id = 8
  AND product_id <= 406
  AND unit_price BETWEEN 40 AND 100
ORDER BY unit_price;

-- P6a | IN subquery
EXPLAIN ANALYZE
SELECT COUNT(DISTINCT customer_id) AS buyers
FROM orders
WHERE order_id IN (SELECT order_id FROM order_items WHERE product_id = 201);

-- P6b | EXISTS correlated subquery (same question)
EXPLAIN ANALYZE
SELECT COUNT(*) AS buyers
FROM (
  SELECT DISTINCT o.customer_id
  FROM orders AS o
  WHERE EXISTS (
    SELECT 1 FROM order_items AS oi
    WHERE oi.order_id = o.order_id AND oi.product_id = 201
  )
) AS x;

-- P6c | JOIN formulation (same question)
EXPLAIN ANALYZE
SELECT COUNT(DISTINCT o.customer_id) AS buyers
FROM orders AS o
JOIN order_items AS oi ON oi.order_id = o.order_id
WHERE oi.product_id = 201;

-- P7a | correlated aggregate that must touch order lines
EXPLAIN ANALYZE
SELECT COUNT(*) AS high_value_customers
FROM customers AS c
WHERE (SELECT COALESCE(SUM(oi.line_total), 0)
       FROM orders AS o
       JOIN order_items AS oi ON oi.order_id = o.order_id
       WHERE o.customer_id = c.customer_id) > 100000;

-- P7b | the same question with a CTE (one aggregation instead of 30,030)
EXPLAIN ANALYZE
WITH spend AS (
  SELECT c.customer_id, COALESCE(SUM(oi.line_total), 0) AS total_spend
  FROM customers AS c
  LEFT JOIN orders      AS o  ON o.customer_id = c.customer_id
  LEFT JOIN order_items AS oi ON oi.order_id  = o.order_id
  GROUP BY c.customer_id
)
SELECT COUNT(*) AS high_value_customers
FROM spend
WHERE total_spend > 100000;

-- P8a | UNION removes duplicates (sort/hash over the union)
EXPLAIN ANALYZE
SELECT COUNT(*) AS distinct_customers
FROM (
  SELECT customer_id FROM orders WHERE order_date >= '2026-01-01'
  UNION
  SELECT customer_id FROM orders WHERE status = 'delivered'
) AS u;

-- P8b | UNION ALL keeps duplicates (no dedup step)
EXPLAIN ANALYZE
SELECT COUNT(*) AS total_rows
FROM (
  SELECT customer_id FROM orders WHERE order_date >= '2026-01-01'
  UNION ALL
  SELECT customer_id FROM orders WHERE status = 'delivered'
) AS ua;

-- P9 | analytical view (CTE + window function) over base tables
EXPLAIN ANALYZE
SELECT * FROM v_monthly_revenue ORDER BY month;

-- ============================================================================
-- C. INDEX CREATION (the optimisation itself)
-- ============================================================================
-- The two helper procedures make the DDL idempotent, so this file can be rerun
-- without "Duplicate key name" errors (and they demonstrate dynamic SQL).
DROP PROCEDURE IF EXISTS create_index_if_missing;
DELIMITER $$
CREATE PROCEDURE create_index_if_missing(
  IN p_table VARCHAR(64), IN p_index VARCHAR(64), IN p_columns VARCHAR(255))
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.statistics
    WHERE table_schema = DATABASE()
      AND table_name  = p_table
      AND index_name  = p_index
  ) THEN
    SET @ddl = CONCAT('CREATE INDEX ', p_index, ' ON ', p_table, ' (', p_columns, ')');
    PREPARE stmt FROM @ddl;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS drop_index_if_exists;
DELIMITER $$
CREATE PROCEDURE drop_index_if_exists(IN p_table VARCHAR(64), IN p_index VARCHAR(64))
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.statistics
    WHERE table_schema = DATABASE()
      AND table_name  = p_table
      AND index_name  = p_index
  ) THEN
    SET @ddl = CONCAT('ALTER TABLE ', p_table, ' DROP INDEX ', p_index);
    PREPARE stmt FROM @ddl;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
  END IF;
END$$
DELIMITER ;

-- P1: equality on customer_id + ORDER BY order_date  -> composite index
CALL create_index_if_missing('orders', 'idx_orders_customer_date', 'customer_id, order_date');

-- P2: pure date-range reporting
CALL create_index_if_missing('orders', 'idx_orders_date', 'order_date');

-- P3/P6: group by product and sum the generated column -> COVERING index
CALL create_index_if_missing('order_items', 'idx_items_product_total', 'product_id, line_total');

-- P4: selective filter on the generated column
CALL create_index_if_missing('order_items', 'idx_items_line_total', 'line_total');

-- P5: category + price band
CALL create_index_if_missing('products', 'idx_products_category_price', 'category_id, unit_price');

-- P8: index on a low-selectivity column (status has 6 distinct values).
--    It is created here on purpose to test the hypothesis that it helps...
CALL create_index_if_missing('orders', 'idx_orders_status', 'status');

-- ...and P8 below shows that it makes the query 1.6x SLOWER, so it is dropped
-- again at the end of section D. This is the empirical part of the report.

-- The implicit single-column FK index on order_items.product_id is redundant
-- once the covering index exists. While it is present, MySQL's optimiser
-- prefers it over the covering index for P3 (6.3 s vs 0.42 s with FORCE INDEX),
-- because it is narrower. Removing it lets the optimiser use the covering
-- index for both the FK check and the aggregate.
CALL drop_index_if_exists('order_items', 'fk_items_product');

DROP PROCEDURE create_index_if_missing;
DROP PROCEDURE drop_index_if_exists;

-- Refresh optimiser statistics after the DDL and the bulk load
ANALYZE TABLE orders, order_items, products, customers;

-- ============================================================================
-- D. AFTER OPTIMISATION - identical statements
-- ============================================================================

-- P1
EXPLAIN ANALYZE
SELECT order_id, order_date, status, total_amount
FROM orders
WHERE customer_id = 1005
ORDER BY order_date DESC
LIMIT 10;

-- P2
EXPLAIN ANALYZE
SELECT COUNT(*) AS orders_in_month, ROUND(SUM(total_amount), 2) AS revenue
FROM orders
WHERE order_date >= '2026-12-01'
  AND order_date <  '2027-01-01';

-- P3
EXPLAIN ANALYZE
SELECT product_id, ROUND(SUM(line_total), 2) AS revenue
FROM order_items
GROUP BY product_id
ORDER BY revenue DESC
LIMIT 10;

-- P4
EXPLAIN ANALYZE
SELECT COUNT(*) AS expensive_lines
FROM order_items
WHERE line_total > 500;

-- P5
EXPLAIN ANALYZE
SELECT product_id, product_name, unit_price
FROM products
WHERE category_id = 8
  AND product_id <= 406
  AND unit_price BETWEEN 40 AND 100
ORDER BY unit_price;

-- P6a
EXPLAIN ANALYZE
SELECT COUNT(DISTINCT customer_id) AS buyers
FROM orders
WHERE order_id IN (SELECT order_id FROM order_items WHERE product_id = 201);

-- P6b
EXPLAIN ANALYZE
SELECT COUNT(*) AS buyers
FROM (
  SELECT DISTINCT o.customer_id
  FROM orders AS o
  WHERE EXISTS (
    SELECT 1 FROM order_items AS oi
    WHERE oi.order_id = o.order_id AND oi.product_id = 201
  )
) AS x;

-- P6c
EXPLAIN ANALYZE
SELECT COUNT(DISTINCT o.customer_id) AS buyers
FROM orders AS o
JOIN order_items AS oi ON oi.order_id = o.order_id
WHERE oi.product_id = 201;

-- P7a
EXPLAIN ANALYZE
SELECT COUNT(*) AS high_value_customers
FROM customers AS c
WHERE (SELECT COALESCE(SUM(oi.line_total), 0)
       FROM orders AS o
       JOIN order_items AS oi ON oi.order_id = o.order_id
       WHERE o.customer_id = c.customer_id) > 100000;

-- P7b
EXPLAIN ANALYZE
WITH spend AS (
  SELECT c.customer_id, COALESCE(SUM(oi.line_total), 0) AS total_spend
  FROM customers AS c
  LEFT JOIN orders      AS o  ON o.customer_id = c.customer_id
  LEFT JOIN order_items AS oi ON oi.order_id  = o.order_id
  GROUP BY c.customer_id
)
SELECT COUNT(*) AS high_value_customers
FROM spend
WHERE total_spend > 100000;

-- P8a (with the status index still present)
EXPLAIN ANALYZE
SELECT COUNT(*) AS distinct_customers
FROM (
  SELECT customer_id FROM orders WHERE order_date >= '2026-01-01'
  UNION
  SELECT customer_id FROM orders WHERE status = 'delivered'
) AS u;

-- P8b (with the status index still present)
EXPLAIN ANALYZE
SELECT COUNT(*) AS total_rows
FROM (
  SELECT customer_id FROM orders WHERE order_date >= '2026-01-01'
  UNION ALL
  SELECT customer_id FROM orders WHERE status = 'delivered'
) AS ua;

-- P9
EXPLAIN ANALYZE
SELECT * FROM v_monthly_revenue ORDER BY month;

-- ============================================================================
-- D2. NEGATIVE RESULT: remove the low-selectivity index and re-measure
-- ============================================================================
ALTER TABLE orders DROP INDEX idx_orders_status;

-- P8a again: the optimiser is back to a scan/hash plan
EXPLAIN ANALYZE
SELECT COUNT(*) AS distinct_customers
FROM (
  SELECT customer_id FROM orders WHERE order_date >= '2026-01-01'
  UNION
  SELECT customer_id FROM orders WHERE status = 'delivered'
) AS u;

-- P8b again
EXPLAIN ANALYZE
SELECT COUNT(*) AS total_rows
FROM (
  SELECT customer_id FROM orders WHERE order_date >= '2026-01-01'
  UNION ALL
  SELECT customer_id FROM orders WHERE status = 'delivered'
) AS ua;

-- ============================================================================
-- E. Index inventory (what the optimiser can use now)
-- ============================================================================
SELECT table_name, index_name,
       GROUP_CONCAT(column_name ORDER BY seq_in_index) AS indexed_columns,
       non_unique
FROM information_schema.statistics
WHERE table_schema = 'shop_lab'
GROUP BY table_name, index_name, non_unique
ORDER BY table_name, index_name;
