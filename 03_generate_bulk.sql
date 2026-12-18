-- ============================================================================
-- File 03 - Bulk data generation (deterministic, no RAND())
-- Demonstrates: Exp 2 (INSERT ... SELECT), Exp 9 (INSERT ... SELECT feeds the
--               aggregate-demo workload)
-- ============================================================================
-- Volumes produced (tunable in the WHERE n BETWEEN ... clauses):
--   customers              +30,000   -> 30,030
--   products               + 3,000   -> 3,042
--   orders                 +500,000  -> 500,048
--   order_items            +1,500,000 -> 1,500,067
--   payments               ~333,000
--   returns                ~  8,200
--   reviews                ~100,000
--   inventory_movements    +500,000
--
-- All values are derived from the row number with modular arithmetic, so every
-- run on every machine produces exactly the same data (reproducible benchmarks).
-- ============================================================================

USE shop_lab;

-- ----------------------------------------------------------------------------
-- Helper: numbers 0..999 (used as a row generator)
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS _nums;
CREATE TABLE _nums (n INT UNSIGNED NOT NULL PRIMARY KEY);

SET SESSION cte_max_recursion_depth = 1000;
INSERT INTO _nums (n)
WITH RECURSIVE seq (n) AS (
  SELECT 0
  UNION ALL
  SELECT n + 1 FROM seq WHERE n < 999
)
SELECT a.n + b.n * 1000
FROM seq AS a
CROSS JOIN seq AS b;

-- ----------------------------------------------------------------------------
-- 1) Customers 1001 .. 31000
-- ----------------------------------------------------------------------------
INSERT INTO customers
  (customer_id, full_name, email, phone, city, country, signup_date, loyalty_tier)
SELECT 1000 + n,
       CONCAT(ELT(1 + n % 6, 'Li', 'Wang', 'Zhang', 'Liu', 'Chen', 'Yang'),
              ' Customer', n),
       CONCAT('cust', n, '@shop.example.com'),
       IF(n % 7 = 0, NULL, CONCAT('139', LPAD(n % 100000000, 8, '0'))),
       ELT(1 + n % 8, 'Nanjing', 'Shanghai', 'Beijing', 'Hangzhou',
                       'Suzhou', 'Guangzhou', 'Chengdu', 'Wuhan'),
       'China',
       DATE_ADD('2024-01-01', INTERVAL ((n * 3) % 1000) DAY),
       ELT(1 + n % 3, 'bronze', 'silver', 'gold')
FROM _nums
WHERE n BETWEEN 1 AND 30000;

-- ----------------------------------------------------------------------------
-- 2) Products 2001 .. 4000 (every 20th inactive, to exercise is_active filters)
-- ----------------------------------------------------------------------------
INSERT INTO products
  (product_id, sku, product_name, category_id, supplier_id,
   unit_price, stock_qty, is_active, created_at)
SELECT 2000 + n,
       CONCAT('SKU-', LPAD(n, 6, '0')),
       CONCAT('Bulk Product ', n),
       1 + n % 12,
       1 + n % 10,
       -- category-dependent price level: laptops/phones are expensive,
       -- books/fiction are cheap (realistic revenue spread across categories)
       ROUND((5 + ((n * 37) % 1500) / 10)
             * ELT(1 + n % 12, 3.0, 0.8, 1.5, 1.2, 4.0, 2.5, 1.8, 0.9, 0.7, 1.3, 1.6, 1.1), 2),
       (n * 13) % 200,
       IF(n % 20 = 0, 0, 1),
       DATE_ADD('2024-06-01', INTERVAL ((n * 7) % 900) DAY)
FROM _nums
WHERE n BETWEEN 1 AND 3000;

-- ----------------------------------------------------------------------------
-- 3) Orders 1001 .. 501000
-- ----------------------------------------------------------------------------
INSERT INTO orders (order_id, customer_id, order_date, status, shipping_city)
SELECT 1000 + n,
       -- Pareto-like skew: 60% of the orders belong to the first 1,500
       -- customers (5%), which creates a realistic spend distribution
       CASE WHEN n % 20 < 12
            THEN 1001 + ((n * 17) % 1500)
            ELSE 1001 + ((n * 17) % 30000)
       END,
       TIMESTAMP('2024-01-01 00:00:00')
         + INTERVAL ((n * 5) % 1060) DAY
         + INTERVAL ((n * 13) % 24) HOUR,
       ELT(1 + n % 6, 'pending', 'paid', 'shipped', 'delivered', 'delivered', 'cancelled'),
       ELT(1 + (n * 3) % 8, 'Nanjing', 'Shanghai', 'Beijing', 'Hangzhou',
                             'Suzhou', 'Guangzhou', 'Chengdu', 'Wuhan')
FROM _nums
WHERE n BETWEEN 1 AND 500000;

-- ----------------------------------------------------------------------------
-- 4) Order items: 3 lines per order (offsets 977 apart mod 2000 keep the three
--    products of one order distinct)
-- ----------------------------------------------------------------------------
INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
SELECT 1000 + n,
       pr.product_id,
       1 + (n + kk.k) % 3,
       pr.unit_price,
       ELT(1 + (n + kk.k) % 4, 0.00, 0.00, 5.00, 10.00)
