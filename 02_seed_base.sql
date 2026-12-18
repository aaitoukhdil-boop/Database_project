-- ============================================================================
-- File 02 - Hand-written base data (small, realistic, explainable)
-- Demonstrates: Exp 2 (multi-row INSERT), Exp 9 (CTE + UPDATE roll-up)
-- ============================================================================
-- Design goals for the base rows (they make the analysis queries in
-- 04_analysis.sql easy to explain in the report):
--   * customer 103 bought ALL 6 "Database" books      -> division query = TRUE
--   * customer 104 bought 5 of the 6                 -> division query = FALSE
--   * customers 105 and 129 have no orders            -> EXISTS / NOT EXISTS
--   * customer 106 bought Electronics but no Database books -> EXCEPT
--   * customer 107 bought in both categories          -> INTERSECT
--   * customer 108 only ever cancelled / delivered    -> status filters
--   * products 107, 110, 111, 210, 302, 303, 304 are never sold -> LEFT JOIN
--   * supplier 1 supplies all 6 Database books        -> division on M:N table
--   * supplier 2 supplies only 5 of them             -> negative case
-- ============================================================================

USE shop_lab;

-- ----------------------------------------------------------------------------
-- Categories (12 rows, two levels)
-- ----------------------------------------------------------------------------
INSERT INTO categories (category_id, category_name, parent_id) VALUES
  (1,  'Electronics',        NULL),
  (2,  'Books',              NULL),
  (3,  'Home & Kitchen',     NULL),
  (4,  'Sports',             NULL),
  (5,  'Laptops',            1),
  (6,  'Phones',             1),
  (7,  'Audio',              1),
  (8,  'Database',           2),
  (9,  'Fiction',            2),
  (10, 'Cookware',           3),
  (11, 'Kitchen Appliances', 3),
  (12, 'Fitness',            4);

-- ----------------------------------------------------------------------------
-- Suppliers (10 rows)
-- ----------------------------------------------------------------------------
INSERT INTO suppliers (supplier_id, supplier_name, country, contact_email, rating) VALUES
  (1,  'Nanjing Tech Books Co.',   'China', 'sales@njtechbooks.example.com',  5),
  (2,  'Shanghai Media Supply',    'China', 'orders@shmediasupply.example.com', 4),
  (3,  'Yiwu Home Goods Ltd.',     'China', 'contact@yiwuhome.example.com',   3),
  (4,  'Shenzhen Accessories Inc.','China', 'hello@szaccessories.example.com', 4),
  (5,  'Suzhou Display Systems',   'China', 'info@szdisplay.example.com',     5),
  (6,  'Taipei Compute Corp.',     'China', 'sales@taipeicompute.example.com', 4),
  (7,  'Dongguan Mobile Works',    'China', 'team@dgmobile.example.com',      3),
  (8,  'Guangzhou Audio Lab',      'China', 'support@gzaudio.example.com',    4),
  (9,  'Beijing Book Distributor', 'China', 'b2b@bjbooks.example.com',        5),
  (10, 'Hangzhou Kitchenware Co.', 'China', 'service@hzkitchen.example.com',  4);

