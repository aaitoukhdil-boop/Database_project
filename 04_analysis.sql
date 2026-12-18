-- ============================================================================
-- File 04 - Analysis queries (the heart of the project)
-- One query per concept from the lectures and the 11 experiments.
-- Each block is labelled:  Qnn | source (Exp n / slide) | what it proves
-- ============================================================================
-- Notation: sigma = select, pi = project, |X| = join, cup = union,
--           cap = intersection, minus = difference, div = division
-- ============================================================================
-- "Curated" means the 42 hand-written products (product_id <= 406) whose names
-- and prices are meaningful; the 2,000 generated products give the workload
-- volume for the performance chapter.
-- ============================================================================

USE shop_lab;

-- ----------------------------------------------------------------------------
-- Q01 | Exp 3, L2 (sigma, pi) | projection + filtering + sorting
-- pi(product_id, product_name, unit_price)
--   (sigma(category_id = 8 and unit_price < 70 and is_active = 1)(products))
-- Restricted to the curated catalogue so the six named Database books appear.
-- ----------------------------------------------------------------------------
SELECT product_id, product_name, unit_price
FROM products
WHERE category_id = 8
  AND product_id <= 406
  AND unit_price < 70
  AND is_active = 1
ORDER BY unit_price DESC, product_id ASC;

-- ----------------------------------------------------------------------------
-- Q02 | Exp 3 | IS NULL, BETWEEN, LIKE, IN, DISTINCT (curated customers only)
-- ----------------------------------------------------------------------------
-- (a) customers without a phone number
SELECT customer_id, full_name, city, phone
FROM customers
WHERE customer_id <= 130
  AND phone IS NULL
ORDER BY customer_id;

-- (b) LIKE matches Database titles containing SQL in the curated catalogue
SELECT product_id, product_name, unit_price
FROM products
WHERE product_id <= 406 AND product_name LIKE '%SQL%'
ORDER BY product_id;

-- (c) customers who joined in a closed date range and live in one of 3 cities
SELECT DISTINCT city
FROM customers
WHERE customer_id <= 130
  AND signup_date BETWEEN '2026-01-01' AND '2026-12-31'
  AND city IN ('Nanjing', 'Shanghai', 'Hangzhou')
ORDER BY city;

-- ----------------------------------------------------------------------------
-- Q03 | Exp 4 | single-row aggregates over the whole table (NULL handling)
-- ----------------------------------------------------------------------------
SELECT COUNT(*)                AS products_total,
       COUNT(DISTINCT category_id) AS categories_used,
       MIN(unit_price)         AS min_price,
       MAX(unit_price)         AS max_price,
       ROUND(AVG(unit_price), 2) AS avg_price,
       SUM(stock_qty)          AS total_stock_units
FROM products;

-- ----------------------------------------------------------------------------
-- Q04 | Exp 4 | GROUP BY + HAVING (aggregate filter applied AFTER grouping)
-- Revenue per category; the threshold 25,000,000 keeps only the 7 largest of
-- the 12 categories, which is exactly what HAVING is for (WHERE cannot filter
-- an aggregate, HAVING can).
-- ----------------------------------------------------------------------------
SELECT c.category_id,
       c.category_name,
       COUNT(DISTINCT oi.order_id)   AS orders_touching_category,
       ROUND(SUM(oi.line_total), 2)  AS revenue
FROM categories AS c
JOIN products    AS p  ON p.category_id = c.category_id
JOIN order_items AS oi ON oi.product_id = p.product_id
GROUP BY c.category_id, c.category_name
HAVING SUM(oi.line_total) > 25000000
ORDER BY revenue DESC;

-- ----------------------------------------------------------------------------
-- Q05 | Exp 4, L2 (|X| natural join) | INNER JOIN across 4 tables
-- Full detail of customer 103's orders (the division-query customer).
-- ----------------------------------------------------------------------------
SELECT o.order_id, o.order_date, o.status,
       oi.product_id, p.product_name,
       oi.quantity, oi.unit_price, oi.discount_pct, oi.line_total
FROM orders      AS o
JOIN order_items AS oi ON oi.order_id  = o.order_id
JOIN products    AS p  ON p.product_id = oi.product_id
WHERE o.customer_id = 103
ORDER BY o.order_id, oi.product_id;

-- ----------------------------------------------------------------------------
-- Q06 | Exp 4 | LEFT JOIN keeps unmatched rows: books never sold
-- COUNT(oi.order_id) counts matches, so 0 is a real zero (not NULL).
-- ----------------------------------------------------------------------------
SELECT p.product_id, p.product_name, p.stock_qty,
       COUNT(oi.order_id) AS times_sold
FROM products AS p
LEFT JOIN order_items AS oi ON oi.product_id = p.product_id
WHERE p.product_id <= 406
GROUP BY p.product_id, p.product_name, p.stock_qty
HAVING COUNT(oi.order_id) = 0
ORDER BY p.product_id;