FROM _nums
CROSS JOIN (SELECT 1 AS k UNION ALL SELECT 2 UNION ALL SELECT 3) AS kk
JOIN products AS pr
  ON pr.product_id = 2001 + ((n * 37 + kk.k * 977) % 2999)
WHERE n BETWEEN 1 AND 500000;

-- ----------------------------------------------------------------------------
-- 5) Recompute every order total from order_items (Exp 9: CTE + UPDATE)
-- ----------------------------------------------------------------------------
WITH order_totals AS (
  SELECT order_id, SUM(line_total) AS total
  FROM order_items
  GROUP BY order_id
)
UPDATE orders AS o
JOIN order_totals AS t ON t.order_id = o.order_id
SET o.total_amount = t.total;

-- ----------------------------------------------------------------------------
-- 6) Payments for every order that reached the payment stage
-- ----------------------------------------------------------------------------
INSERT INTO payments (order_id, method, amount, paid_at, status)
SELECT o.order_id,
       ELT(1 + o.order_id % 4, 'card', 'alipay', 'wechat', 'cod'),
       o.total_amount,
       o.order_date + INTERVAL 2 HOUR,
       'captured'
FROM orders AS o
WHERE o.order_id > 1000
  AND o.status IN ('paid', 'shipped', 'delivered');

--    (modulus 11 is coprime with the 6-value status cycle, so the selected
--     rows are not biased towards a single status)
INSERT IGNORE INTO returns
  (order_id, product_id, quantity, reason, requested_at, status)
SELECT oi.order_id,
       oi.product_id,
       1,
       ELT(1 + oi.order_id % 4, 'damaged on arrival', 'wrong item',
                               'changed mind', 'late delivery'),
       DATE(o.order_date + INTERVAL 10 DAY),
       ELT(1 + oi.order_id % 4, 'requested', 'approved', 'rejected', 'refunded')
FROM order_items AS oi
JOIN orders AS o ON o.order_id = oi.order_id
WHERE o.order_id > 1000
  AND o.order_id % 61 = 3
  AND o.status = 'delivered';

-- A refunded return belongs to a returned order, and its captured payment is
-- refunded as well. Other return statuses leave the original order untouched.
UPDATE orders AS o
JOIN returns AS r ON r.order_id = o.order_id
SET o.status = 'returned'
WHERE o.order_id > 1000 AND r.status = 'refunded';
UPDATE payments AS p
JOIN orders AS o ON o.order_id = p.order_id
SET p.status = 'refunded'
WHERE o.order_id > 1000 AND o.status = 'returned';

-- ----------------------------------------------------------------------------
-- 8) Reviews for delivered lines (~50k distinct customer/product pairs)
-- ----------------------------------------------------------------------------
INSERT IGNORE INTO reviews (customer_id, product_id, rating, comment, review_date)
SELECT o.customer_id,
       oi.product_id,
       1 + (oi.order_id + oi.product_id) % 5,
       CASE WHEN (oi.order_id + oi.product_id) % 5 >= 4 THEN 'Excellent value.'
            WHEN (oi.order_id + oi.product_id) % 5 = 3 THEN 'Good, would buy again.'
            ELSE NULL END,
       DATE(o.order_date + INTERVAL 7 DAY)
FROM order_items AS oi
JOIN orders AS o ON o.order_id = oi.order_id
WHERE o.order_id > 1000
  AND o.status = 'delivered'
LIMIT 100000;

-- ----------------------------------------------------------------------------
-- 9) Synthetic bulk stock-opening records, not a reconciled audit trail.
-- The curated movements are illustrative too; see README "Known limits".
-- A real deployment needs an opening-balance/reconciliation mechanism.
-- ----------------------------------------------------------------------------
INSERT INTO inventory_movements
  (product_id, movement_type, quantity, moved_at, ref_order_id, note)
SELECT 2001 + ((n * 29) % 2999),
       'in',
       1 + n % 20,
       TIMESTAMP('2025-01-01 00:00:00') + INTERVAL ((n * 11) % 700) DAY,
       NULL,
       'bulk opening stock (synthetic)'
FROM _nums
WHERE n BETWEEN 1 AND 500000;

-- ----------------------------------------------------------------------------
-- 10) Clean-up helper and refresh optimiser statistics
-- ----------------------------------------------------------------------------
DROP TABLE _nums;

ANALYZE TABLE categories, suppliers, products, supplies, customers, orders,
              order_items, payments, returns, reviews, inventory_movements;

-- ----------------------------------------------------------------------------
-- Final row counts
-- ----------------------------------------------------------------------------
SELECT 'categories' AS table_name, COUNT(*) AS rows_in_table FROM categories
UNION ALL SELECT 'suppliers',            COUNT(*) FROM suppliers
UNION ALL SELECT 'products',             COUNT(*) FROM products
UNION ALL SELECT 'supplies',             COUNT(*) FROM supplies
UNION ALL SELECT 'customers',            COUNT(*) FROM customers
UNION ALL SELECT 'orders',               COUNT(*) FROM orders
UNION ALL SELECT 'order_items',          COUNT(*) FROM order_items
UNION ALL SELECT 'payments',             COUNT(*) FROM payments
UNION ALL SELECT 'returns',              COUNT(*) FROM returns
UNION ALL SELECT 'reviews',              COUNT(*) FROM reviews
UNION ALL SELECT 'inventory_movements',  COUNT(*) FROM inventory_movements;