-- ----------------------------------------------------------------------------
-- Products (42 rows). Category 8 "Database" has exactly 6 products on purpose.
-- ----------------------------------------------------------------------------
INSERT INTO products
  (product_id, sku, product_name, category_id, supplier_id, unit_price, stock_qty, is_active, created_at) VALUES
  (101, 'SKU-101', 'Wireless Mouse',            1,  4,   25.00, 120, 1, '2024-02-10'),
  (102, 'SKU-102', 'Mechanical Keyboard',       1,  4,   89.00,  60, 1, '2024-02-12'),
  (103, 'SKU-103', '4K Monitor 27 inch',        1,  5,  299.00,  25, 1, '2024-02-15'),
  (104, 'SKU-104', 'USB-C Hub 7-in-1',          1,  5,   45.00,  80, 1, '2024-03-01'),
  (105, 'SKU-105', 'Webcam 1080p',              1,  4,   59.00,  40, 1, '2024-03-05'),
  (106, 'SKU-106', 'UltraBook 14',              5,  6, 1099.00,  12, 1, '2024-04-01'),
  (107, 'SKU-107', 'Gaming Laptop 15',          5,  6, 1599.00,   8, 1, '2024-04-03'),
  (108, 'SKU-108', 'Smartphone X',              6,  7,  799.00,  18, 1, '2024-04-10'),
  (109, 'SKU-109', 'Smartphone Mini',           6,  7,  599.00,  22, 1, '2024-04-12'),
  (110, 'SKU-110', 'Noise-Cancelling Headphones',7, 8,  249.00,  30, 1, '2024-05-02'),
  (111, 'SKU-111', 'Bluetooth Earbuds',         7,  8,  129.00,  45, 1, '2024-05-04'),
  (112, 'SKU-112', 'Desktop Speaker',           7,  8,   79.00,  28, 1, '2024-05-06'),
  (113, 'SKU-113', 'Tablet Stand Aluminium',    1,  4,   35.00,  70, 1, '2024-05-20'),
  (114, 'SKU-114', 'Portable SSD 1TB',          1,  6,  119.00,  35, 1, '2024-06-01'),
  (115, 'SKU-115', 'HDMI Cable 2m',             1,  4,   15.00, 200, 1, '2024-06-03'),
  (116, 'SKU-116', 'Laptop Sleeve 14 inch',     5,  4,   29.00,  90, 1, '2024-06-05'),
  (117, 'SKU-117', 'Clear Phone Case',          6,  4,   19.00, 150, 1, '2024-06-07'),
  (201, 'SKU-201', 'Database System Concepts',  8,  1,   99.00,  40, 1, '2024-01-15'),
  (202, 'SKU-202', 'SQL Antipatterns',          8,  1,   59.00,  55, 1, '2024-01-17'),
  (203, 'SKU-203', 'Learning SQL',              8,  1,   45.00,  70, 1, '2024-01-19'),
  (204, 'SKU-204', 'High Performance MySQL',    8,  2,   69.00,  33, 1, '2024-01-21'),
  (205, 'SKU-205', 'Database Design Solutions', 8,  2,   79.00,  21, 1, '2024-01-23'),
  (206, 'SKU-206', 'SQL Pocket Guide',          8,  1,   29.00,  85, 1, '2024-01-25'),
  (207, 'SKU-207', 'The Silent Library',        9,  9,   19.00,  60, 1, '2024-01-27'),
  (208, 'SKU-208', 'Midnight in Nanjing',       9,  9,   22.00,  48, 1, '2024-01-29'),
  (209, 'SKU-209', 'The Last Query',            9,  9,   25.00,  36, 1, '2024-01-31'),
  (210, 'SKU-210', 'Short Stories Collection',  9,  9,   18.00,  52, 1, '2024-02-02'),
  (301, 'SKU-301', 'Ceramic Dinner Set',        3, 10,   89.00,  26, 1, '2024-03-10'),
  (302, 'SKU-302', 'Stainless Steel Pot',       3, 10,   65.00,   0, 1, '2024-03-12'),
  (303, 'SKU-303', 'Non-stick Frying Pan',     10, 10,   39.00,  44, 1, '2024-03-14'),
  (304, 'SKU-304', 'Chef Knife 8 inch',        10, 10,   55.00,  19, 1, '2024-03-16'),
  (305, 'SKU-305', 'Air Fryer 5L',             11,  3,  129.00,  32, 1, '2024-03-20'),
  (306, 'SKU-306', 'Electric Kettle',          11,  3,   35.00,  75, 1, '2024-03-22'),
  (307, 'SKU-307', 'Coffee Machine',           11, 10,  199.00,  14, 1, '2024-03-24'),
  (308, 'SKU-308', 'Blender 1.5L',             11, 10,   99.00,  27, 1, '2024-03-26'),
  (309, 'SKU-309', 'Toaster 2-Slice',          11, 10,   45.00,  41, 1, '2024-03-28'),
  (401, 'SKU-401', 'Yoga Mat',                  4,  4,   29.00,  55, 1, '2024-04-20'),
  (402, 'SKU-402', 'Dumbbell Set 10kg',         4,  4,   89.00,  20, 1, '2024-04-22'),
  (403, 'SKU-403', 'Running Shoes',             4,  4,  119.00,  38, 1, '2024-04-24'),
  (404, 'SKU-404', 'Resistance Bands Set',     12,  4,   25.00,  65, 1, '2024-04-26'),
  (405, 'SKU-405', 'Fitness Tracker',          12,  4,  149.00,  24, 1, '2024-04-28'),
  (406, 'SKU-406', 'Water Bottle 750ml',        4,  4,   19.00, 120, 1, '2024-04-30');

