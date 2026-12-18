-- ============================================================================
-- File 05 - Views (Exp 10 + L5)
--   * simple updatable view
--   * updatable view WITH CHECK OPTION (success + Error 1369 rejection)
--   * nested view / view expansion
--   * aggregate view -> Error 1288 (not updatable)
--   * analytical view (CTE + window function) for the reporting layer
-- ============================================================================
-- Run AFTER 04_analysis.sql (it expects a consistent orders.total_amount).
-- ============================================================================

USE shop_lab;

-- ----------------------------------------------------------------------------
-- V1. Curated catalogue: the reporting/console layer hides the 2,000 generated
--     products that only exist to create workload volume.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_curated_catalog AS
SELECT product_id, sku, product_name, category_id, supplier_id,
       unit_price, stock_qty, is_active, created_at
FROM products
WHERE product_id <= 406;

-- ----------------------------------------------------------------------------
-- V2. Nested view: defined on top of V1. MySQL expands the two definitions
--     into one derived table when the view is queried ("view expansion", L5).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_database_catalog AS
SELECT product_id, sku, product_name, unit_price, stock_qty
FROM v_curated_catalog
WHERE category_id = 8;

SELECT product_id, product_name, unit_price, stock_qty
FROM v_database_catalog
ORDER BY unit_price DESC;

-- View expansion is visible in the stored definition and in the plan.
SHOW CREATE VIEW v_database_catalog;

EXPLAIN
SELECT product_id, product_name
FROM v_database_catalog
WHERE unit_price > 60;

-- ----------------------------------------------------------------------------
-- V3. Updatable view WITH CHECK OPTION.
--     The view exposes only curated products that are low on stock, and the
--     CHECK OPTION forbids writes that would make a row invisible to the view.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_low_stock AS
SELECT product_id, sku, product_name, category_id, supplier_id,
       stock_qty, unit_price, created_at
FROM products
WHERE stock_qty < 20
  AND product_id <= 406
WITH CHECK OPTION;

-- (a) current low-stock items
SELECT product_id, product_name, stock_qty, unit_price
FROM v_low_stock
ORDER BY stock_qty, product_id;

-- (b) an UPDATE that stays inside the view predicate is accepted
UPDATE v_low_stock
SET stock_qty = 18
WHERE product_id = 302;

SELECT product_id, product_name, stock_qty
FROM v_low_stock
WHERE product_id = 302;

-- (c) an UPDATE that would push the row out of the view is rejected:
--     Error 1369 (CHECK OPTION failed)
UPDATE v_low_stock
SET stock_qty = 50
WHERE product_id = 302;

-- (d) the base row is unchanged after the rejected statement
SELECT product_id, product_name, stock_qty
FROM products
WHERE product_id = 302;

-- ----------------------------------------------------------------------------
-- V4. Updatable view WITH CHECK OPTION used for data entry.
--     A clerk may only insert/update orders dated on or after 2026-10-01.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_recent_orders AS
SELECT order_id, customer_id, order_date, status, shipping_city, total_amount
FROM orders
WHERE order_date >= '2026-10-01'
WITH CHECK OPTION;

-- (a) an insert inside the predicate is accepted
INSERT INTO v_recent_orders
  (order_id, customer_id, order_date, status, shipping_city, total_amount)
VALUES (999001, 101, '2026-12-10 09:00:00', 'pending', 'Nanjing', 0.00);

SELECT order_id, customer_id, order_date, status
FROM v_recent_orders
WHERE order_id = 999001;

-- (b) an insert outside the predicate is rejected: Error 1369
INSERT INTO v_recent_orders
  (order_id, customer_id, order_date, status, shipping_city, total_amount)
VALUES (999002, 101, '2024-01-15 09:00:00', 'pending', 'Nanjing', 0.00);

-- (c) clean up the accepted practice row
DELETE FROM v_recent_orders WHERE order_id = 999001;

SELECT COUNT(*) AS remaining_practice_rows
FROM orders
WHERE order_id IN (999001, 999002);

-- ----------------------------------------------------------------------------
-- V5. Aggregate view: valid to query, NOT updatable -> Error 1288.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_category_revenue AS
SELECT c.category_id,
       c.category_name,
       COUNT(*)                  AS line_count,
       ROUND(SUM(oi.line_total), 2) AS revenue
FROM categories  AS c
JOIN products    AS p  ON p.category_id = c.category_id
JOIN order_items AS oi ON oi.product_id = p.product_id
GROUP BY c.category_id, c.category_name;

SELECT category_id, category_name, line_count, revenue
FROM v_category_revenue
ORDER BY revenue DESC;

-- This statement fails with Error 1288 ("target table is not updatable")
UPDATE v_category_revenue
SET revenue = 0
WHERE category_id = 1;

-- ----------------------------------------------------------------------------
-- V6. Analytical view: CTE + window function inside a view.
--     Used as the reporting layer for the dashboard screenshots.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_monthly_revenue AS
WITH monthly AS (
  SELECT DATE_FORMAT(o.order_date, '%Y-%m') AS month,
         COUNT(*)            AS orders_placed,
         SUM(o.total_amount) AS revenue
  FROM orders AS o
  WHERE o.order_date >= '2026-01-01'
    AND o.order_date <  '2027-01-01'
    AND o.status IN ('paid', 'shipped', 'delivered')
  GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
)
SELECT month,
       orders_placed,
       ROUND(revenue, 2) AS revenue,
       ROUND(revenue - LAG(revenue) OVER (ORDER BY month), 2) AS change_vs_previous_month
FROM monthly;

SELECT * FROM v_monthly_revenue ORDER BY month;

-- ----------------------------------------------------------------------------
-- V7. Supplier coverage view: feeds the division query of Q20.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_supplier_database_coverage AS
SELECT s.supplier_id,
       s.supplier_name,
       COUNT(DISTINCT sp.product_id) AS database_books_supplied
FROM suppliers AS s
JOIN supplies  AS sp ON sp.supplier_id = s.supplier_id
JOIN products  AS p  ON p.product_id  = sp.product_id
WHERE p.category_id = 8
  AND p.product_id <= 406
GROUP BY s.supplier_id, s.supplier_name;

SELECT * FROM v_supplier_database_coverage ORDER BY database_books_supplied DESC;

-- ----------------------------------------------------------------------------
-- Inventory of the reporting layer
-- ----------------------------------------------------------------------------
SELECT table_name AS view_name
FROM information_schema.views
WHERE table_schema = 'shop_lab'
ORDER BY table_name;
