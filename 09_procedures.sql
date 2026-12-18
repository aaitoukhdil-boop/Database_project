-- ============================================================================
-- File 09 - Stored procedures, cursors and transactions (Experiment 12)
-- ============================================================================
-- Two procedures bring the Experiment 12 skills into the project:
--
--   sp_place_order(customer, product, qty, OUT order_id, OUT status)
--       IN/OUT parameters, SELECT ... INTO, explicit transaction
--       (START TRANSACTION / COMMIT / ROLLBACK) and an EXIT HANDLER.
--       The stock check is done under SELECT ... FOR UPDATE; the existing
--       BEFORE INSERT trigger on order_items still performs the deduction.
--       Insufficient stock rolls the transaction back instead of raising.
--
--   sp_category_revenue_cursor(threshold)
--       DECLARE CURSOR / OPEN / FETCH loop with a NOT FOUND handler, a
--       per-category SELECT ... INTO and a CASE band written to a report
--       table.
--
-- Run AFTER 08_triggers.sql and before 05b_privileges.sql. Procedures use the
-- creating administrator as definer. The clerk has no cursor execution
-- privileges. The demo cleans up its practice order and retains audit results.
-- ============================================================================

USE shop_lab;

DROP PROCEDURE IF EXISTS sp_place_order;
DROP PROCEDURE IF EXISTS sp_category_revenue_cursor;
CREATE TABLE IF NOT EXISTS test_audit_results (
  test_name VARCHAR(80) NOT NULL PRIMARY KEY,
  result VARCHAR(10) NOT NULL,
  details VARCHAR(255) NOT NULL,
  tested_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

DELIMITER $$

-- ----------------------------------------------------------------------------
-- 1) Transactional order placement
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_place_order(
  IN  p_customer_id INT UNSIGNED,
  IN  p_product_id  INT UNSIGNED,
  IN  p_quantity    SMALLINT UNSIGNED,
  OUT p_order_id    INT UNSIGNED,
  OUT p_status      VARCHAR(40))
BEGIN
  DECLARE v_stock INT;
  DECLARE v_price DECIMAL(10,2);
  DECLARE v_city  VARCHAR(60);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET p_status = 'rolled back (error)';
    SET p_order_id = NULL;
  END;

  SET p_order_id = NULL;
  START TRANSACTION;

  SELECT stock_qty, unit_price INTO v_stock, v_price
    FROM products
   WHERE product_id = p_product_id
     FOR UPDATE;

  SELECT city INTO v_city
    FROM customers
   WHERE customer_id = p_customer_id;

  IF v_city IS NULL THEN
    ROLLBACK;
    SET p_status = 'rejected: unknown customer';
  ELSEIF p_quantity > v_stock THEN
    ROLLBACK;
    SET p_status = CONCAT('rejected: only ', v_stock, ' in stock');
  ELSE
    INSERT INTO orders (customer_id, order_date, status, shipping_city, total_amount)
    VALUES (p_customer_id, NOW(), 'pending', v_city, 0.00);
    SET p_order_id = LAST_INSERT_ID();

    INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
    VALUES (p_order_id, p_product_id, p_quantity, v_price, 0.00);

    UPDATE orders AS o
    JOIN (SELECT order_id, SUM(line_total) AS total
          FROM order_items WHERE order_id = p_order_id
          GROUP BY order_id) AS t ON t.order_id = o.order_id
    SET o.total_amount = t.total
    WHERE o.order_id = p_order_id;

    COMMIT;
    SET p_status = 'placed';
  END IF;
END$$