-- ----------------------------------------------------------------------------
-- Supplies (M:N). Supplier 1 covers all 6 Database books, supplier 2 only 5.
-- ----------------------------------------------------------------------------
INSERT INTO supplies (supplier_id, product_id, supply_price, lead_time_days) VALUES
  (1, 201, 59.40, 5), (1, 202, 35.40, 5), (1, 203, 27.00, 5),
  (1, 204, 41.40, 7), (1, 205, 47.40, 7), (1, 206, 17.40, 3),
  (2, 201, 62.00, 6), (2, 202, 36.50, 6), (2, 203, 28.00, 6),
  (2, 204, 42.00, 8), (2, 205, 48.00, 8),
  (3, 201, 61.00, 9), (3, 202, 37.00, 9),
  (3, 305, 78.00, 12), (3, 306, 21.00, 10), (3, 307, 118.00, 14),
  (4, 101, 15.00, 4), (4, 102, 53.00, 4), (4, 104, 27.00, 5),
  (4, 105, 35.00, 5), (4, 113, 21.00, 3), (4, 115, 9.00, 2),
  (4, 116, 17.00, 3), (4, 117, 11.00, 3),
  (4, 401, 17.00, 6), (4, 402, 53.00, 8), (4, 403, 71.00, 8),
  (4, 404, 15.00, 5), (4, 405, 89.00, 9), (4, 406, 11.00, 4),
  (5, 103, 179.00, 10), (5, 104, 26.00, 6),
  (6, 106, 659.00, 15), (6, 107, 959.00, 15), (6, 114, 71.00, 9),
  (7, 108, 479.00, 12), (7, 109, 359.00, 12),
  (8, 110, 149.00, 10), (8, 111, 77.00, 10), (8, 112, 47.00, 8),
  (9, 202, 35.90, 7), (9, 203, 27.50, 7), (9, 204, 41.90, 7),
  (9, 205, 47.90, 7), (9, 206, 17.90, 7), (9, 207, 11.40, 6),
  (9, 208, 13.20, 6), (9, 209, 15.00, 6), (9, 210, 10.80, 6),
  (10, 301, 53.00, 9), (10, 302, 39.00, 9), (10, 303, 23.00, 8),
  (10, 304, 33.00, 8), (10, 308, 59.00, 11), (10, 309, 27.00, 9);

