-- ============================================================================
-- SQL PORTFOLIO PROJECT: Aggregations and Grouping
-- Skill Level: Intermediate-Advanced
-- Demonstrates: GROUP BY, HAVING, ROLLUP/CUBE concepts, complex aggregations
-- ============================================================================

-- ============================================================================
-- QUERY 1: Monthly Revenue Trend Analysis
-- Business Question: How has revenue grown over time?
-- Skills: Date extraction, time-series aggregation
-- ============================================================================

/*
 * Revenue trends reveal:
 * - Seasonal patterns (Black Friday, Christmas)
 * - Growth trajectory
 * - Impact of marketing campaigns
 * 
 * Note: Brazilian Black Friday is in November
 */
SELECT 
    strftime('%Y-%m', order_purchase_timestamp) AS year_month,
    COUNT(DISTINCT o.order_id) AS orders,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    ROUND(SUM(oi.price), 2) AS product_revenue,
    ROUND(SUM(oi.freight_value), 2) AS freight_revenue,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS total_revenue,
    ROUND(AVG(oi.price + oi.freight_value), 2) AS avg_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY year_month
ORDER BY year_month;


-- ============================================================================
-- QUERY 2: Category Performance Dashboard
-- Business Question: How do product categories compare on key metrics?
-- Skills: Multiple metrics aggregation, COALESCE
-- ============================================================================

/*
 * Category dashboard for merchandising decisions:
 * - Identify winning categories
 * - Spot underperformers
 * - Balance assortment strategy
 */
SELECT 
    COALESCE(t.product_category_name_english, p.product_category_name, 'Unknown') AS category,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    COUNT(DISTINCT oi.seller_id) AS active_sellers,
    COUNT(DISTINCT oi.product_id) AS products_sold,
    ROUND(SUM(oi.price), 2) AS total_revenue,
    ROUND(AVG(oi.price), 2) AS avg_item_price,
    ROUND(AVG(r.review_score), 2) AS avg_rating,
    ROUND(SUM(CASE WHEN r.review_score >= 4 THEN 1 ELSE 0 END) * 100.0 
          / NULLIF(COUNT(r.review_id), 0), 1) AS positive_review_pct
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
GROUP BY category
HAVING COUNT(DISTINCT oi.order_id) >= 10
ORDER BY total_revenue DESC;


-- ============================================================================
-- QUERY 3: Customer Lifetime Value (CLV) Segments
-- Business Question: How do we segment customers by value?
-- Skills: Nested aggregation, CASE for segmentation
-- ============================================================================

/*
 * CLV segmentation enables:
 * - Tiered loyalty programs
 * - Targeted marketing spend
 * - Customer retention prioritization
 * 
 * Using customer_unique_id to track across sessions
 */
WITH customer_metrics AS (
    SELECT 
        c.customer_unique_id,
        c.customer_state,
        COUNT(DISTINCT o.order_id) AS total_orders,
        ROUND(SUM(oi.price + oi.freight_value), 2) AS lifetime_value,
        MIN(o.order_purchase_timestamp) AS first_order,
        MAX(o.order_purchase_timestamp) AS last_order,
        ROUND(AVG(r.review_score), 2) AS avg_review_given
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id, c.customer_state
)
SELECT 
    CASE 
        WHEN lifetime_value >= 500 THEN 'Platinum (500+)'
        WHEN lifetime_value >= 200 THEN 'Gold (200-499)'
        WHEN lifetime_value >= 100 THEN 'Silver (100-199)'
        ELSE 'Bronze (<100)'
    END AS value_segment,
    COUNT(*) AS customer_count,
    ROUND(AVG(total_orders), 1) AS avg_orders,
    ROUND(AVG(lifetime_value), 2) AS avg_clv,
    ROUND(SUM(lifetime_value), 2) AS segment_total_value,
    ROUND(AVG(avg_review_given), 2) AS avg_satisfaction
FROM customer_metrics
GROUP BY value_segment
ORDER BY avg_clv DESC;


-- ============================================================================
-- QUERY 4: Seller Tier Analysis
-- Business Question: How should we tier our sellers?
-- Skills: Percentile approximation, performance binning
-- ============================================================================

/*
 * Seller tiering helps with:
 * - Commission structure design
 * - Seller development programs
 * - Quality control prioritization
 */