-- ----------------------------------------------------------------------------
-- Q07 | L5 + Exp 5 | FULL OUTER JOIN emulation (MySQL has no FULL OUTER JOIN)
-- orders LEFT JOIN movements  UNION  orders RIGHT JOIN movements
-- Genuine both-sided case: stock-in movements have ref_order_id IS NULL.
-- ----------------------------------------------------------------------------
SELECT o.order_id, o.status, m.movement_id, m.movement_type, m.quantity
FROM orders AS o
LEFT JOIN inventory_movements AS m ON m.ref_order_id = o.order_id
WHERE o.order_id <= 12
UNION
SELECT o.order_id, o.status, m.movement_id, m.movement_type, m.quantity
FROM orders AS o
RIGHT JOIN inventory_movements AS m ON m.ref_order_id = o.order_id
WHERE m.product_id IN (201, 202)
  AND m.ref_order_id IS NULL
ORDER BY order_id, movement_id;

-- ----------------------------------------------------------------------------
-- Q08 | Exp 5 | UNION removes duplicates, UNION ALL keeps them
-- Overlapping sets: orders since 2026-11-01 and pending orders.
-- ----------------------------------------------------------------------------
SELECT 'UNION' AS operator, COUNT(*) AS rows_returned
FROM (
  SELECT customer_id FROM orders WHERE order_id <= 48 AND order_date >= '2026-11-01'
  UNION
  SELECT customer_id FROM orders WHERE order_id <= 48 AND status = 'pending'
) AS u
UNION ALL
SELECT 'UNION ALL', COUNT(*)
FROM (
  SELECT customer_id FROM orders WHERE order_id <= 48 AND order_date >= '2026-11-01'
  UNION ALL
  SELECT customer_id FROM orders WHERE order_id <= 48 AND status = 'pending'
) AS ua;

-- ----------------------------------------------------------------------------
-- Q09 | Exp 5 | NOT and three-valued logic: NOT UNKNOWN is still UNKNOWN
-- ref_order_id IS NULL for stock-in rows, so NOT(ref_order_id = 5) drops them.
-- ----------------------------------------------------------------------------
SELECT COUNT(*)                                  AS rows_total,
       SUM(ref_order_id = 5)                     AS equal_5,
       SUM(NOT (ref_order_id = 5))               AS not_equal_5,
       SUM(ref_order_id IS NULL)                 AS null_values,
       SUM(NOT (ref_order_id = 5) OR ref_order_id IS NULL) AS not_equal_5_incl_null
FROM inventory_movements
WHERE movement_id <= 68;

-- ----------------------------------------------------------------------------
-- Q10 | Exp 6 | INTERSECT: customers who bought in BOTH categories
-- (restricted to the curated orders 1..48 for a readable result)
-- ----------------------------------------------------------------------------
SELECT o.customer_id
FROM orders AS o
JOIN order_items AS oi ON oi.order_id = o.order_id
JOIN products    AS p  ON p.product_id = oi.product_id
WHERE o.order_id <= 48 AND p.category_id = 1 AND o.status <> 'cancelled'
INTERSECT
SELECT o.customer_id
FROM orders AS o
JOIN order_items AS oi ON oi.order_id = o.order_id
JOIN products    AS p  ON p.product_id = oi.product_id
WHERE o.order_id <= 48 AND p.category_id = 8 AND o.status <> 'cancelled'
ORDER BY customer_id;

-- ----------------------------------------------------------------------------
-- Q11 | Exp 6 | EXCEPT: customers who bought Electronics but NEVER Database
-- ----------------------------------------------------------------------------
SELECT o.customer_id
FROM orders AS o
JOIN order_items AS oi ON oi.order_id = o.order_id
JOIN products    AS p  ON p.product_id = oi.product_id
WHERE o.order_id <= 48 AND p.category_id = 1 AND o.status <> 'cancelled'
EXCEPT
SELECT o.customer_id
FROM orders AS o
JOIN order_items AS oi ON oi.order_id = o.order_id
JOIN products    AS p  ON p.product_id = oi.product_id
WHERE o.order_id <= 48 AND p.category_id = 8 AND o.status <> 'cancelled'
ORDER BY customer_id;

-- ----------------------------------------------------------------------------
-- Q12 | Exp 5 + Exp 7 + L4 | the NOT IN / NULL trap
-- Both sides use order_id, so this is a genuine anti-join, not a comparison
-- of unrelated product and order domains. Most orders have no movement.
SELECT COUNT(*) AS orders_with_not_in
FROM orders
WHERE order_id NOT IN (SELECT ref_order_id FROM inventory_movements);