-- ----------------------------------------------------------------------------
-- Customers (30 rows). Several have NULL phone on purpose (Exp 3 IS NULL).
-- ----------------------------------------------------------------------------
INSERT INTO customers
  (customer_id, full_name, email, phone, city, country, signup_date, loyalty_tier) VALUES
  (101, 'Alice Zhang',   'alice.zhang@example.com',   '13800138001', 'Nanjing',   'China', '2023-03-12', 'gold'),
  (102, 'Bob Li',        'bob.li@example.com',        '13800138002', 'Shanghai',  'China', '2023-05-08', 'silver'),
  (103, 'Chen Wei',      'chen.wei@example.com',      '13900139003', 'Nanjing',   'China', '2024-01-20', 'gold'),
  (104, 'Diana Wu',      'diana.wu@example.com',      NULL,          'Hangzhou',  'China', '2024-02-14', 'silver'),
  (105, 'Evan Zhou',     'evan.zhou@example.com',     '13700137005', 'Suzhou',    'China', '2024-03-01', 'bronze'),
  (106, 'Fiona Sun',     'fiona.sun@example.com',     '13600136006', 'Beijing',   'China', '2024-04-18', 'silver'),
  (107, 'George Ma',     'george.ma@example.com',     NULL,          'Shanghai',  'China', '2024-05-22', 'gold'),
  (108, 'Hana Ito',      'hana.ito@example.com',      '13500135008', 'Nanjing',   'China', '2024-06-30', 'bronze'),
  (109, 'Ivan Petrov',   'ivan.petrov@example.com',   '13400134009', 'Guangzhou', 'China', '2024-07-11', 'gold'),
  (110, 'Judy Kim',      'judy.kim@example.com',      '13300133010', 'Chengdu',   'China', '2024-08-05', 'bronze'),
  (111, 'Kevin Zhao',    'kevin.zhao@example.com',    '13200132011', 'Wuhan',     'China', '2024-09-09', 'silver'),
  (112, 'Lily Chen',     'lily.chen@example.com',     NULL,          'Nanjing',   'China', '2024-10-21', 'silver'),
  (113, 'Mike Huang',    'mike.huang@example.com',    '13100131013', 'Hangzhou',  'China', '2025-01-06', 'bronze'),
  (114, 'Nina Xu',       'nina.xu@example.com',       '13000130014', 'Suzhou',    'China', '2025-02-17', 'silver'),
  (115, 'Oscar Lin',     'oscar.lin@example.com',     '18900189015', 'Beijing',   'China', '2025-03-29', 'gold'),
  (116, 'Priya Nair',    'priya.nair@example.com',    '18800188016', 'Shanghai',  'China', '2025-05-04', 'silver'),
  (117, 'Quinn He',      'quinn.he@example.com',      '18700187017', 'Guangzhou', 'China', '2025-06-15', 'bronze'),
  (118, 'Rachel Gu',     'rachel.gu@example.com',     NULL,          'Nanjing',   'China', '2025-07-27', 'silver'),
  (119, 'Sam Tan',       'sam.tan@example.com',       '18600186019', 'Nanjing',   'China', '2025-08-30', 'gold'),
  (120, 'Tina Lu',       'tina.lu@example.com',       '18500185020', 'Shanghai',  'China', '2025-10-11', 'silver'),
  (121, 'Uma Patel',     'uma.patel@example.com',     '18400184021', 'Hangzhou',  'China', '2025-11-23', 'bronze'),
  (122, 'Victor Cao',    'victor.cao@example.com',    '18300183022', 'Suzhou',    'China', '2026-01-05', 'silver'),
  (123, 'Wendy Fang',    'wendy.fang@example.com',    NULL,          'Beijing',   'China', '2026-02-16', 'bronze'),
  (124, 'Xander Yu',     'xander.yu@example.com',     '18200182024', 'Chengdu',   'China', '2026-03-28', 'gold'),
  (125, 'Yara Ali',      'yara.ali@example.com',      '18100181025', 'Wuhan',     'China', '2026-05-09', 'silver'),
  (126, 'Zoe Meng',      'zoe.meng@example.com',      '18000180026', 'Nanjing',   'China', '2026-06-20', 'bronze'),
  (127, 'Aaron Deng',    'aaron.deng@example.com',    '17900179027', 'Shanghai',  'China', '2026-07-31', 'silver'),
  (128, 'Bella Qiu',     'bella.qiu@example.com',     '17800178028', 'Hangzhou',  'China', '2026-09-11', 'gold'),
  (129, 'Carl Ren',      'carl.ren@example.com',      NULL,          'Suzhou',    'China', '2026-10-02', 'bronze'),
  (130, 'Dana Shen',     'dana.shen@example.com',     '17700177030', 'Chengdu',   'China', '2026-10-19', 'silver');

