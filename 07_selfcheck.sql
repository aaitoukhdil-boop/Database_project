-- ============================================================================
-- File 07 - Self-check: every important property of the build is asserted.
-- Run it after all regression and access tests. Each row prints PASS or FAIL, so the whole project can
-- be validated with one command:
--   bash run_all.sh check
-- ============================================================================

USE shop_lab;

SELECT 'schema: 11 project tables' AS check_name,
       CASE WHEN COUNT(*) = 11 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END AS result
FROM information_schema.tables
WHERE table_schema = 'shop_lab' AND table_type = 'BASE TABLE'
  AND table_name IN ('categories','suppliers','products','supplies','customers',
                     'orders','order_items','payments','returns','reviews',
                     'inventory_movements')
UNION ALL
SELECT 'data: customers >= 30,030',
       CASE WHEN COUNT(*) >= 30030 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM customers
UNION ALL
SELECT 'data: orders >= 500,048',
       CASE WHEN COUNT(*) >= 500048 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM orders
UNION ALL
SELECT 'data: order_items >= 1,500,067',
       CASE WHEN COUNT(*) >= 1500067 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM order_items
UNION ALL
SELECT 'data: bulk returns generated (> 5,000)',
       CASE WHEN COUNT(*) > 5000 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM returns
UNION ALL
SELECT 'integrity: orders total_amount matches order_items',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ' drifted)') END
FROM orders AS o
JOIN (SELECT order_id, SUM(line_total) AS total
      FROM order_items GROUP BY order_id) AS t
  ON t.order_id = o.order_id
WHERE o.total_amount <> t.total
UNION ALL
SELECT 'integrity: no orphan order lines',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM order_items AS oi
LEFT JOIN orders AS o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'integrity: no orphan payments',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM payments AS p
LEFT JOIN orders AS o ON o.order_id = p.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'integrity: no negative totals',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM orders WHERE total_amount < 0
UNION ALL
SELECT 'integrity: generated column line_total is consistent',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM order_items
WHERE line_total <> ROUND(quantity * unit_price * (1 - discount_pct / 100), 2)
UNION ALL
-- Q19 division: only the curated customer 103 bought all six Database books
SELECT 'query: division returns exactly customer 103',
       CASE WHEN COUNT(*) = 1 AND MIN(customer_id) = 103 THEN 'PASS'
            ELSE CONCAT('FAIL (', COUNT(*), ' rows)') END
FROM (
  SELECT c.customer_id
  FROM customers AS c
  WHERE c.customer_id <= 130
    AND NOT EXISTS (
          SELECT 1 FROM products AS p
          WHERE p.category_id = 8 AND p.product_id <= 406
            AND NOT EXISTS (
                  SELECT 1 FROM orders AS o
                  JOIN order_items AS oi ON oi.order_id = o.order_id
                  WHERE o.customer_id = c.customer_id
                    AND oi.product_id  = p.product_id
                    AND o.status <> 'cancelled'
                )
        )
) AS division_result
UNION ALL
-- Q20 supplier division: only supplier 1 covers all six Database books
SELECT 'query: supplier division returns exactly supplier 1',
       CASE WHEN COUNT(*) = 1 AND MIN(supplier_id) = 1 THEN 'PASS'
            ELSE CONCAT('FAIL (', COUNT(*), ' rows)') END
FROM (
  SELECT s.supplier_id
  FROM suppliers AS s
  WHERE NOT EXISTS (
          SELECT 1 FROM products AS p
          WHERE p.category_id = 8 AND p.product_id <= 406
            AND NOT EXISTS (
                  SELECT 1 FROM supplies AS sp
                  WHERE sp.supplier_id = s.supplier_id
                    AND sp.product_id  = p.product_id
                )
        )
) AS sdiv
UNION ALL
SELECT 'query: NOT IN over a NULL column returns nothing (trap)',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM orders
WHERE order_id NOT IN (SELECT ref_order_id FROM inventory_movements)
UNION ALL
SELECT 'query: NOT EXISTS finds orders without movements',
       CASE WHEN COUNT(*) > 490000 THEN 'PASS'
            ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM orders AS o
WHERE NOT EXISTS (SELECT 1 FROM inventory_movements AS m
                  WHERE m.ref_order_id = o.order_id)
UNION ALL
SELECT 'query: seven curated products have no sales',
       CASE WHEN COUNT(*) = 7 AND
                 GROUP_CONCAT(product_id ORDER BY product_id) =
                 '107,110,111,210,302,303,304'
            THEN 'PASS' ELSE 'FAIL (unexpected unsold set)' END
FROM (
  SELECT p.product_id
  FROM products AS p
  LEFT JOIN order_items AS oi ON oi.product_id = p.product_id
  WHERE p.product_id <= 406
  GROUP BY p.product_id
  HAVING COUNT(oi.order_id) = 0
) AS unsold
UNION ALL
SELECT 'integrity: synthetic stock is not represented as a reconciled ledger',
       CASE WHEN COUNT(*) > 3000 THEN 'PASS' ELSE 'FAIL (unexpected dataset)' END
FROM (
  SELECT p.product_id
  FROM products AS p
  LEFT JOIN inventory_movements AS m ON m.product_id = p.product_id
  GROUP BY p.product_id, p.stock_qty
  HAVING p.stock_qty <> COALESCE(SUM(CASE m.movement_type
       WHEN 'in' THEN m.quantity WHEN 'out' THEN -m.quantity
       ELSE m.quantity END), 0)
) AS unreconciled
UNION ALL
SELECT 'integrity: returned/refunded states are coherent',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM returns AS r
JOIN orders AS o ON o.order_id = r.order_id
LEFT JOIN payments AS p ON p.order_id = o.order_id
WHERE (r.status = 'refunded' AND
       (o.status <> 'returned' OR p.payment_id IS NULL OR p.status <> 'refunded'))
   OR (r.status <> 'refunded' AND o.status = 'returned')