SELECT COUNT(*) AS orders_with_not_exists
FROM orders AS o
WHERE NOT EXISTS (
  SELECT 1 FROM inventory_movements AS m WHERE m.ref_order_id = o.order_id
);

-- ----------------------------------------------------------------------------
-- Q13 | L4 + Exp 7 | correlated EXISTS / NOT EXISTS
-- Customers who never placed an order (curated customers).
-- ----------------------------------------------------------------------------
SELECT c.customer_id, c.full_name, c.city, c.signup_date
FROM customers AS c
WHERE c.customer_id <= 130
  AND NOT EXISTS (
    SELECT 1 FROM orders AS o WHERE o.customer_id = c.customer_id
  )
ORDER BY c.customer_id;

-- ----------------------------------------------------------------------------
-- Q14 | Exp 8 + L4 | SOME vs ALL against the same comparison set
-- Fitness prices are {25.00, 149.00}, so "> SOME" means "> 25" and
-- "> ALL" means "> 149": same predicate shape, very different result.
-- ----------------------------------------------------------------------------
SELECT '> SOME' AS quantifier, COUNT(*) AS database_books_selected
FROM products
WHERE category_id = 8 AND product_id <= 406
  AND unit_price > SOME (SELECT unit_price FROM products
                         WHERE category_id = 12 AND product_id <= 406)
UNION ALL
SELECT '> ALL', COUNT(*)
FROM products
WHERE category_id = 8 AND product_id <= 406
  AND unit_price > ALL (SELECT unit_price FROM products
                        WHERE category_id = 12 AND product_id <= 406);

-- ----------------------------------------------------------------------------
-- Q15 | Exp 9 | two-level aggregation needs a derived table
-- (the failing single-level form, MAX(SUM(...)), raises Error 1111 - see the
--  Experiment 9 report; MySQL cannot nest aggregates in one SELECT block)
-- ----------------------------------------------------------------------------
SELECT MAX(total) AS max_category_revenue,
       ROUND(AVG(total), 2) AS avg_category_revenue
FROM (
  SELECT p.category_id, SUM(oi.line_total) AS total
  FROM products    AS p
  JOIN order_items AS oi ON oi.product_id = p.product_id
  GROUP BY p.category_id
) AS category_totals;

-- ----------------------------------------------------------------------------
-- Q16 | Exp 9 + L5 | CTE + window function: monthly revenue and growth
-- ----------------------------------------------------------------------------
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
FROM monthly
ORDER BY month;

-- ----------------------------------------------------------------------------
-- Q17 | Exp 9 | CTE + UPDATE repairs the denormalised roll-up column
-- Step 1: inject drift into one order, Step 2: show the mismatch,
-- Step 3: repair every order with a grouped CTE, Step 4: verify zero drift.
-- ----------------------------------------------------------------------------
UPDATE orders SET total_amount = 0.00 WHERE order_id = 1;

SELECT COUNT(*) AS drifted_orders_before_repair
FROM orders AS o
JOIN (SELECT order_id, SUM(line_total) AS total
      FROM order_items GROUP BY order_id) AS t
  ON t.order_id = o.order_id
WHERE o.total_amount <> t.total;

WITH order_totals AS (
  SELECT order_id, SUM(line_total) AS total
  FROM order_items
  GROUP BY order_id
)
UPDATE orders AS o
JOIN order_totals AS t ON t.order_id = o.order_id
SET o.total_amount = t.total;

SELECT COUNT(*) AS drifted_orders_after_repair
FROM orders AS o
JOIN (SELECT order_id, SUM(line_total) AS total
      FROM order_items GROUP BY order_id) AS t
  ON t.order_id = o.order_id
WHERE o.total_amount <> t.total;

SELECT order_id, total_amount FROM orders WHERE order_id = 1;

-- ----------------------------------------------------------------------------
-- Q18 | L5 + L2 | recursive CTE: the category hierarchy with a materialised path
-- ----------------------------------------------------------------------------
WITH RECURSIVE category_tree AS (
  SELECT category_id, category_name, parent_id,
         0 AS depth,
         CAST(category_name AS CHAR(200)) AS path
  FROM categories
  WHERE parent_id IS NULL
  UNION ALL
  SELECT c.category_id, c.category_name, c.parent_id,
         t.depth + 1,
         CONCAT(t.path, ' > ', c.category_name)
  FROM categories AS c
  JOIN category_tree AS t ON c.parent_id = t.category_id
)
SELECT category_id, depth, path
FROM category_tree
ORDER BY path;