-- ----------------------------------------------------------------------------
-- Orders (48 base orders; 105 and 129 stay orderless on purpose)
-- ----------------------------------------------------------------------------
INSERT INTO orders (order_id, customer_id, order_date, status, shipping_city) VALUES
  (1,  101, '2026-11-02 10:15:00', 'delivered', 'Nanjing'),
  (2,  101, '2026-11-20 14:40:00', 'delivered', 'Nanjing'),
  (3,  103, '2026-10-15 09:05:00', 'delivered', 'Nanjing'),
  (4,  103, '2026-11-25 16:20:00', 'delivered', 'Nanjing'),
  (5,  104, '2026-10-16 11:00:00', 'delivered', 'Hangzhou'),
  (6,  104, '2026-11-01 20:10:00', 'paid',      'Hangzhou'),
  (7,  106, '2026-09-10 08:30:00', 'delivered', 'Beijing'),
  (8,  106, '2026-10-05 13:25:00', 'shipped',   'Beijing'),
  (9,  107, '2026-08-21 15:45:00', 'delivered', 'Shanghai'),
  (10, 107, '2026-09-15 19:05:00', 'delivered', 'Shanghai'),
  (11, 108, '2026-07-02 10:00:00', 'cancelled', 'Nanjing'),
  (12, 108, '2026-07-20 12:30:00', 'delivered', 'Nanjing'),
  (13, 102, '2026-06-11 09:50:00', 'delivered', 'Shanghai'),
  (14, 102, '2026-09-09 17:15:00', 'returned',  'Shanghai'),
  (15, 109, '2026-05-14 11:20:00', 'delivered', 'Guangzhou'),
  (16, 109, '2026-06-18 14:00:00', 'delivered', 'Guangzhou'),
  (17, 110, '2026-04-01 10:40:00', 'delivered', 'Chengdu'),
  (18, 110, '2026-08-08 21:30:00', 'pending',   'Chengdu'),
  (19, 111, '2026-03-03 09:15:00', 'delivered', 'Wuhan'),
  (20, 111, '2026-10-10 16:55:00', 'paid',      'Wuhan'),
  (21, 112, '2025-12-12 13:10:00', 'delivered', 'Nanjing'),
  (22, 113, '2026-01-15 10:25:00', 'delivered', 'Hangzhou'),
  (23, 114, '2026-02-20 15:35:00', 'delivered', 'Suzhou'),
  (24, 115, '2026-11-11 00:30:00', 'paid',      'Beijing'),
  (25, 116, '2026-11-11 09:45:00', 'delivered', 'Shanghai'),
  (26, 117, '2026-11-12 11:05:00', 'cancelled', 'Guangzhou'),
  (27, 118, '2026-12-01 08:20:00', 'pending',   'Nanjing'),
  (28, 119, '2026-12-03 19:40:00', 'paid',      'Nanjing'),
  (29, 120, '2026-12-05 10:50:00', 'delivered', 'Shanghai'),
  (30, 121, '2026-09-30 14:15:00', 'delivered', 'Hangzhou'),
  (31, 122, '2026-10-01 09:00:00', 'delivered', 'Suzhou'),
  (32, 123, '2026-10-02 11:30:00', 'delivered', 'Beijing'),
  (33, 124, '2026-10-03 16:45:00', 'delivered', 'Chengdu'),
  (34, 125, '2026-10-04 10:10:00', 'paid',      'Wuhan'),
  (35, 126, '2026-10-05 13:55:00', 'shipped',   'Nanjing'),
  (36, 127, '2026-10-06 15:20:00', 'delivered', 'Shanghai'),
  (37, 128, '2026-10-07 09:35:00', 'delivered', 'Hangzhou'),
  (38, 130, '2026-10-08 17:50:00', 'pending',   'Chengdu'),
  (39, 118, '2026-11-05 10:05:00', 'delivered', 'Nanjing'),
  (40, 119, '2026-11-06 12:40:00', 'delivered', 'Nanjing'),
  (41, 120, '2026-11-07 14:30:00', 'delivered', 'Shanghai'),
  (42, 121, '2026-11-08 16:10:00', 'delivered', 'Hangzhou'),
  (43, 122, '2026-11-09 18:25:00', 'delivered', 'Suzhou'),
  (44, 123, '2026-11-10 20:00:00', 'delivered', 'Beijing'),
  (45, 124, '2026-12-06 09:55:00', 'paid',      'Chengdu'),
  (46, 125, '2026-12-07 11:15:00', 'paid',      'Wuhan'),
  (47, 126, '2026-12-08 13:05:00', 'shipped',   'Nanjing'),
  (48, 127, '2026-12-09 15:40:00', 'delivered', 'Shanghai');

