-- ============================================================================
-- Stock integrity and order totals: automatic maintenance on every line change.
-- ============================================================================
-- Stock checks and deductions precede the change. AFTER triggers adjust
-- the header on insert and delete. Updates apply the new amount minus the old.
-- An order or product key change is rejected: use DELETE + INSERT in a transaction.
-- Cascades bypass line triggers. Delete lines explicitly before deleting a header
-- if stock must be restored. BEFORE UPDATE uses the new inputs directly.
-- ============================================================================
USE shop_lab;

DROP TRIGGER IF EXISTS trg_items_stock_insert;
DROP TRIGGER IF EXISTS trg_items_stock_insert_total;
DROP TRIGGER IF EXISTS trg_items_stock_update;
DROP TRIGGER IF EXISTS trg_items_stock_delete;

DELIMITER $$

CREATE TRIGGER trg_items_stock_insert
BEFORE INSERT ON order_items
FOR EACH ROW
BEGIN
  IF NEW.quantity > (SELECT stock_qty FROM products WHERE product_id = NEW.product_id FOR UPDATE) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Insufficient stock for this order line';
  END IF;
  UPDATE products
     SET stock_qty = stock_qty - NEW.quantity
   WHERE product_id = NEW.product_id;
END$$

CREATE TRIGGER trg_items_stock_insert_total
AFTER INSERT ON order_items
FOR EACH ROW
BEGIN
  UPDATE orders
     SET total_amount = total_amount + NEW.line_total
   WHERE order_id = NEW.order_id;
END$$

CREATE TRIGGER trg_items_stock_update
BEFORE UPDATE ON order_items
FOR EACH ROW
BEGIN
  IF NEW.order_id <> OLD.order_id OR NEW.product_id <> OLD.product_id THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Order and product cannot change: delete the old line and insert a new one';
  END IF;

  IF NEW.quantity > OLD.quantity THEN
    IF NEW.quantity - OLD.quantity >
       (SELECT stock_qty FROM products WHERE product_id = OLD.product_id FOR UPDATE) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Insufficient stock for the increased quantity';
    END IF;
    UPDATE products
       SET stock_qty = stock_qty - (NEW.quantity - OLD.quantity)
     WHERE product_id = OLD.product_id;
  ELSEIF NEW.quantity < OLD.quantity THEN
    UPDATE products
       SET stock_qty = stock_qty + (OLD.quantity - NEW.quantity)
     WHERE product_id = OLD.product_id;
  END IF;

  UPDATE orders
     SET total_amount = total_amount - OLD.line_total
         + ROUND(NEW.quantity * NEW.unit_price * (1 - NEW.discount_pct / 100), 2)
   WHERE order_id = NEW.order_id;
END$$

CREATE TRIGGER trg_items_stock_delete
AFTER DELETE ON order_items
FOR EACH ROW
BEGIN
  UPDATE products
     SET stock_qty = stock_qty + OLD.quantity
   WHERE product_id = OLD.product_id;
  UPDATE orders
     SET total_amount = total_amount - OLD.line_total
   WHERE order_id = OLD.order_id;
END$$

DELIMITER ;

SELECT trigger_name, event_manipulation, action_timing, event_object_table
FROM information_schema.triggers
WHERE trigger_schema = 'shop_lab'
ORDER BY trigger_name;

-- Demonstration: stock 70 -> 66 -> 68 -> 70; totals update with the lines.
SELECT '--- stock before ---' AS step;
SELECT product_id, product_name, stock_qty FROM products WHERE product_id = 203;
INSERT INTO orders (order_id, customer_id, order_date, status, shipping_city, total_amount)
VALUES (999100, 101, '2026-12-14 10:00:00', 'pending', 'Nanjing', 0.00);

INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
VALUES (999100, 203, 4, 45.00, 0.00);
SELECT product_id, stock_qty FROM products WHERE product_id = 203;
SELECT order_id, total_amount FROM orders WHERE order_id = 999100;

UPDATE order_items SET quantity = 2 WHERE order_id = 999100 AND product_id = 203;
SELECT product_id, stock_qty FROM products WHERE product_id = 203;
SELECT order_id, total_amount FROM orders WHERE order_id = 999100;

DELETE FROM order_items WHERE order_id = 999100 AND product_id = 203;
SELECT product_id, stock_qty FROM products WHERE product_id = 203;
SELECT order_id, total_amount FROM orders WHERE order_id = 999100;

-- Intentional Error 1644: stock is unchanged and cleanup can continue.
INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
VALUES (999100, 203, 9999, 45.00, 0.00);
SELECT product_id, stock_qty FROM products WHERE product_id = 203;
DELETE FROM orders WHERE order_id = 999100;
SELECT (SELECT stock_qty FROM products WHERE product_id = 203) AS stock_203,
       (SELECT COUNT(*) FROM order_items WHERE order_id = 999100) AS leftover_lines,
       (SELECT COUNT(*) FROM orders WHERE order_id = 999100) AS leftover_orders;