-- ----------------------------------------------------------------------------
-- 2) Cursor-driven category revenue report
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_category_revenue_cursor(IN p_threshold DECIMAL(14,2))
BEGIN
  DECLARE v_done    INT DEFAULT 0;
  DECLARE v_id      INT UNSIGNED;
  DECLARE v_name    VARCHAR(80);
  DECLARE v_lines   INT UNSIGNED;
  DECLARE v_revenue DECIMAL(14,2);

  DECLARE cur CURSOR FOR
    SELECT category_id, category_name FROM categories ORDER BY category_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  CREATE TABLE IF NOT EXISTS category_revenue_report (
    category_id   INT UNSIGNED NOT NULL,
    category_name VARCHAR(80)  NOT NULL,
    order_lines   INT UNSIGNED NOT NULL,
    revenue       DECIMAL(14,2) NOT NULL,
    revenue_band  VARCHAR(10)  NOT NULL,
    PRIMARY KEY (category_id)
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

  DELETE FROM category_revenue_report;
  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO v_id, v_name;
    IF v_done = 1 THEN
      LEAVE read_loop;
    END IF;

    SELECT COUNT(*), COALESCE(SUM(oi.line_total), 0) INTO v_lines, v_revenue
      FROM products AS p
      JOIN order_items AS oi ON oi.product_id = p.product_id
     WHERE p.category_id = v_id;

    INSERT INTO category_revenue_report
      (category_id, category_name, order_lines, revenue, revenue_band)
    VALUES
      (v_id, v_name, v_lines, v_revenue,
       CASE WHEN v_revenue >= p_threshold THEN 'high' ELSE 'low' END);
  END LOOP;
  CLOSE cur;

  INSERT INTO test_audit_results(test_name, result, details)
  VALUES ('cursor_report', 'PASS',
          'Cursor completed; verify counts and revenue with 07_selfcheck.sql')
  ON DUPLICATE KEY UPDATE result=VALUES(result), details=VALUES(details),
                          tested_at=CURRENT_TIMESTAMP;
END$$

DELIMITER ;

-- The clerk receives EXECUTE on the controlled order procedure only.
SET @grant_execute := IF(
  EXISTS(SELECT 1 FROM mysql.user WHERE user = 'shop_clerk' AND host = 'localhost'),
  'GRANT EXECUTE ON PROCEDURE shop_lab.sp_place_order TO ''shop_clerk''@''localhost''',
  'DO 0');
PREPARE stmt_grant_execute FROM @grant_execute;
EXECUTE stmt_grant_execute;
DEALLOCATE PREPARE stmt_grant_execute;

-- ============================================================================
-- Demonstration
-- ============================================================================
SELECT '--- stock before (product 203, Learning SQL) ---' AS step;
SELECT product_id, stock_qty FROM products WHERE product_id = 203;

SELECT '--- 1) place a valid order for 2 copies ---' AS step;
CALL sp_place_order(101, 203, 2, @oid, @status);
SELECT @oid AS order_id, @status AS status;
SELECT product_id, stock_qty FROM products WHERE product_id = 203;
SELECT order_id, status, total_amount FROM orders WHERE order_id = @oid;

SELECT '--- 2) oversell: 9999 copies -> rolled back, stock unchanged ---' AS step;
CALL sp_place_order(101, 203, 9999, @oid2, @status2);
SELECT @oid2 AS order_id, @status2 AS status;
SELECT product_id, stock_qty FROM products WHERE product_id = 203;

SELECT '--- 3) unknown customer -> rejected ---' AS step;
CALL sp_place_order(999999, 203, 1, @oid3, @status3);
SELECT @oid3 AS order_id, @status3 AS status;

SELECT '--- 4) cleanup the practice order ---' AS step;
DELETE FROM order_items WHERE order_id = @oid;   -- fires the delete trigger
DELETE FROM orders      WHERE order_id = @oid;
SELECT product_id, stock_qty AS stock_restored FROM products WHERE product_id = 203;
SELECT COUNT(*) AS leftover_orders FROM orders WHERE order_id IN (@oid, @oid2, @oid3);

SELECT '--- 5) cursor report: revenue band per category (threshold 25,000,000) ---' AS step;
CALL sp_category_revenue_cursor(25000000);
SELECT category_id, category_name, order_lines,
       FORMAT(revenue, 2) AS revenue, revenue_band
FROM category_revenue_report
ORDER BY revenue DESC;