-- ----------------------------------------------------------------------------
-- Order items (60 lines). line_total is generated, so it is never inserted.
-- ----------------------------------------------------------------------------
INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct) VALUES
  (1,  201, 1,   99.00, 10.00),
  (1,  207, 2,   19.00,  0.00),
  (2,  202, 1,   59.00,  0.00),
  (2,  205, 1,   79.00,  5.00),
  (3,  201, 1,   99.00,  0.00),
  (3,  202, 1,   59.00,  0.00),
  (3,  203, 1,   45.00,  0.00),
  (4,  204, 1,   69.00,  0.00),
  (4,  205, 1,   79.00,  0.00),
  (4,  206, 1,   29.00,  0.00),
  (5,  201, 1,   99.00,  0.00),
  (5,  202, 1,   59.00,  0.00),
  (5,  203, 1,   45.00,  0.00),
  (5,  204, 1,   69.00,  0.00),
  (5,  205, 1,   79.00,  0.00),
  (6,  207, 1,   19.00,  0.00),
  (7,  101, 2,   25.00,  0.00),
  (7,  102, 1,   89.00,  0.00),
  (8,  103, 1,  299.00,  0.00),
  (9,  101, 1,   25.00,  0.00),
  (9,  201, 1,   99.00,  0.00),
  (10, 108, 1,  799.00,  0.00),
  (10, 202, 1,   59.00,  0.00),
  (11, 102, 1,   89.00,  0.00),
  (12, 305, 1,  129.00,  0.00),
  (13, 201, 1,   99.00,  0.00),
  (13, 207, 1,   19.00,  0.00),
  (14, 301, 1,   89.00,  0.00),
  (15, 106, 1, 1099.00,  0.00),
  (16, 108, 1,  799.00,  0.00),
  (17, 402, 1,   89.00,  0.00),
  (18, 404, 1,   25.00,  0.00),
  (19, 112, 1,   79.00,  0.00),
  (20, 307, 1,  199.00,  0.00),
  (21, 207, 1,   19.00,  0.00),
  (21, 208, 1,   22.00,  0.00),
  (22, 209, 1,   25.00,  0.00),
  (23, 403, 1,  119.00,  0.00),
  (24, 101, 1,   25.00,  0.00),
  (24, 104, 1,   45.00,  0.00),
  (24, 115, 1,   15.00,  0.00),
  (25, 108, 1,  799.00,  0.00),
  (25, 117, 1,   19.00,  0.00),
  (26, 109, 1,  599.00,  0.00),
  (27, 202, 1,   59.00,  0.00),
  (28, 204, 1,   69.00,  0.00),
  (29, 205, 1,   79.00,  0.00),
  (29, 206, 1,   29.00,  0.00),
  (30, 101, 1,   25.00,  0.00),
  (31, 102, 1,   89.00,  0.00),
  (32, 103, 1,  299.00,  0.00),
  (33, 104, 1,   45.00,  0.00),
  (34, 105, 1,   59.00,  0.00),
  (35, 113, 1,   35.00,  0.00),
  (36, 114, 1,  119.00,  0.00),
  (37, 115, 1,   15.00,  0.00),
  (38, 116, 1,   29.00,  0.00),
  (39, 201, 1,   99.00,  0.00),
  (40, 203, 1,   45.00,  0.00),
  (41, 401, 1,   29.00,  0.00),
  (42, 402, 1,   89.00,  0.00),
  (43, 403, 1,  119.00,  0.00),
  (44, 405, 1,  149.00,  0.00),
  (45, 306, 1,   35.00,  0.00),
  (46, 308, 2,   99.00,  0.00),
  (47, 309, 1,   45.00,  0.00),
  (48, 406, 3,   19.00,  0.00);

