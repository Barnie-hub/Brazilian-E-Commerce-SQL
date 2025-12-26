-- ============================================================================
-- SQL PORTFOLIO PROJECT: Basic SELECT Queries
-- Skill Level: Beginner
-- Demonstrates: SELECT, WHERE, ORDER BY, LIMIT, basic aggregations
-- ============================================================================

-- ============================================================================
-- QUERY 1: Order Status Distribution
-- Business Question: What is the breakdown of orders by status?
-- Skills: COUNT, GROUP BY, ORDER BY
-- ============================================================================

/*
 * This query provides a high-level view of order fulfillment health.
 * A healthy marketplace should have most orders in 'delivered' status.
 * High 'canceled' or 'unavailable' rates indicate operational issues.
 */
SELECT 
    order_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM orders), 2) AS percentage
FROM orders
GROUP BY order_status
ORDER BY order_count DESC;


-- ============================================================================
-- QUERY 2: Top 10 Cities by Customer Count
-- Business Question: Where are our customers concentrated?
-- Skills: COUNT DISTINCT, GROUP BY, ORDER BY, LIMIT
-- ============================================================================

/*
 * Geographic customer distribution helps with:
 * - Warehouse placement decisions
 * - Marketing spend allocation
 * - Delivery partnership prioritization
 * São Paulo typically dominates Brazilian e-commerce.
 */
SELECT 
    customer_city,
    customer_state,
    COUNT(DISTINCT customer_unique_id) AS unique_customers
FROM customers
GROUP BY customer_city, customer_state
ORDER BY unique_customers DESC
LIMIT 10;


-- ============================================================================
-- QUERY 3: Payment Method Popularity
-- Business Question: How do customers prefer to pay?
-- Skills: Aggregations, ROUND, percentage calculation
-- ============================================================================

/*
 * Payment behavior in Brazil is unique:
 * - Credit cards dominate but with high installment usage
 * - "Boleto" is a popular cash-based payment slip
 * - Understanding payment mix helps with cash flow forecasting
 */
SELECT 
    payment_type,
    COUNT(*) AS transaction_count,
    ROUND(SUM(payment_value), 2) AS total_value,
    ROUND(AVG(payment_value), 2) AS avg_transaction_value,
    ROUND(AVG(payment_installments), 1) AS avg_installments
FROM order_payments
GROUP BY payment_type
ORDER BY total_value DESC;


-- ============================================================================
-- QUERY 4: Product Categories by Item Count
-- Business Question: What product categories have the most items?
-- Skills: JOIN, GROUP BY, COALESCE for null handling
-- ============================================================================

/*
 * Category analysis reveals:
 * - Which categories to prioritize for inventory
 * - Where to focus seller recruitment
 * - Potential gaps in product assortment
 */
SELECT 
    COALESCE(t.product_category_name_english, p.product_category_name, 'Unknown') AS category,
    COUNT(*) AS product_count
FROM products p
LEFT JOIN product_category_translation t 
    ON p.product_category_name = t.product_category_name
GROUP BY category
ORDER BY product_count DESC
LIMIT 15;


-- ============================================================================
-- QUERY 5: Review Score Distribution
-- Business Question: How satisfied are our customers overall?
-- Skills: COUNT, GROUP BY, percentage calculation
-- ============================================================================

/*
 * Review distribution is a key health metric:
 * - Score of 5: Promoters (likely to recommend)
 * - Score of 4: Satisfied
 * - Score of 3: Neutral
 * - Score 1-2: Detractors (risk of churn)
 * 
 * NPS approximation: % of 5s minus % of 1-2s
 */
SELECT 
    review_score,
    COUNT(*) AS review_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM order_reviews), 2) AS percentage,
    CASE 
        WHEN review_score >= 4 THEN 'Positive'
        WHEN review_score = 3 THEN 'Neutral'
        ELSE 'Negative'
    END AS sentiment
FROM order_reviews
GROUP BY review_score
ORDER BY review_score DESC;


-- ============================================================================
-- QUERY 6: Average Order Value by State
-- Business Question: Which states have the highest average order values?
-- Skills: Multiple JOINs, aggregation, filtering
-- ============================================================================