UNION ALL
SELECT 'inventory: bulk opening rows use positive IN quantities',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM inventory_movements
WHERE note = 'bulk opening stock (synthetic)'
  AND (movement_type <> 'in' OR quantity <= 0 OR ref_order_id IS NOT NULL)
UNION ALL
SELECT 'inventory: no negative product stock',
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM products WHERE stock_qty < 0
UNION ALL
SELECT 'procedure: category report counts lines and reconciles revenue',
       CASE WHEN COUNT(*) = 12 AND
                 SUM(x.matches) = 12 AND SUM(x.band_high) = 7
            THEN 'PASS' ELSE 'FAIL (cursor result mismatch)' END
FROM (
  SELECT r.category_id,
         r.order_lines = x.order_lines AND r.revenue = x.revenue
         AND r.revenue_band = IF(x.revenue >= 25000000,'high','low') AS matches,
         r.revenue_band = 'high' AS band_high
  FROM category_revenue_report AS r
  JOIN (
    SELECT c.category_id, COUNT(oi.order_id) AS order_lines,
           COALESCE(SUM(oi.line_total), 0) AS revenue
    FROM categories AS c
    LEFT JOIN products AS p ON p.category_id = c.category_id
    LEFT JOIN order_items AS oi ON oi.product_id = p.product_id
    GROUP BY c.category_id
  ) AS x ON x.category_id = r.category_id
) AS x
UNION ALL
SELECT 'tests: trigger and concurrency regression suite passed',
       CASE WHEN (SELECT result FROM test_audit_results
                  WHERE test_name = '10_regression_tests') = 'PASS'
             AND (SELECT result FROM test_audit_results WHERE test_name='12_concurrency')='PASS'
            THEN 'PASS' ELSE 'FAIL (run regression and concurrency tests)' END
UNION ALL
SELECT 'tests: effective privileges verified as clerk and analyst',
       CASE WHEN (SELECT result FROM test_audit_results
                  WHERE test_name = '11_privileges') = 'PASS'
            THEN 'PASS' ELSE 'FAIL (run bench/check_privileges.sh)' END
UNION ALL
SELECT 'query: INTERSECT yields one curated customer',
       CASE WHEN COUNT(*) = 1 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM (
  SELECT o.customer_id
  FROM orders AS o
  JOIN order_items AS oi ON oi.order_id = o.order_id
  JOIN products AS p ON p.product_id = oi.product_id
  WHERE o.order_id <= 48 AND p.category_id = 1 AND o.status <> 'cancelled'
  INTERSECT
  SELECT o.customer_id
  FROM orders AS o
  JOIN order_items AS oi ON oi.order_id = o.order_id
  JOIN products AS p ON p.product_id = oi.product_id
  WHERE o.order_id <= 48 AND p.category_id = 8 AND o.status <> 'cancelled'
) AS ix
UNION ALL
SELECT 'constraints: all named CHECK constraints exist',
       CASE WHEN COUNT(*) = 21 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM information_schema.table_constraints
WHERE constraint_schema = 'shop_lab' AND constraint_type = 'CHECK'
UNION ALL
SELECT 'constraints: 14 foreign keys exist',
       CASE WHEN COUNT(*) = 14 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM information_schema.table_constraints
WHERE constraint_schema = 'shop_lab' AND constraint_type = 'FOREIGN KEY'
UNION ALL
SELECT 'views: 7 reporting views exist',
       CASE WHEN COUNT(*) = 7 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM information_schema.views
WHERE table_schema = 'shop_lab'
UNION ALL
SELECT 'performance: 5 optimisation indexes exist',
       CASE WHEN COUNT(DISTINCT index_name) = 5 THEN 'PASS'
            ELSE CONCAT('FAIL (', COUNT(DISTINCT index_name), ')') END
FROM information_schema.statistics
WHERE table_schema = 'shop_lab'
  AND index_name IN ('idx_orders_customer_date', 'idx_orders_date',
                     'idx_items_product_total', 'idx_items_line_total',
                     'idx_products_category_price')
UNION ALL
SELECT 'performance: harmful status index was removed',
       CASE WHEN COUNT(*) = 0 THEN 'PASS'
            ELSE CONCAT('FAIL (', COUNT(*), ' present)') END
FROM information_schema.statistics
WHERE table_schema = 'shop_lab' AND index_name = 'idx_orders_status'
UNION ALL
SELECT 'triggers: 4 stock and total-maintenance triggers exist',
       CASE WHEN COUNT(*) = 4 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM information_schema.triggers
WHERE trigger_schema = 'shop_lab'
  AND trigger_name IN ('trg_items_stock_insert', 'trg_items_stock_insert_total',
                       'trg_items_stock_update', 'trg_items_stock_delete')
UNION ALL
SELECT 'routines: 2 stored procedures exist',
       CASE WHEN COUNT(*) = 2 THEN 'PASS' ELSE CONCAT('FAIL (', COUNT(*), ')') END
FROM information_schema.routines
WHERE routine_schema = 'shop_lab'
  AND routine_type = 'PROCEDURE'
  AND routine_name IN ('sp_place_order', 'sp_category_revenue_cursor');
