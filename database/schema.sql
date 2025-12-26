-- ============================================================================
-- SQL PORTFOLIO PROJECT: E-Commerce Database Schema
-- Dataset: Brazilian E-Commerce Public Dataset by Olist (Kaggle)
-- Description: Normalized database schema demonstrating relational design
-- ============================================================================

-- ============================================================================
-- SECTION 1: DROP EXISTING TABLES (for clean rebuilds)
-- Drop in reverse dependency order to avoid foreign key conflicts
-- ============================================================================

DROP VIEW IF EXISTS v_order_complete;
DROP VIEW IF EXISTS v_seller_performance;
DROP VIEW IF EXISTS v_product_performance;
DROP VIEW IF EXISTS v_customer_lifetime_value;

DROP TABLE IF EXISTS order_reviews;
DROP TABLE IF EXISTS order_payments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS product_category_translation;
DROP TABLE IF EXISTS sellers;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS geolocation;

-- ============================================================================
-- SECTION 2: DIMENSION TABLES (Reference/Lookup tables - no FK dependencies)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Table: geolocation
-- Purpose: Geographic coordinates for Brazilian zip code prefixes
-- Business Use: Delivery distance calculations, regional analysis, logistics
-- Note: Multiple lat/lng entries can exist per zip code (city boundaries)
-- ----------------------------------------------------------------------------
CREATE TABLE geolocation (
    geolocation_zip_code_prefix INTEGER NOT NULL,
    geolocation_lat REAL NOT NULL,
    geolocation_lng REAL NOT NULL,
    geolocation_city TEXT NOT NULL,
    geolocation_state TEXT NOT NULL CHECK (LENGTH(geolocation_state) = 2)
);

-- Index for zip code lookups (not unique - multiple coords per zip)
CREATE INDEX idx_geo_zip ON geolocation(geolocation_zip_code_prefix);
CREATE INDEX idx_geo_state ON geolocation(geolocation_state);

