-- ============================================================================
-- Run after procedures or dump restore using run_all.sh access.
-- Use dedicated local accounts on an isolated course server.
USE shop_lab;

CREATE USER IF NOT EXISTS 'shop_report_definer'@'localhost'
  ACCOUNT LOCK;
GRANT SELECT, INSERT ON shop_lab.orders TO 'shop_report_definer'@'localhost';
GRANT SELECT ON shop_lab.order_items TO 'shop_report_definer'@'localhost';
GRANT SELECT ON shop_lab.products TO 'shop_report_definer'@'localhost';
GRANT SELECT ON shop_lab.categories TO 'shop_report_definer'@'localhost';
GRANT SELECT ON shop_lab.suppliers TO 'shop_report_definer'@'localhost';
GRANT SELECT ON shop_lab.supplies TO 'shop_report_definer'@'localhost';

ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_curated_catalog AS
SELECT product_id, sku, product_name, category_id, supplier_id,
       unit_price, stock_qty, is_active, created_at
FROM products WHERE product_id <= 406;
ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_database_catalog AS
SELECT product_id, sku, product_name, unit_price, stock_qty
FROM v_curated_catalog WHERE category_id = 8;
ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_low_stock AS
SELECT product_id, sku, product_name, category_id, supplier_id,
       stock_qty, unit_price, created_at
FROM products WHERE stock_qty < 20 AND product_id <= 406 WITH CHECK OPTION;
ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_recent_orders AS
SELECT order_id, customer_id, order_date, status, shipping_city, total_amount
FROM orders WHERE order_date >= '2026-10-01' WITH CHECK OPTION;
ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_category_revenue AS
SELECT c.category_id, c.category_name, COUNT(*) AS line_count,
       ROUND(SUM(oi.line_total), 2) AS revenue
FROM categories AS c
JOIN products AS p ON p.category_id = c.category_id
JOIN order_items AS oi ON oi.product_id = p.product_id
GROUP BY c.category_id, c.category_name;
ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_monthly_revenue AS
WITH monthly AS (
  SELECT DATE_FORMAT(o.order_date, '%Y-%m') AS month,
         COUNT(*) AS orders_placed, SUM(o.total_amount) AS revenue
  FROM orders AS o
  WHERE o.order_date >= '2026-01-01' AND o.order_date < '2027-01-01'
    AND o.status IN ('paid', 'shipped', 'delivered')
  GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
)
SELECT month, orders_placed, ROUND(revenue, 2) AS revenue,
       ROUND(revenue - LAG(revenue) OVER (ORDER BY month), 2) AS change_vs_previous_month
FROM monthly;
ALTER DEFINER = 'shop_report_definer'@'localhost' SQL SECURITY DEFINER
VIEW v_supplier_database_coverage AS
SELECT s.supplier_id, s.supplier_name,
       COUNT(DISTINCT sp.product_id) AS database_books_supplied
FROM suppliers AS s
JOIN supplies AS sp ON sp.supplier_id = s.supplier_id
JOIN products AS p ON p.product_id = sp.product_id
WHERE p.category_id = 8 AND p.product_id <= 406
GROUP BY s.supplier_id, s.supplier_name;

-- Demonstration-only local users; replace these passwords outside a course VM.
CREATE USER IF NOT EXISTS 'shop_clerk'@'localhost'
  IDENTIFIED BY 'REPLACE_WITH_SECURE_CLERK_PASSWORD';
CREATE USER IF NOT EXISTS 'shop_analyst'@'localhost'
  IDENTIFIED BY 'REPLACE_WITH_SECURE_ANALYST_PASSWORD';

GRANT SELECT ON shop_lab.orders TO 'shop_clerk'@'localhost';
GRANT SELECT, INSERT, UPDATE ON shop_lab.order_items TO 'shop_clerk'@'localhost';
GRANT SELECT, INSERT ON shop_lab.v_recent_orders TO 'shop_clerk'@'localhost';
GRANT SELECT ON shop_lab.v_curated_catalog TO 'shop_report_definer'@'localhost';
GRANT SELECT ON shop_lab.v_curated_catalog TO 'shop_clerk'@'localhost';
GRANT EXECUTE ON PROCEDURE shop_lab.sp_place_order TO 'shop_clerk'@'localhost';

GRANT SELECT ON shop_lab.v_monthly_revenue TO 'shop_analyst'@'localhost';
GRANT SELECT ON shop_lab.v_category_revenue TO 'shop_analyst'@'localhost';
GRANT SELECT ON shop_lab.v_low_stock TO 'shop_analyst'@'localhost';
GRANT SELECT ON shop_lab.v_supplier_database_coverage TO 'shop_analyst'@'localhost';

SHOW GRANTS FOR 'shop_clerk'@'localhost';
SHOW GRANTS FOR 'shop_analyst'@'localhost';

REVOKE SELECT ON shop_lab.orders FROM 'shop_clerk'@'localhost';
SHOW GRANTS FOR 'shop_clerk'@'localhost';
GRANT SELECT ON shop_lab.orders TO 'shop_clerk'@'localhost';
SHOW GRANTS FOR 'shop_clerk'@'localhost';