-- ----------------------------------------------------------------------------
-- Q19 | L2 (division) | "customers who bought EVERY curated Database book"
-- The hardest relational-algebra query:  r div s  =  pi_x(r) - pi_x((pi_x(r) x s) - r)
-- Three equivalent SQL implementations are shown; all must return customer 103.
-- ----------------------------------------------------------------------------
-- (a) double NOT EXISTS (the textbook translation of the division)
SELECT c.customer_id, c.full_name
FROM customers AS c
WHERE c.customer_id <= 130
  AND NOT EXISTS (
        SELECT 1 FROM products AS p
        WHERE p.category_id = 8 AND p.product_id <= 406
          AND NOT EXISTS (
                SELECT 1
                FROM orders AS o
                JOIN order_items AS oi ON oi.order_id = o.order_id
                WHERE o.customer_id = c.customer_id
                  AND oi.product_id  = p.product_id
                  AND o.status <> 'cancelled'
              )
      )
ORDER BY c.customer_id;

-- (b) set difference: (customers x books) EXCEPT (what was actually bought)
SELECT DISTINCT c.customer_id
FROM customers AS c
WHERE c.customer_id <= 130
  AND c.customer_id NOT IN (
        SELECT missing.customer_id
        FROM (
               SELECT c2.customer_id, p.product_id
               FROM customers AS c2
               CROSS JOIN products AS p
               WHERE c2.customer_id <= 130
                 AND p.category_id = 8 AND p.product_id <= 406
               EXCEPT
               SELECT o.customer_id, oi.product_id
               FROM orders AS o
               JOIN order_items AS oi ON oi.order_id = o.order_id
               WHERE o.status <> 'cancelled'
             ) AS missing
      )
ORDER BY c.customer_id;

-- (c) counting formulation: distinct books bought = size of the required set
SELECT c.customer_id, c.full_name,
       COUNT(DISTINCT oi.product_id) AS database_books_bought
FROM customers  AS c
JOIN orders      AS o  ON o.customer_id = c.customer_id AND o.status <> 'cancelled'
JOIN order_items AS oi ON oi.order_id  = o.order_id
JOIN products    AS p  ON p.product_id = oi.product_id
WHERE c.customer_id <= 130
  AND p.category_id = 8 AND p.product_id <= 406
GROUP BY c.customer_id, c.full_name
HAVING COUNT(DISTINCT oi.product_id) =
       (SELECT COUNT(*) FROM products WHERE category_id = 8 AND product_id <= 406)
ORDER BY c.customer_id;

-- ----------------------------------------------------------------------------
-- Q20 | L2 (division) | "suppliers that supply EVERY curated Database book"
-- Division over a many-to-many table (the textbook suppliers/parts problem).
-- ----------------------------------------------------------------------------
SELECT s.supplier_id, s.supplier_name,
       (SELECT COUNT(*) FROM supplies sp2
        JOIN products p2 ON p2.product_id = sp2.product_id
        WHERE sp2.supplier_id = s.supplier_id
          AND p2.category_id = 8 AND p2.product_id <= 406) AS books_supplied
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
ORDER BY s.supplier_id;

-- ----------------------------------------------------------------------------
-- Q21 | L4 + Exp 5 | CASE conditional aggregation: one row per month
-- ----------------------------------------------------------------------------
SELECT DATE_FORMAT(o.order_date, '%Y-%m') AS month,
       SUM(CASE WHEN o.status = 'pending'   THEN 1 ELSE 0 END) AS pending,
       SUM(CASE WHEN o.status = 'paid'      THEN 1 ELSE 0 END) AS paid,
       SUM(CASE WHEN o.status = 'shipped'   THEN 1 ELSE 0 END) AS shipped,
       SUM(CASE WHEN o.status = 'delivered' THEN 1 ELSE 0 END) AS delivered,
       SUM(CASE WHEN o.status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
       SUM(CASE WHEN o.status = 'returned'  THEN 1 ELSE 0 END) AS returned
FROM orders AS o
WHERE o.order_date >= '2026-01-01'
  AND o.order_date <  '2027-01-01'
GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
ORDER BY month;

-- ----------------------------------------------------------------------------
-- Q22 | MySQL 8.0 window functions | RANK: top 3 products per category
-- (extension beyond the slides: SQL:2003 OLAP functions, used by every modern
--  analytics engine; the report discusses this as "frontier" SQL)
-- ----------------------------------------------------------------------------
WITH product_revenue AS (
  SELECT p.category_id, p.product_id, p.product_name,
         SUM(oi.line_total) AS revenue
  FROM products    AS p
  JOIN order_items AS oi ON oi.product_id = p.product_id
  GROUP BY p.category_id, p.product_id, p.product_name
),
ranked AS (
  SELECT category_id, product_id, product_name, revenue,
         RANK() OVER (PARTITION BY category_id ORDER BY revenue DESC) AS revenue_rank
  FROM product_revenue
)
SELECT category_id, product_id, product_name,
       ROUND(revenue, 2) AS revenue, revenue_rank
FROM ranked
WHERE revenue_rank <= 3
ORDER BY category_id, revenue_rank;
