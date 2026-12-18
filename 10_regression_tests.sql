-- ============================================================================
-- Behavioural regression tests for stock triggers, procedures and transactions.
-- Run after setup. The script stops on failure. A successful run restores
-- its fixtures and records the outcome for 07_selfcheck.sql.
-- ============================================================================
USE shop_lab;

CREATE TABLE IF NOT EXISTS test_audit_results (
  test_name VARCHAR(80) NOT NULL PRIMARY KEY,
  result VARCHAR(10) NOT NULL,
  details VARCHAR(255) NOT NULL,
  tested_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

DROP PROCEDURE IF EXISTS assert_test;
DELIMITER $$
CREATE PROCEDURE assert_test(IN p_name VARCHAR(80), IN p_condition INT)
BEGIN
  IF p_condition IS NULL OR p_condition <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Behavioural regression test failed';
  END IF;
END$$

DROP PROCEDURE IF EXISTS run_stock_regression$$
CREATE PROCEDURE run_stock_regression()
BEGIN
  DECLARE v_201 INT DEFAULT 0;
  DECLARE v_202 INT DEFAULT 0;
  DECLARE v_203 INT DEFAULT 0;
  DECLARE v_rejected INT DEFAULT 0;
  DECLARE v_step VARCHAR(100) DEFAULT 'initialisation';

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT v_step AS failed_step;
    DELETE FROM test_audit_results WHERE test_name = '10_regression_tests';
    RESIGNAL;
  END;

  START TRANSACTION;
  INSERT INTO orders(order_id, customer_id, order_date, status,
                     shipping_city, total_amount)
  VALUES (999200, 101, '2026-12-16 10:00:00', 'pending', 'Nanjing', 0),
         (999201, 101, '2026-12-16 10:00:00', 'pending', 'Nanjing', 0),
         (999202, 101, '2026-12-16 10:00:00', 'pending', 'Nanjing', 0);

  SELECT stock_qty INTO v_201 FROM products WHERE product_id = 201;
  SELECT stock_qty INTO v_202 FROM products WHERE product_id = 202;
  SELECT stock_qty INTO v_203 FROM products WHERE product_id = 203;

  INSERT INTO order_items(order_id, product_id, quantity, unit_price, discount_pct)
  VALUES (999200, 201, 2, 99.00, 0.00);
  SET v_step = 'insert deduction';
  CALL assert_test('insert deduction',
    (SELECT stock_qty = v_201 - 2 FROM products WHERE product_id = 201));

  UPDATE order_items SET quantity = 3 WHERE order_id = 999200 AND product_id = 201;
  SET v_step = 'increase deduction';
  CALL assert_test('increase deduction',
    (SELECT stock_qty = v_201 - 3 FROM products WHERE product_id = 201));

  UPDATE order_items SET quantity = 1 WHERE order_id = 999200 AND product_id = 201;
  SET v_step = 'decrease restoration';
  CALL assert_test('decrease restoration',
    (SELECT stock_qty = v_201 - 1 FROM products WHERE product_id = 201));

  SET v_step = 'updated quantity changes total immediately';
  CALL assert_test(v_step, (SELECT total_amount = 99 FROM orders WHERE order_id=999200));
  UPDATE order_items SET discount_pct=12.50, unit_price=80 WHERE order_id=999200;
  SET v_step = 'discount and price change total';
  CALL assert_test(v_step, (SELECT total_amount = 70 FROM orders WHERE order_id=999200));
  UPDATE order_items SET discount_pct=0, unit_price=99 WHERE order_id=999200;

  BEGIN
    DECLARE CONTINUE HANDLER FOR SQLSTATE '45000' SET v_rejected = 1;
    SET v_rejected = 0;
    UPDATE order_items SET product_id = 202
     WHERE order_id = 999200 AND product_id = 201;
  END;
  SET v_step = 'product replacement rejected';
  CALL assert_test('product replacement rejected', v_rejected = 1);
  SET v_step = 'replacement preserved both stocks';
  CALL assert_test('replacement preserved both stocks',
    (SELECT stock_qty = v_201 - 1 FROM products WHERE product_id = 201)
    AND (SELECT stock_qty = v_202 FROM products WHERE product_id = 202));

  BEGIN
    DECLARE CONTINUE HANDLER FOR SQLSTATE '45000' SET v_rejected = 1;
    SET v_rejected = 0;
    UPDATE order_items SET quantity = 9999
     WHERE order_id = 999200 AND product_id = 201;
  END;
  SET v_step = 'excessive update rejected with clear error';
  CALL assert_test('excessive update rejected with clear error', v_rejected = 1);
  SET v_step = 'excessive update did not change stock';
  CALL assert_test('excessive update did not change stock',
    (SELECT stock_qty = v_201 - 1 FROM products WHERE product_id = 201));

  INSERT INTO order_items(order_id, product_id, quantity, unit_price, discount_pct)
  VALUES (999200, 202, 1, 59.00, 0.00);
  SET v_step = 'total follows line changes';
  CALL assert_test('total follows line changes',
    (SELECT total_amount = 158.00 FROM orders WHERE order_id = 999200));
  DELETE FROM order_items WHERE order_id = 999200 AND product_id = 201;
  SET v_step = 'delete restores stock';
  CALL assert_test('delete restores stock',
    (SELECT stock_qty = v_201 FROM products WHERE product_id = 201));
  SET v_step = 'delete updates order total';
  CALL assert_test('delete updates order total',
    (SELECT total_amount = 59.00 FROM orders WHERE order_id = 999200));
  DELETE FROM order_items WHERE order_id = 999200;
  SET v_step = 'deleting all lines leaves zero total';
  CALL assert_test('deleting all lines leaves zero total',
    (SELECT total_amount = 0.00 FROM orders WHERE order_id = 999200));
  ROLLBACK;

  SET v_step = 'fixture rollback restores products';
  CALL assert_test('fixture rollback restores products',
    (SELECT stock_qty = v_201 FROM products WHERE product_id = 201)
    AND (SELECT stock_qty = v_202 FROM products WHERE product_id = 202));
  SET v_step = 'fixture rollback removes order';
  CALL assert_test('fixture rollback removes order',
    (SELECT COUNT(*) = 0 FROM orders WHERE order_id = 999200));

  CALL sp_place_order(101, 203, 2, @audit_oid, @audit_status);
  SET v_step = 'procedure accepts valid order';
  SET v_step = 'procedure accepts valid order';
  CALL assert_test('procedure accepts valid order',
    @audit_status = 'placed' AND @audit_oid IS NOT NULL);
  SET v_step = 'procedure deducts stock and total';
  SET v_step = 'procedure deducts stock and total';
  CALL assert_test('procedure deducts stock and total',
    (SELECT stock_qty = v_203 - 2 FROM products WHERE product_id = 203)
    AND (SELECT total_amount = 90.00 FROM orders WHERE order_id = @audit_oid));
  CALL sp_place_order(101, 203, 9999, @audit_oid2, @audit_status2);
  SET v_step = 'procedure rejects excess quantity';
  SET v_step = 'procedure rejects excess quantity';
  CALL assert_test('procedure rejects excess quantity',
    @audit_oid2 IS NULL AND @audit_status2 LIKE 'rejected:%');
  CALL sp_place_order(999999, 203, 1, @audit_oid3, @audit_status3);
  SET v_step = 'procedure rejects unknown customer';
  SET v_step = 'procedure rejects unknown customer';
  CALL assert_test('procedure rejects unknown customer',
    @audit_oid3 IS NULL AND @audit_status3 = 'rejected: unknown customer');
  CALL sp_place_order(101, 999999, 1, @audit_oid4, @audit_status4);
  SET v_step = 'procedure rejects unknown product without mislabelling';
  SET v_step = 'procedure rejects unknown product without mislabelling';
  CALL assert_test('procedure rejects unknown product without mislabelling',
    @audit_oid4 IS NULL AND @audit_status4 = 'rolled back (error)');
  CALL sp_place_order(101, 203, 0, @audit_oid5, @audit_status5);
  SET v_step = 'procedure rejects zero quantity';
  SET v_step = 'procedure rejects zero quantity';
  CALL assert_test('procedure rejects zero quantity',
    @audit_oid5 IS NULL AND @audit_status5 = 'rolled back (error)');

  DELETE FROM order_items WHERE order_id = @audit_oid;
  DELETE FROM orders WHERE order_id = @audit_oid;
  SET v_step = 'procedure fixture cleanup restores stock';
  CALL assert_test('procedure fixture cleanup restores stock',
    (SELECT stock_qty = v_203 FROM products WHERE product_id = 203));

  INSERT INTO test_audit_results(test_name, result, details)
  VALUES ('10_regression_tests', 'PASS',
          '22 assertions: insert/update/delete/product replacement/totals/rollback/procedures')
  ON DUPLICATE KEY UPDATE result = VALUES(result), details = VALUES(details),
                          tested_at = CURRENT_TIMESTAMP;
  COMMIT;
END$$
DELIMITER ;

CALL run_stock_regression();
DROP PROCEDURE run_stock_regression;
DROP PROCEDURE assert_test;
SELECT test_name, result, details, tested_at FROM test_audit_results;