WITH seller_stats AS (
    SELECT 
        s.seller_id,
        s.seller_state,
        COUNT(DISTINCT oi.order_id) AS orders,
        ROUND(SUM(oi.price), 2) AS revenue,
        ROUND(AVG(r.review_score), 2) AS avg_rating
    FROM sellers s
    JOIN order_items oi ON s.seller_id = oi.seller_id
    JOIN orders o ON oi.order_id = o.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY s.seller_id, s.seller_state
)
SELECT 
    CASE 
        WHEN revenue >= (SELECT AVG(revenue) * 2 FROM seller_stats) 
             AND avg_rating >= 4.0 THEN 'Elite'
        WHEN revenue >= (SELECT AVG(revenue) FROM seller_stats) THEN 'High Volume'
        WHEN avg_rating >= 4.5 THEN 'High Quality'
        ELSE 'Standard'
    END AS seller_tier,
    COUNT(*) AS seller_count,
    ROUND(AVG(orders), 1) AS avg_orders,
    ROUND(AVG(revenue), 2) AS avg_revenue,
    ROUND(AVG(avg_rating), 2) AS avg_rating
FROM seller_stats
GROUP BY seller_tier
ORDER BY avg_revenue DESC;


-- ============================================================================
-- QUERY 5: Time-to-Delivery Analysis by Region
-- Business Question: How does delivery time vary by destination?
-- Skills: Date arithmetic, CASE grouping, percentile concepts
-- ============================================================================

/*
 * Delivery SLA analysis by region:
 * - Set realistic customer expectations
 * - Identify logistics bottlenecks
 * - Plan regional improvements
 */
SELECT 
    c.customer_state,
    COUNT(*) AS deliveries,
    ROUND(AVG(
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_purchase_timestamp)
    ), 1) AS avg_delivery_days,
    ROUND(MIN(
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_purchase_timestamp)
    ), 1) AS min_delivery_days,
    ROUND(MAX(
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_purchase_timestamp)
    ), 1) AS max_delivery_days,
    -- Delivery time buckets
    SUM(CASE WHEN JULIANDAY(o.order_delivered_customer_date) - 
                  JULIANDAY(o.order_purchase_timestamp) <= 7 
        THEN 1 ELSE 0 END) AS within_1_week,
    SUM(CASE WHEN JULIANDAY(o.order_delivered_customer_date) - 
                  JULIANDAY(o.order_purchase_timestamp) BETWEEN 8 AND 14 
        THEN 1 ELSE 0 END) AS within_2_weeks,
    SUM(CASE WHEN JULIANDAY(o.order_delivered_customer_date) - 
                  JULIANDAY(o.order_purchase_timestamp) > 14 
        THEN 1 ELSE 0 END) AS over_2_weeks
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 10
ORDER BY avg_delivery_days;


-- ============================================================================
-- QUERY 6: Payment Behavior Analysis
-- Business Question: How do payment patterns vary by order value?
-- Skills: Value binning, conditional aggregation
-- ============================================================================

/*
 * Payment behavior insights:
 * - Financing need for high-value items
 * - Payment method preferences
 * - Optimize checkout experience
 */
WITH order_values AS (
    SELECT 
        o.order_id,
        SUM(oi.price + oi.freight_value) AS order_total
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY o.order_id
)
SELECT 
    CASE 
        WHEN ov.order_total < 50 THEN '1. Under R$50'
        WHEN ov.order_total < 100 THEN '2. R$50-99'
        WHEN ov.order_total < 200 THEN '3. R$100-199'
        WHEN ov.order_total < 500 THEN '4. R$200-499'
        ELSE '5. R$500+'
    END AS order_value_range,
    COUNT(DISTINCT ov.order_id) AS orders,
    ROUND(AVG(ov.order_total), 2) AS avg_order_value,
    -- Payment method distribution
    ROUND(SUM(CASE WHEN p.payment_type = 'credit_card' THEN 1 ELSE 0 END) * 100.0 
          / COUNT(*), 1) AS credit_card_pct,
    ROUND(SUM(CASE WHEN p.payment_type = 'boleto' THEN 1 ELSE 0 END) * 100.0 
          / COUNT(*), 1) AS boleto_pct,
    ROUND(AVG(CASE WHEN p.payment_type = 'credit_card' 
              THEN p.payment_installments ELSE NULL END), 1) AS avg_cc_installments
FROM order_values ov
JOIN order_payments p ON ov.order_id = p.order_id AND p.payment_sequential = 1
GROUP BY order_value_range
ORDER BY order_value_range;


-- ============================================================================
-- QUERY 7: Review Response Time Impact
-- Business Question: Does review timing correlate with score?
-- Skills: Date calculations, correlation analysis
-- ============================================================================

/*
 * Review timing analysis:
 * - Optimal time to request reviews
 * - Correlation between wait time and satisfaction
 * - Survey strategy optimization
 */