-- ----------------------------------------------------------------------------
-- Roll up order totals with a CTE + UPDATE (the Exp 9 Task 5 pattern).
-- This keeps the denormalised orders.total_amount consistent with order_items.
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
-- Payments: one captured payment for every order that reached payment stage,
-- plus a refunded payment for the returned order 14.
-- ----------------------------------------------------------------------------
INSERT INTO payments (order_id, method, amount, paid_at, status)
SELECT o.order_id,
       ELT(1 + o.order_id % 4, 'card', 'alipay', 'wechat', 'cod'),
       o.total_amount,
       o.order_date + INTERVAL 2 HOUR,
       IF(o.status = 'returned', 'refunded', 'captured')
FROM orders AS o
WHERE o.status IN ('paid', 'shipped', 'delivered', 'returned');

-- ----------------------------------------------------------------------------
-- Returns (composite FK to order_items)
-- ----------------------------------------------------------------------------
INSERT INTO returns (order_id, product_id, quantity, reason, requested_at, status) VALUES
  (14, 301, 1, 'damaged on arrival', '2026-09-19', 'refunded'),
  (16, 108, 1, 'changed mind',       '2026-06-28', 'approved'),
  (23, 403, 1, 'wrong size',         '2026-03-02', 'requested'),
  (32, 103, 1, 'damaged on arrival', '2026-10-12', 'approved'),
  (44, 405, 1, 'late delivery',      '2026-11-20', 'rejected');

-- ----------------------------------------------------------------------------
-- Reviews: only for delivered base orders. INSERT IGNORE respects
-- UNIQUE (customer_id, product_id).
-- ----------------------------------------------------------------------------
INSERT IGNORE INTO reviews (customer_id, product_id, rating, comment, review_date)
SELECT o.customer_id,
       oi.product_id,
       1 + (oi.order_id + oi.product_id) % 5,
       CASE WHEN (oi.order_id + oi.product_id) % 5 >= 3 THEN 'Satisfied with this purchase.'
            ELSE 'Not what I expected.' END,
       DATE(o.order_date + INTERVAL 7 DAY)
FROM order_items AS oi
JOIN orders AS o ON o.order_id = oi.order_id
WHERE o.status = 'delivered'
  AND oi.order_id <= 48;

-- ----------------------------------------------------------------------------
-- Inventory movements (illustrative, not a reconciled stock ledger):
--   * opening stock-in for the 6 Database books -> ref_order_id IS NULL
--   * one 'out' movement per base order line     -> ref_order_id = order_id
-- The NULL ref_order_id rows are what make the FULL OUTER JOIN demo genuine.
-- ----------------------------------------------------------------------------
INSERT INTO inventory_movements (product_id, movement_type, quantity, moved_at, ref_order_id, note)
SELECT p.product_id, 'in', 100, '2025-01-05 09:00:00', NULL, 'opening stock'
FROM products AS p
WHERE p.category_id = 8;

INSERT INTO inventory_movements (product_id, movement_type, quantity, moved_at, ref_order_id, note)
SELECT oi.product_id, 'out', oi.quantity, o.order_date, o.order_id, 'order dispatch'
FROM order_items AS oi
JOIN orders AS o ON o.order_id = oi.order_id
WHERE o.status IN ('paid', 'shipped', 'delivered', 'returned');

-- ----------------------------------------------------------------------------
-- Sanity summary (also a convenient screenshot for the report)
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
