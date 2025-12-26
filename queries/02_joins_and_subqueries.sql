-- ============================================================================
-- SQL PORTFOLIO PROJECT: JOINs and Subqueries
-- Skill Level: Intermediate
-- Demonstrates: INNER/LEFT/SELF JOINs, correlated subqueries, EXISTS, IN
-- ============================================================================

-- ============================================================================
-- QUERY 1: Complete Order Details with All Related Data
-- Business Question: Get full order context for analysis
-- Skills: Multiple JOINs across fact and dimension tables
-- ============================================================================

/*
 * This query creates a denormalized view of orders by joining:
 * - Customer demographics
 * - Order items and products
 * - Payment information
 * - Review scores
 * 
 * Useful for creating analysis-ready datasets.
 */
SELECT 
    o.order_id,
    o.order_status,
    o.order_purchase_timestamp,
    c.customer_city,
    c.customer_state,
    p.product_category_name,
    oi.price,
    oi.freight_value,
    pay.payment_type,
    pay.payment_installments,
    r.review_score
FROM orders o
INNER JOIN customers c ON o.customer_id = c.customer_id
INNER JOIN order_items oi ON o.order_id = oi.order_id
INNER JOIN products p ON oi.product_id = p.product_id
LEFT JOIN order_payments pay ON o.order_id = pay.order_id AND pay.payment_sequential = 1
LEFT JOIN order_reviews r ON o.order_id = r.order_id
LIMIT 100;


-- ============================================================================
-- QUERY 2: Sellers with Above-Average Revenue
-- Business Question: Who are our top-performing sellers?
-- Skills: Subquery in WHERE clause, aggregation comparison
-- ============================================================================

/*
 * Identifying high performers helps with:
 * - Seller recognition programs
 * - Understanding success patterns
 * - Prioritizing seller support resources
 */
SELECT 
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS orders_fulfilled,
    ROUND(SUM(oi.price), 2) AS total_revenue
FROM sellers s
JOIN order_items oi ON s.seller_id = oi.seller_id
GROUP BY s.seller_id, s.seller_city, s.seller_state
HAVING SUM(oi.price) > (
    SELECT AVG(seller_revenue)
    FROM (
        SELECT SUM(price) AS seller_revenue
        FROM order_items
        GROUP BY seller_id
    )
)
ORDER BY total_revenue DESC;


-- ============================================================================
-- QUERY 3: Customers Who Never Left a Review
-- Business Question: How many customers don't engage with reviews?
-- Skills: LEFT JOIN with NULL check (anti-join pattern)
-- ============================================================================

/*
 * Understanding review engagement helps:
 * - Improve review collection strategies
 * - Identify potential friction points
 * - Target review request campaigns
 */
SELECT 
    c.customer_state,
    COUNT(DISTINCT o.order_id) AS orders_without_reviews
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
WHERE r.review_id IS NULL
  AND o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY orders_without_reviews DESC;


-- ============================================================================
-- QUERY 4: Products Ordered Together (Basic Basket Analysis)
-- Business Question: What products are frequently bought together?
-- Skills: Self-join on order_items, DISTINCT
-- ============================================================================

/*
 * Market basket analysis enables:
 * - Product recommendations ("Customers also bought")
 * - Bundle pricing strategies
 * - Cross-sell opportunities
 * 
 * Note: Limited to orders with multiple items
 */
SELECT 
    p1.product_category_name AS category_1,
    p2.product_category_name AS category_2,
    COUNT(*) AS times_bought_together
FROM order_items oi1
JOIN order_items oi2 ON oi1.order_id = oi2.order_id 
    AND oi1.product_id < oi2.product_id  -- Avoid duplicates and self-pairs
JOIN products p1 ON oi1.product_id = p1.product_id
JOIN products p2 ON oi2.product_id = p2.product_id
WHERE p1.product_category_name IS NOT NULL 
  AND p2.product_category_name IS NOT NULL
GROUP BY category_1, category_2
HAVING COUNT(*) >= 3
ORDER BY times_bought_together DESC
LIMIT 20;


-- ============================================================================
-- QUERY 5: Orders with Delivery Performance vs Estimate
-- Business Question: How often do we meet delivery promises?
-- Skills: Date calculations, CASE statements, JOINs
-- ============================================================================

/*
 * Delivery performance directly impacts:
 * - Customer satisfaction and reviews
 * - Repeat purchase likelihood
 * - Marketplace reputation
 * 
 * Negative delta = early delivery (good)
 * Positive delta = late delivery (bad)
 */
SELECT 
    c.customer_state,
    COUNT(*) AS delivered_orders,
    ROUND(AVG(
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_estimated_delivery_date)
    ), 1) AS avg_delta_days,
    SUM(CASE 
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date 
        THEN 1 ELSE 0 
    END) AS on_time_count,
    ROUND(SUM(CASE 
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date 
        THEN 1 ELSE 0 
    END) * 100.0 / COUNT(*), 1) AS on_time_pct
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND o.order_estimated_delivery_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 10
ORDER BY on_time_pct DESC;


