-- ============================================================================
-- bench/drop_indexes.sql - restores the "no secondary index" baseline:
--   1. re-creates the single-column indexes required by the foreign keys
--      (MySQL silently drops an implicit FK index when a new index covers it)
--   2. drops the six performance indexes
-- Idempotent: everything is guarded by information_schema lookups.
-- ============================================================================
USE shop_lab;

DROP PROCEDURE IF EXISTS ensure_index;
DELIMITER $$
CREATE PROCEDURE ensure_index(IN p_table VARCHAR(64), IN p_index VARCHAR(64), IN p_columns VARCHAR(255))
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

-- 1) foreign-key support indexes must exist before the composites go away
CALL ensure_index('orders',      'fk_orders_customer',   'customer_id');
CALL ensure_index('order_items', 'fk_items_product',     'product_id');
CALL ensure_index('products',    'fk_products_category', 'category_id');

-- 2) remove the performance indexes
CALL drop_index_if_exists('orders',      'idx_orders_customer_date');
CALL drop_index_if_exists('orders',      'idx_orders_date');
CALL drop_index_if_exists('orders',      'idx_orders_status');
CALL drop_index_if_exists('order_items', 'idx_items_product_total');
CALL drop_index_if_exists('order_items', 'idx_items_line_total');
CALL drop_index_if_exists('products',    'idx_products_category_price');

DROP PROCEDURE drop_index_if_exists;
DROP PROCEDURE ensure_index;
