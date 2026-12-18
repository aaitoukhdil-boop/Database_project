-- ============================================================================
-- Final Project: Campus Online Store (shop_lab)
-- File 01 - Database schema (DDL): 11 tables, full integrity constraints
-- Course: Database Fundamentals & Systems
-- Demonstrates: Exp 1 (DDL + PK/FK/CHECK/UNIQUE), Exp 10 (FK ON UPDATE
--               CASCADE), Exp 11 (named CHECK constraints, composite FK)
-- ============================================================================
-- Run order: 01_schema.sql -> 02_seed_base.sql -> 03_generate_bulk.sql
--            -> 04_analysis.sql -> 05_views.sql -> 06_performance.sql
--            -> 08 triggers -> 09 procedures -> 05b access -> tests -> 07 self-check
-- ============================================================================

CREATE DATABASE IF NOT EXISTS shop_lab
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE shop_lab;

-- Reset only this project's tables (children first). Never touches other
-- databases such as library_lab.
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS test_audit_results, category_revenue_report;
DROP TABLE IF EXISTS inventory_movements;
DROP TABLE IF EXISTS reviews;
DROP TABLE IF EXISTS returns;
DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS supplies;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS suppliers;
DROP TABLE IF EXISTS categories;
SET FOREIGN_KEY_CHECKS = 1;