/*
 * Regional purchasing power analysis:
 * - Helps set pricing strategies by region
 * - Identifies high-value customer segments
 * - Informs shipping/pricing policies
 */
SELECT 
    c.customer_state,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS total_revenue,
    ROUND(AVG(oi.price + oi.freight_value), 2) AS avg_order_value
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
HAVING COUNT(DISTINCT o.order_id) >= 5  -- Minimum sample size
ORDER BY avg_order_value DESC;


-- ============================================================================
-- QUERY 7: Orders by Day of Week
-- Business Question: When do customers shop most?
-- Skills: Date functions, CASE for day names
-- ============================================================================

/*
 * Shopping pattern analysis helps with:
 * - Customer service staffing
 * - Marketing campaign timing
 * - Server capacity planning
 */
SELECT 
    CASE CAST(strftime('%w', order_purchase_timestamp) AS INTEGER)
        WHEN 0 THEN 'Sunday'
        WHEN 1 THEN 'Monday'
        WHEN 2 THEN 'Tuesday'
        WHEN 3 THEN 'Wednesday'
        WHEN 4 THEN 'Thursday'
        WHEN 5 THEN 'Friday'
        WHEN 6 THEN 'Saturday'
    END AS day_of_week,
    CAST(strftime('%w', order_purchase_timestamp) AS INTEGER) AS day_num,
    COUNT(*) AS order_count
FROM orders
GROUP BY day_num
ORDER BY day_num;


-- ============================================================================
-- QUERY 8: Freight Cost Analysis by State
-- Business Question: What are the shipping costs across regions?
-- Skills: Aggregations, percentage calculation
-- ============================================================================

/*
 * Freight analysis reveals:
 * - Logistics cost structure
 * - Potential for free shipping thresholds
 * - Regional pricing adjustments needed
 */
SELECT 
    c.customer_state,
    COUNT(*) AS shipments,
    ROUND(AVG(oi.freight_value), 2) AS avg_freight,
    ROUND(MIN(oi.freight_value), 2) AS min_freight,
    ROUND(MAX(oi.freight_value), 2) AS max_freight,
    ROUND(AVG(oi.freight_value / (oi.price + 0.01) * 100), 2) AS freight_pct_of_price
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_state
ORDER BY avg_freight DESC;


-- ============================================================================
-- QUERY 9: Seller Geographic Distribution
-- Business Question: Where are our sellers located?
-- Skills: COUNT, GROUP BY, geographical analysis
-- ============================================================================

/*
 * Seller geography impacts:
 * - Delivery times to customers
 * - Shipping costs
 * - Product availability by region
 * 
 * Concentrated seller base may indicate need for recruitment in other regions.
 */
SELECT 
    seller_state,
    seller_city,
    COUNT(*) AS seller_count
FROM sellers
GROUP BY seller_state, seller_city
ORDER BY seller_count DESC
LIMIT 15;


-- ============================================================================
-- QUERY 10: Products with Missing Information
-- Business Question: How complete is our product data?
-- Skills: NULL checking, data quality analysis
-- ============================================================================

/*
 * Data quality directly impacts:
 * - Search and filtering accuracy
 * - Shipping cost calculations
 * - Customer decision making
 * 
 * Products with missing dimensions may have incorrect freight estimates.
 */
SELECT 
    'Missing category' AS issue,
    COUNT(*) AS count
FROM products 
WHERE product_category_name IS NULL OR product_category_name = ''
UNION ALL
SELECT 
    'Missing weight',
    COUNT(*)
FROM products 
WHERE product_weight_g IS NULL OR product_weight_g = 0
UNION ALL
SELECT 
    'Missing dimensions',
    COUNT(*)
FROM products 
WHERE product_length_cm IS NULL 
   OR product_height_cm IS NULL 
   OR product_width_cm IS NULL
UNION ALL
SELECT 
    'No photos',
    COUNT(*)
FROM products 
WHERE product_photos_qty IS NULL OR product_photos_qty = 0;


-- ============================================================================
-- END OF BASIC QUERIES
-- ============================================================================