-- ============================================================================
-- QUERY 6: Seller Performance with Review Correlation
-- Business Question: Does seller location affect customer satisfaction?
-- Skills: Multiple aggregations, JOINs across tables
-- ============================================================================

/*
 * Analyzing seller performance by location reveals:
 * - Regional quality differences
 * - Shipping distance impact on satisfaction
 * - Need for seller training programs
 */
SELECT 
    s.seller_state,
    COUNT(DISTINCT s.seller_id) AS seller_count,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    ROUND(AVG(r.review_score), 2) AS avg_review_score,
    ROUND(SUM(oi.price), 2) AS total_revenue,
    ROUND(SUM(oi.price) / COUNT(DISTINCT s.seller_id), 2) AS revenue_per_seller
FROM sellers s
JOIN order_items oi ON s.seller_id = oi.seller_id
JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY s.seller_state
HAVING COUNT(DISTINCT oi.order_id) >= 10
ORDER BY avg_review_score DESC;


-- ============================================================================
-- QUERY 7: Products Never Ordered (Inventory Dead Stock)
-- Business Question: Which products have never sold?
-- Skills: LEFT JOIN anti-pattern, NOT EXISTS alternative
-- ============================================================================

/*
 * Identifying unsold products helps with:
 * - Inventory cleanup decisions
 * - Understanding listing quality issues
 * - Seller performance evaluation
 */
-- Method 1: LEFT JOIN with NULL check
SELECT 
    p.product_id,
    p.product_category_name,
    t.product_category_name_english
FROM products p
LEFT JOIN product_category_translation t 
    ON p.product_category_name = t.product_category_name
LEFT JOIN order_items oi ON p.product_id = oi.product_id
WHERE oi.product_id IS NULL;

-- Method 2: NOT EXISTS (often more efficient)
-- SELECT 
--     p.product_id,
--     p.product_category_name
-- FROM products p
-- WHERE NOT EXISTS (
--     SELECT 1 FROM order_items oi WHERE oi.product_id = p.product_id
-- );


-- ============================================================================
-- QUERY 8: Customer State to Seller State Shipping Patterns
-- Business Question: What are the most common shipping routes?
-- Skills: Three-table JOIN, geographic analysis
-- ============================================================================

/*
 * Shipping route analysis helps:
 * - Optimize logistics partnerships
 * - Plan fulfillment center locations
 * - Understand regional commerce flows
 */
SELECT 
    s.seller_state AS from_state,
    c.customer_state AS to_state,
    COUNT(*) AS shipments,
    ROUND(AVG(oi.freight_value), 2) AS avg_freight,
    CASE 
        WHEN s.seller_state = c.customer_state THEN 'Intra-state'
        ELSE 'Inter-state'
    END AS route_type
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
JOIN sellers s ON oi.seller_id = s.seller_id
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY s.seller_state, c.customer_state
HAVING COUNT(*) >= 5
ORDER BY shipments DESC
LIMIT 20;


-- ============================================================================
-- QUERY 9: Payment Installments by Product Category
-- Business Question: Which categories have highest installment usage?
-- Skills: Multiple JOINs, conditional aggregation
-- ============================================================================

/*
 * Installment behavior analysis reveals:
 * - Categories where financing drives sales
 * - Price sensitivity indicators
 * - Opportunity for promotional financing
 */
SELECT 
    COALESCE(t.product_category_name_english, p.product_category_name, 'Unknown') AS category,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(AVG(oi.price), 2) AS avg_price,
    ROUND(AVG(pay.payment_installments), 1) AS avg_installments,
    ROUND(SUM(CASE WHEN pay.payment_installments > 1 THEN 1 ELSE 0 END) * 100.0 
          / COUNT(*), 1) AS pct_using_installments
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
JOIN order_payments pay ON o.order_id = pay.order_id AND pay.payment_sequential = 1
WHERE pay.payment_type = 'credit_card'
GROUP BY category
HAVING COUNT(DISTINCT o.order_id) >= 5
ORDER BY avg_installments DESC
LIMIT 15;


-- ============================================================================
-- QUERY 10: Correlated Subquery - Orders Above Category Average
-- Business Question: Find orders that are above average for their category
-- Skills: Correlated subquery, comparing to dynamic averages
-- ============================================================================

/*
 * Identifying above-average orders by category helps:
 * - Understand high-value customer behavior
 * - Set category-specific thresholds
 * - Target premium customers appropriately
 */
SELECT 
    o.order_id,
    p.product_category_name,
    oi.price,
    (
        SELECT ROUND(AVG(oi2.price), 2)
        FROM order_items oi2
        JOIN products p2 ON oi2.product_id = p2.product_id
        WHERE p2.product_category_name = p.product_category_name
    ) AS category_avg_price
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
WHERE oi.price > (
    SELECT AVG(oi2.price)
    FROM order_items oi2
    JOIN products p2 ON oi2.product_id = p2.product_id
    WHERE p2.product_category_name = p.product_category_name
)
AND p.product_category_name IS NOT NULL
ORDER BY p.product_category_name, oi.price DESC
LIMIT 50;


-- ============================================================================
-- END OF JOINS AND SUBQUERIES
-- ============================================================================