-- ----------------------------------------------------------------------------
-- 1. categories : self-referencing hierarchy (Electronics > Laptops > ...)
-- ----------------------------------------------------------------------------
CREATE TABLE categories (
  category_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  category_name VARCHAR(80)  NOT NULL,
  parent_id     INT UNSIGNED NULL,
  PRIMARY KEY (category_id),
  UNIQUE KEY uq_categories_name (category_name),
  CONSTRAINT fk_categories_parent
    FOREIGN KEY (parent_id) REFERENCES categories (category_id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 2. suppliers
-- ----------------------------------------------------------------------------
CREATE TABLE suppliers (
  supplier_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  supplier_name VARCHAR(120) NOT NULL,
  country       VARCHAR(60)  NOT NULL DEFAULT 'China',
  contact_email VARCHAR(120) NOT NULL,
  rating        TINYINT UNSIGNED NULL,
  PRIMARY KEY (supplier_id),
  UNIQUE KEY uq_suppliers_email (contact_email),
  CONSTRAINT chk_suppliers_rating CHECK (rating BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 3. products
-- ----------------------------------------------------------------------------
CREATE TABLE products (
  product_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  sku          CHAR(12)     NOT NULL,
  product_name VARCHAR(150) NOT NULL,
  category_id  INT UNSIGNED NOT NULL,
  supplier_id  INT UNSIGNED NOT NULL,
  unit_price   DECIMAL(10,2) NOT NULL,
  stock_qty    INT           NOT NULL DEFAULT 0,
  is_active    TINYINT(1)    NOT NULL DEFAULT 1,
  created_at   DATE          NOT NULL,
  PRIMARY KEY (product_id),
  UNIQUE KEY uq_products_sku (sku),
  CONSTRAINT fk_products_category
    FOREIGN KEY (category_id) REFERENCES categories (category_id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_products_supplier
    FOREIGN KEY (supplier_id) REFERENCES suppliers (supplier_id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_products_price CHECK (unit_price > 0),
  CONSTRAINT chk_products_stock CHECK (stock_qty >= 0),
  CONSTRAINT chk_products_active CHECK (is_active IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 4. customers
-- ----------------------------------------------------------------------------
CREATE TABLE customers (
  customer_id INT UNSIGNED NOT NULL AUTO_INCREMENT,
  full_name   VARCHAR(100) NOT NULL,
  email       VARCHAR(150) NOT NULL,
  phone       VARCHAR(30)  NULL,                       -- NULL = not provided
  city        VARCHAR(60)  NOT NULL,
  country     VARCHAR(60)  NOT NULL DEFAULT 'China',
  signup_date DATE         NOT NULL,
  loyalty_tier VARCHAR(10) NOT NULL DEFAULT 'bronze',
  PRIMARY KEY (customer_id),
  UNIQUE KEY uq_customers_email (email),
  CONSTRAINT chk_customers_tier
    CHECK (loyalty_tier IN ('bronze', 'silver', 'gold')),
  CONSTRAINT chk_customers_signup CHECK (signup_date >= '2020-01-01')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 5. orders
--    total_amount is a denormalised roll-up maintained by a CTE + UPDATE
--    (Exp 9, Task 5 technique); Q19 verifies and recalculates it.
-- ----------------------------------------------------------------------------
CREATE TABLE orders (
  order_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
  customer_id  INT UNSIGNED NOT NULL,
  order_date   DATETIME     NOT NULL,
  status       VARCHAR(12)  NOT NULL DEFAULT 'pending',
  shipping_city VARCHAR(60) NOT NULL,
  total_amount DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  PRIMARY KEY (order_id),
  CONSTRAINT fk_orders_customer
    FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_orders_status
    CHECK (status IN ('pending', 'paid', 'shipped', 'delivered', 'cancelled', 'returned')),
  CONSTRAINT chk_orders_total CHECK (total_amount >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 6. order_items : composite PK, generated column, composite FK
-- ----------------------------------------------------------------------------
CREATE TABLE order_items (
  order_id     INT UNSIGNED NOT NULL,
  product_id   INT UNSIGNED NOT NULL,
  quantity     SMALLINT UNSIGNED NOT NULL,
  unit_price   DECIMAL(10,2) NOT NULL,
  discount_pct DECIMAL(5,2)  NOT NULL DEFAULT 0.00,
  -- STORED generated column: always consistent with its inputs, and it can be
  -- indexed (used in 06_performance.sql).
  line_total   DECIMAL(12,2)
               AS (ROUND(quantity * unit_price * (1 - discount_pct / 100), 2)) STORED,
  PRIMARY KEY (order_id, product_id),
  CONSTRAINT fk_items_order
    FOREIGN KEY (order_id) REFERENCES orders (order_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT fk_items_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT chk_items_qty      CHECK (quantity > 0),
  CONSTRAINT chk_items_price    CHECK (unit_price > 0),
  CONSTRAINT chk_items_discount CHECK (discount_pct BETWEEN 0 AND 100)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 7. payments
-- ----------------------------------------------------------------------------
CREATE TABLE payments (
  payment_id INT UNSIGNED NOT NULL AUTO_INCREMENT,
  order_id   INT UNSIGNED NOT NULL,
  method     VARCHAR(12)  NOT NULL,
  amount     DECIMAL(12,2) NOT NULL,
  paid_at    DATETIME     NOT NULL,
  status     VARCHAR(10)  NOT NULL DEFAULT 'captured',
  PRIMARY KEY (payment_id),
  CONSTRAINT fk_payments_order
    FOREIGN KEY (order_id) REFERENCES orders (order_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT chk_payments_method CHECK (method IN ('card', 'alipay', 'wechat', 'cod')),
  CONSTRAINT chk_payments_status CHECK (status IN ('captured', 'refunded', 'failed')),
  CONSTRAINT chk_payments_amount CHECK (amount > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 8. returns : composite FK to order_items(order_id, product_id)
-- ----------------------------------------------------------------------------
CREATE TABLE returns (
  return_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  order_id     INT UNSIGNED NOT NULL,
  product_id   INT UNSIGNED NOT NULL,
  quantity     SMALLINT UNSIGNED NOT NULL,
  reason       VARCHAR(60)  NOT NULL,
  requested_at DATE         NOT NULL,
  status       VARCHAR(12)  NOT NULL DEFAULT 'requested',
  PRIMARY KEY (return_id),
  UNIQUE KEY uq_returns_line (order_id, product_id),
  CONSTRAINT fk_returns_item
    FOREIGN KEY (order_id, product_id)
    REFERENCES order_items (order_id, product_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT chk_returns_qty CHECK (quantity > 0),
  CONSTRAINT chk_returns_status
    CHECK (status IN ('requested', 'approved', 'rejected', 'refunded'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 9. reviews : one review per customer per product
-- ----------------------------------------------------------------------------
CREATE TABLE reviews (
  review_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  customer_id INT UNSIGNED NOT NULL,
  product_id  INT UNSIGNED NOT NULL,
  rating      TINYINT      NOT NULL,
  comment     VARCHAR(300) NULL,
  review_date DATE         NOT NULL,
  PRIMARY KEY (review_id),
  UNIQUE KEY uq_reviews_customer_product (customer_id, product_id),
  CONSTRAINT fk_reviews_customer
    FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT fk_reviews_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT chk_reviews_rating CHECK (rating BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 10. supplies : many-to-many supplier <-> product (drives the division query)
-- ----------------------------------------------------------------------------
CREATE TABLE supplies (
  supplier_id    INT UNSIGNED NOT NULL,
  product_id     INT UNSIGNED NOT NULL,
  supply_price   DECIMAL(10,2) NOT NULL,
  lead_time_days SMALLINT      NOT NULL DEFAULT 7,
  PRIMARY KEY (supplier_id, product_id),
  CONSTRAINT fk_supplies_supplier
    FOREIGN KEY (supplier_id) REFERENCES suppliers (supplier_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT fk_supplies_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT chk_supplies_price CHECK (supply_price > 0),
  CONSTRAINT chk_supplies_lead  CHECK (lead_time_days BETWEEN 0 AND 365)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- 11. inventory_movements : audit trail; ref_order_id NULL = stock-in without
--     an order (this nullable FK is what makes the FULL OUTER JOIN demo real)
-- ----------------------------------------------------------------------------
CREATE TABLE inventory_movements (
  movement_id   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  product_id    INT UNSIGNED NOT NULL,
  movement_type VARCHAR(8)  NOT NULL,
  quantity      INT         NOT NULL,
  moved_at      DATETIME    NOT NULL,
  ref_order_id  INT UNSIGNED NULL,
  note          VARCHAR(120) NULL,
  PRIMARY KEY (movement_id),
  KEY idx_mov_product_time (product_id, moved_at),
  CONSTRAINT fk_mov_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_mov_order
    FOREIGN KEY (ref_order_id) REFERENCES orders (order_id)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT chk_mov_type CHECK (movement_type IN ('in', 'out', 'adjust')),
  CONSTRAINT chk_mov_qty  CHECK (quantity <> 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ----------------------------------------------------------------------------
-- Deliberately NO secondary helper indexes yet:
-- 06_performance.sql creates them and measures before/after, so the report has
-- a genuine optimisation section instead of a pre-tuned schema.
-- ----------------------------------------------------------------------------