-- ----------------------------------------------------------------------------
-- Table: product_category_translation
-- Purpose: Portuguese to English category name mapping
-- Business Use: International reporting, category analytics
-- ----------------------------------------------------------------------------
CREATE TABLE product_category_translation (
    product_category_name TEXT PRIMARY KEY,
    product_category_name_english TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- Table: customers
-- Purpose: Customer dimension with geographic information
-- Business Use: Customer segmentation, CLV analysis, geographic targeting
-- 
-- Key Insight: 
--   - customer_id: Unique per order session (can have multiple per person)
--   - customer_unique_id: Identifies the actual person (for repeat analysis)
-- ----------------------------------------------------------------------------
CREATE TABLE customers (
    customer_id TEXT PRIMARY KEY,
    customer_unique_id TEXT NOT NULL,
    customer_zip_code_prefix INTEGER NOT NULL,
    customer_city TEXT NOT NULL,
    customer_state TEXT NOT NULL CHECK (LENGTH(customer_state) = 2)
);

CREATE INDEX idx_cust_unique ON customers(customer_unique_id);
CREATE INDEX idx_cust_state ON customers(customer_state);
CREATE INDEX idx_cust_city ON customers(customer_city);
CREATE INDEX idx_cust_zip ON customers(customer_zip_code_prefix);

-- ----------------------------------------------------------------------------
-- Table: sellers
-- Purpose: Seller/merchant dimension
-- Business Use: Seller performance tracking, marketplace health, logistics
-- ----------------------------------------------------------------------------
CREATE TABLE sellers (
    seller_id TEXT PRIMARY KEY,
    seller_zip_code_prefix INTEGER NOT NULL,
    seller_city TEXT NOT NULL,
    seller_state TEXT NOT NULL CHECK (LENGTH(seller_state) = 2)
);

CREATE INDEX idx_seller_state ON sellers(seller_state);
CREATE INDEX idx_seller_city ON sellers(seller_city);

-- ----------------------------------------------------------------------------
-- Table: products
-- Purpose: Product catalog with physical attributes
-- Business Use: Category analysis, shipping cost drivers, inventory
-- 
-- Physical dimensions impact freight costs significantly in Brazil
-- ----------------------------------------------------------------------------
CREATE TABLE products (
    product_id TEXT PRIMARY KEY,
    product_category_name TEXT,
    product_name_lenght REAL,           -- Note: Original data has typo 'lenght'
    product_description_lenght REAL,
    product_photos_qty REAL,
    product_weight_g INTEGER,
    product_length_cm INTEGER,
    product_height_cm INTEGER,
    product_width_cm INTEGER
);

CREATE INDEX idx_prod_category ON products(product_category_name);

-- ============================================================================
-- SECTION 3: FACT TABLES (Transactional data with FK relationships)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Table: orders
-- Purpose: Central order fact table - the heart of the data model
-- Business Use: Order funnel analysis, fulfillment metrics, customer journey
-- 
-- Order Status Flow:
--   created → approved → invoiced → processing → shipped → delivered
--                                              ↘ canceled/unavailable
-- 
-- Key Timestamps:
--   - order_purchase_timestamp: When customer clicked "buy"
--   - order_approved_at: Payment confirmation
--   - order_delivered_carrier_date: Handed to shipping carrier
--   - order_delivered_customer_date: Actual delivery
--   - order_estimated_delivery_date: Promise to customer
-- ----------------------------------------------------------------------------
CREATE TABLE orders (
    order_id TEXT PRIMARY KEY,
    customer_id TEXT NOT NULL,
    order_status TEXT NOT NULL,
    order_purchase_timestamp DATETIME NOT NULL,
    order_approved_at DATETIME,
    order_delivered_carrier_date DATETIME,
    order_delivered_customer_date DATETIME,
    order_estimated_delivery_date DATETIME,
    
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(order_status);
CREATE INDEX idx_orders_purchase_ts ON orders(order_purchase_timestamp);
CREATE INDEX idx_orders_delivered ON orders(order_delivered_customer_date);

-- Composite index for common date-range + status queries
CREATE INDEX idx_orders_status_date ON orders(order_status, order_purchase_timestamp);

-- ----------------------------------------------------------------------------
-- Table: order_items
-- Purpose: Line-item details linking orders, products, and sellers
-- Business Use: Revenue attribution, seller performance, basket analysis
-- 
-- Important: Each item can have a different seller (marketplace model)
-- shipping_limit_date: Deadline for seller to ship to carrier
-- ----------------------------------------------------------------------------
CREATE TABLE order_items (
    order_id TEXT NOT NULL,
    order_item_id INTEGER NOT NULL,
    product_id TEXT NOT NULL,
    seller_id TEXT NOT NULL,
    shipping_limit_date DATETIME NOT NULL,
    price REAL NOT NULL CHECK (price >= 0),
    freight_value REAL NOT NULL CHECK (freight_value >= 0),
    
    PRIMARY KEY (order_id, order_item_id),
    FOREIGN KEY (order_id) REFERENCES orders(order_id),
    FOREIGN KEY (product_id) REFERENCES products(product_id),
    FOREIGN KEY (seller_id) REFERENCES sellers(seller_id)
);

CREATE INDEX idx_items_product ON order_items(product_id);
CREATE INDEX idx_items_seller ON order_items(seller_id);
CREATE INDEX idx_items_order ON order_items(order_id);

-- ----------------------------------------------------------------------------
-- Table: order_payments
-- Purpose: Payment transactions per order
-- Business Use: Payment method analysis, installment behavior, revenue
-- 
-- Note: Orders can have multiple payment records:
--   - Split payments (part card, part voucher)
--   - Multiple cards
--   payment_sequential tracks the order of payments
-- ----------------------------------------------------------------------------
CREATE TABLE order_payments (
    order_id TEXT NOT NULL,
    payment_sequential INTEGER NOT NULL,
    payment_type TEXT NOT NULL,
    payment_installments INTEGER NOT NULL DEFAULT 1 CHECK (payment_installments >= 0),
    payment_value REAL NOT NULL CHECK (payment_value >= 0),
    
    PRIMARY KEY (order_id, payment_sequential),
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

CREATE INDEX idx_pay_order ON order_payments(order_id);
CREATE INDEX idx_pay_type ON order_payments(payment_type);

-- ----------------------------------------------------------------------------
-- Table: order_reviews
-- Purpose: Customer satisfaction feedback
-- Business Use: NPS, seller quality, product quality, delivery experience
-- 
-- review_score: 1 (worst) to 5 (best)
-- review_creation_date: When customer received survey
-- review_answer_timestamp: When customer submitted review
-- ----------------------------------------------------------------------------
CREATE TABLE order_reviews (
    review_id TEXT PRIMARY KEY,
    order_id TEXT NOT NULL,
    review_score INTEGER NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title TEXT,
    review_comment_message TEXT,
    review_creation_date DATETIME NOT NULL,
    review_answer_timestamp DATETIME,
    
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

CREATE INDEX idx_review_order ON order_reviews(order_id);
CREATE INDEX idx_review_score ON order_reviews(review_score);
CREATE INDEX idx_review_date ON order_reviews(review_creation_date);

-- ============================================================================
-- SECTION 4: ANALYTICAL VIEWS
-- Pre-built denormalized views for common analytics patterns
-- ============================================================================

-- ----------------------------------------------------------------------------
-- View: v_order_complete
-- Purpose: Fully denormalized order view for quick analysis
-- Joins all key tables and pre-calculates common metrics
-- ----------------------------------------------------------------------------
CREATE VIEW v_order_complete AS
SELECT 
    o.order_id,
    o.customer_id,
    c.customer_unique_id,
    c.customer_city,
    c.customer_state,
    o.order_status,
    o.order_purchase_timestamp,
    o.order_approved_at,
    o.order_delivered_carrier_date,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    -- Delivery metrics (in days)
    ROUND(JULIANDAY(o.order_delivered_customer_date) - 
          JULIANDAY(o.order_purchase_timestamp), 1) AS delivery_days,
    ROUND(JULIANDAY(o.order_estimated_delivery_date) - 
          JULIANDAY(o.order_purchase_timestamp), 1) AS estimated_days,
    ROUND(JULIANDAY(o.order_delivered_customer_date) - 
          JULIANDAY(o.order_estimated_delivery_date), 1) AS delivery_delta_days,
    -- Order value from items
    items.item_count,
    items.total_price,
    items.total_freight,
    ROUND(items.total_price + items.total_freight, 2) AS total_order_value,
    -- Review
    r.review_score
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
LEFT JOIN (
    SELECT 
        order_id,
        COUNT(*) AS item_count,
        SUM(price) AS total_price,
        SUM(freight_value) AS total_freight
    FROM order_items
    GROUP BY order_id
) items ON o.order_id = items.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id;

-- ----------------------------------------------------------------------------
-- View: v_seller_performance  
-- Purpose: Aggregated seller metrics for performance dashboards
-- ----------------------------------------------------------------------------
CREATE VIEW v_seller_performance AS
SELECT 
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    COUNT(oi.order_item_id) AS total_items_sold,
    ROUND(SUM(oi.price), 2) AS total_revenue,
    ROUND(AVG(oi.price), 2) AS avg_item_price,
    ROUND(AVG(r.review_score), 2) AS avg_review_score,
    COUNT(DISTINCT CASE WHEN r.review_score <= 2 THEN r.review_id END) AS negative_reviews,
    COUNT(DISTINCT CASE WHEN r.review_score >= 4 THEN r.review_id END) AS positive_reviews
FROM sellers s
LEFT JOIN order_items oi ON s.seller_id = oi.seller_id
LEFT JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY s.seller_id, s.seller_city, s.seller_state;

-- ----------------------------------------------------------------------------
-- View: v_product_performance
-- Purpose: Product-level analytics with English category names
-- ----------------------------------------------------------------------------
CREATE VIEW v_product_performance AS
SELECT 
    p.product_id,
    p.product_category_name,
    COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category_english,
    p.product_weight_g,
    p.product_length_cm * p.product_height_cm * p.product_width_cm AS volume_cm3,
    COUNT(DISTINCT oi.order_id) AS times_ordered,
    SUM(oi.price) AS total_revenue,
    AVG(oi.price) AS avg_selling_price,
    AVG(r.review_score) AS avg_review
FROM products p
LEFT JOIN product_category_translation t 
    ON p.product_category_name = t.product_category_name
LEFT JOIN order_items oi ON p.product_id = oi.product_id
LEFT JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY p.product_id;

-- ============================================================================
-- END OF SCHEMA
-- ============================================================================