SELECT 
    CASE 
        WHEN JULIANDAY(r.review_answer_timestamp) - 
             JULIANDAY(r.review_creation_date) <= 1 THEN '1. Same/Next day'
        WHEN JULIANDAY(r.review_answer_timestamp) - 
             JULIANDAY(r.review_creation_date) <= 3 THEN '2. Within 3 days'
        WHEN JULIANDAY(r.review_answer_timestamp) - 
             JULIANDAY(r.review_creation_date) <= 7 THEN '3. Within 1 week'
        ELSE '4. Over 1 week'
    END AS response_time_bucket,
    COUNT(*) AS review_count,
    ROUND(AVG(r.review_score), 2) AS avg_score,
    SUM(CASE WHEN r.review_score = 5 THEN 1 ELSE 0 END) AS five_star_count,
    SUM(CASE WHEN r.review_score <= 2 THEN 1 ELSE 0 END) AS negative_count,
    ROUND(SUM(CASE WHEN r.review_comment_message IS NOT NULL 
              AND r.review_comment_message != '' THEN 1 ELSE 0 END) * 100.0 
          / COUNT(*), 1) AS pct_with_comment
FROM order_reviews r
WHERE r.review_answer_timestamp IS NOT NULL
GROUP BY response_time_bucket
ORDER BY response_time_bucket;


-- ============================================================================
-- QUERY 8: Product Weight Impact on Freight
-- Business Question: How does product size affect shipping costs?
-- Skills: Binning continuous variables, correlation exploration
-- ============================================================================

/*
 * Weight-to-freight analysis:
 * - Validate freight pricing models
 * - Identify optimization opportunities
 * - Set seller shipping guidelines
 */
SELECT 
    CASE 
        WHEN p.product_weight_g < 500 THEN '1. Light (<500g)'
        WHEN p.product_weight_g < 1000 THEN '2. Medium (500g-1kg)'
        WHEN p.product_weight_g < 5000 THEN '3. Heavy (1-5kg)'
        WHEN p.product_weight_g < 10000 THEN '4. Very Heavy (5-10kg)'
        ELSE '5. Oversized (10kg+)'
    END AS weight_category,
    COUNT(*) AS items_shipped,
    ROUND(AVG(oi.freight_value), 2) AS avg_freight,
    ROUND(AVG(oi.price), 2) AS avg_price,
    ROUND(AVG(oi.freight_value / NULLIF(oi.price, 0) * 100), 1) AS freight_pct_of_price,
    ROUND(AVG(r.review_score), 2) AS avg_review
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
WHERE p.product_weight_g IS NOT NULL AND p.product_weight_g > 0
GROUP BY weight_category
ORDER BY weight_category;


-- ============================================================================
-- QUERY 9: Hourly Order Distribution
-- Business Question: When do customers shop during the day?
-- Skills: Time extraction, distribution analysis
-- ============================================================================

/*
 * Hourly patterns help with:
 * - Customer service staffing
 * - Flash sale timing
 * - Server capacity planning
 */
SELECT 
    CAST(strftime('%H', order_purchase_timestamp) AS INTEGER) AS hour_of_day,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM orders), 2) AS pct_of_total,
    CASE 
        WHEN CAST(strftime('%H', order_purchase_timestamp) AS INTEGER) BETWEEN 6 AND 11 
            THEN 'Morning'
        WHEN CAST(strftime('%H', order_purchase_timestamp) AS INTEGER) BETWEEN 12 AND 17 
            THEN 'Afternoon'
        WHEN CAST(strftime('%H', order_purchase_timestamp) AS INTEGER) BETWEEN 18 AND 22 
            THEN 'Evening'
        ELSE 'Night'
    END AS time_period
FROM orders
GROUP BY hour_of_day
ORDER BY hour_of_day;


-- ============================================================================
-- QUERY 10: Multi-Item Order Analysis
-- Business Question: How do multi-item orders differ from single-item?
-- Skills: HAVING for filtering aggregates, comparative analysis
-- ============================================================================

/*
 * Multi-item order analysis:
 * - Basket building opportunities
 * - Cross-sell effectiveness
 * - Order consolidation benefits
 */
WITH order_item_counts AS (
    SELECT 
        order_id,
        COUNT(*) AS item_count,
        SUM(price) AS total_price,
        SUM(freight_value) AS total_freight
    FROM order_items
    GROUP BY order_id
)
SELECT 
    CASE 
        WHEN item_count = 1 THEN '1 item'
        WHEN item_count = 2 THEN '2 items'
        WHEN item_count = 3 THEN '3 items'
        ELSE '4+ items'
    END AS basket_size,
    COUNT(*) AS order_count,
    ROUND(AVG(total_price), 2) AS avg_product_value,
    ROUND(AVG(total_freight), 2) AS avg_freight,
    ROUND(AVG(total_freight / NULLIF(total_price, 0) * 100), 1) AS freight_pct,
    ROUND(AVG(r.review_score), 2) AS avg_review
FROM order_item_counts oic
JOIN orders o ON oic.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY basket_size
ORDER BY basket_size;


-- ============================================================================
-- END OF AGGREGATIONS AND GROUPING
-- ============================================================================
