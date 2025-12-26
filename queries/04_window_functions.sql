-- ============================================================================
-- SQL PORTFOLIO PROJECT: Window Functions
-- Skill Level: Advanced
-- Demonstrates: ROW_NUMBER, RANK, DENSE_RANK, running totals, moving averages,
--               LAG/LEAD, NTILE, partitioned calculations
-- ============================================================================

-- ============================================================================
-- QUERY 1: Top Sellers by Revenue with Ranking
-- Business Question: Rank sellers by revenue within their state
-- Skills: RANK, DENSE_RANK, PARTITION BY
-- ============================================================================

/*
 * Ranking sellers within geographic regions:
 * - Identify regional champions
 * - Set location-specific targets
 * - Enable fair performance comparison
 * 
 * RANK: Gaps after ties (1,1,3)
 * DENSE_RANK: No gaps (1,1,2)
 * ROW_NUMBER: Unique numbers (1,2,3)
 */
WITH seller_revenue AS (
    SELECT 
        s.seller_id,
        s.seller_city,
        s.seller_state,
        COUNT(DISTINCT oi.order_id) AS total_orders,
        ROUND(SUM(oi.price), 2) AS total_revenue
    FROM sellers s
    JOIN order_items oi ON s.seller_id = oi.seller_id
    GROUP BY s.seller_id, s.seller_city, s.seller_state
)
SELECT 
    seller_id,
    seller_city,
    seller_state,
    total_orders,
    total_revenue,
    RANK() OVER (PARTITION BY seller_state ORDER BY total_revenue DESC) AS state_rank,
    DENSE_RANK() OVER (ORDER BY total_revenue DESC) AS overall_dense_rank,
    ROW_NUMBER() OVER (PARTITION BY seller_state ORDER BY total_revenue DESC) AS state_row_num
FROM seller_revenue
WHERE total_revenue > 0
ORDER BY seller_state, state_rank;


-- ============================================================================
-- QUERY 2: Cumulative Revenue by Month (Running Total)
-- Business Question: Track cumulative revenue growth over time
-- Skills: SUM() OVER with ORDER BY for running totals
-- ============================================================================

/*
 * Running totals are essential for:
 * - Tracking progress to annual targets
 * - Visualizing cumulative growth
 * - Comparing YoY performance at any point
 */
WITH monthly_revenue AS (
    SELECT 
        strftime('%Y-%m', o.order_purchase_timestamp) AS year_month,
        ROUND(SUM(oi.price), 2) AS monthly_revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY year_month
)
SELECT 
    year_month,
    monthly_revenue,
    SUM(monthly_revenue) OVER (ORDER BY year_month) AS cumulative_revenue,
    ROUND(monthly_revenue * 100.0 / SUM(monthly_revenue) OVER (), 2) AS pct_of_total,
    SUM(monthly_revenue) OVER (
        ORDER BY year_month 
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total_explicit
FROM monthly_revenue
ORDER BY year_month;


-- ============================================================================
-- QUERY 3: 3-Month Moving Average of Daily Orders
-- Business Question: Smooth out daily volatility to see trends
-- Skills: AVG() OVER with ROWS BETWEEN for moving average
-- ============================================================================

/*
 * Moving averages help:
 * - Smooth out noise in daily data
 * - Identify underlying trends
 * - Make forecasting more reliable
 * 
 * Using ROWS BETWEEN for precise window definition
 */
WITH daily_orders AS (
    SELECT 
        DATE(order_purchase_timestamp) AS order_date,
        COUNT(*) AS daily_order_count
    FROM orders
    GROUP BY order_date
)
SELECT 
    order_date,
    daily_order_count,
    ROUND(AVG(daily_order_count) OVER (
        ORDER BY order_date 
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
    ), 1) AS moving_avg_7_day,
    ROUND(AVG(daily_order_count) OVER (
        ORDER BY order_date 
        ROWS BETWEEN 29 PRECEDING AND CURRENT ROW
    ), 1) AS moving_avg_30_day,
    SUM(daily_order_count) OVER (
        ORDER BY order_date 
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
    ) AS rolling_7_day_total
FROM daily_orders
ORDER BY order_date;


-- ============================================================================
-- QUERY 4: Month-over-Month Growth Rate
-- Business Question: Calculate revenue growth rate between periods
-- Skills: LAG() for accessing previous row values
-- ============================================================================

/*
 * MoM growth analysis:
 * - Track momentum
 * - Identify acceleration/deceleration
 * - Compare to targets
 */
WITH monthly_metrics AS (
    SELECT 
        strftime('%Y-%m', o.order_purchase_timestamp) AS year_month,
        COUNT(DISTINCT o.order_id) AS orders,
        ROUND(SUM(oi.price), 2) AS revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY year_month
)
SELECT 
    year_month,
    orders,
    revenue,
    LAG(revenue, 1) OVER (ORDER BY year_month) AS prev_month_revenue,
    LAG(revenue, 12) OVER (ORDER BY year_month) AS same_month_last_year,
    ROUND(
        (revenue - LAG(revenue, 1) OVER (ORDER BY year_month)) * 100.0 
        / NULLIF(LAG(revenue, 1) OVER (ORDER BY year_month), 0), 
    1) AS mom_growth_pct,
    ROUND(
        (revenue - LAG(revenue, 12) OVER (ORDER BY year_month)) * 100.0 
        / NULLIF(LAG(revenue, 12) OVER (ORDER BY year_month), 0), 
    1) AS yoy_growth_pct
FROM monthly_metrics
ORDER BY year_month;


-- ============================================================================
-- QUERY 5: Customer Order Sequence Analysis
-- Business Question: Track each customer's order history progression
-- Skills: ROW_NUMBER for sequence, LAG for previous values
-- ============================================================================

/*
 * Customer journey analysis:
 * - First order vs repeat behavior
 * - Time between purchases
 * - Value progression over time
 */
WITH customer_orders AS (
    SELECT 
        c.customer_unique_id,
        o.order_id,
        o.order_purchase_timestamp,
        SUM(oi.price + oi.freight_value) AS order_value,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id 
            ORDER BY o.order_purchase_timestamp
        ) AS order_sequence
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id, o.order_id, o.order_purchase_timestamp
)
SELECT 
    customer_unique_id,
    order_id,
    order_sequence,
    order_purchase_timestamp,
    ROUND(order_value, 2) AS order_value,
    LAG(order_purchase_timestamp) OVER (
        PARTITION BY customer_unique_id ORDER BY order_sequence
    ) AS prev_order_date,
    ROUND(
        JULIANDAY(order_purchase_timestamp) - 
        JULIANDAY(LAG(order_purchase_timestamp) OVER (
            PARTITION BY customer_unique_id ORDER BY order_sequence
        )), 0
    ) AS days_since_last_order,
    ROUND(
        SUM(order_value) OVER (
            PARTITION BY customer_unique_id 
            ORDER BY order_sequence
        ), 2
    ) AS cumulative_spend
FROM customer_orders
ORDER BY customer_unique_id, order_sequence;


-- ============================================================================
-- QUERY 6: Product Category Market Share Over Time
-- Business Question: How has category mix evolved?
-- Skills: Window function for percentage of total
-- ============================================================================

/*
 * Category market share tracking:
 * - Portfolio balance monitoring
 * - Emerging category identification
 * - Strategic category investment decisions
 */
WITH category_monthly AS (
    SELECT 
        strftime('%Y-%m', o.order_purchase_timestamp) AS year_month,
        COALESCE(t.product_category_name_english, p.product_category_name, 'Other') AS category,
        ROUND(SUM(oi.price), 2) AS category_revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY year_month, category
)
SELECT 
    year_month,
    category,
    category_revenue,
    SUM(category_revenue) OVER (PARTITION BY year_month) AS monthly_total,
    ROUND(
        category_revenue * 100.0 / 
        SUM(category_revenue) OVER (PARTITION BY year_month), 
    2) AS market_share_pct,
    RANK() OVER (PARTITION BY year_month ORDER BY category_revenue DESC) AS category_rank
FROM category_monthly
WHERE category_revenue > 0
ORDER BY year_month, category_rank;


-- ============================================================================
-- QUERY 7: Seller Performance Quartiles (NTILE)
-- Business Question: Segment sellers into performance quartiles
-- Skills: NTILE for equal distribution bucketing
-- ============================================================================

/*
 * Quartile analysis for seller segmentation:
 * - Commission tier assignment
 * - Performance improvement targeting
 * - Resource allocation for seller support
 */
WITH seller_performance AS (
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
    GROUP BY s.seller_id, s.seller_state
)
SELECT 
    seller_id,
    seller_state,
    orders,
    revenue,
    avg_rating,
    NTILE(4) OVER (ORDER BY revenue) AS revenue_quartile,
    NTILE(4) OVER (ORDER BY orders) AS volume_quartile,
    NTILE(4) OVER (ORDER BY avg_rating DESC) AS rating_quartile,
    CASE 
        WHEN NTILE(4) OVER (ORDER BY revenue) = 4 
             AND NTILE(4) OVER (ORDER BY avg_rating DESC) <= 2 THEN 'Top Performer'
        WHEN NTILE(4) OVER (ORDER BY revenue) = 1 THEN 'Needs Growth'
        WHEN NTILE(4) OVER (ORDER BY avg_rating DESC) = 4 THEN 'Quality Issue'
        ELSE 'Standard'
    END AS seller_segment
FROM seller_performance
WHERE orders >= 3  -- Minimum activity threshold
ORDER BY revenue DESC;


-- ============================================================================
-- QUERY 8: First and Last Value Analysis
-- Business Question: Compare each order to first/last in category
-- Skills: FIRST_VALUE, LAST_VALUE window functions
-- ============================================================================

/*
 * Extremes analysis:
 * - Price anchoring analysis
 * - Range of pricing in category
 * - Outlier detection
 */
SELECT 
    oi.order_id,
    COALESCE(t.product_category_name_english, p.product_category_name) AS category,
    oi.price,
    FIRST_VALUE(oi.price) OVER (
        PARTITION BY p.product_category_name 
        ORDER BY oi.price
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) AS category_min_price,
    LAST_VALUE(oi.price) OVER (
        PARTITION BY p.product_category_name 
        ORDER BY oi.price
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) AS category_max_price,
    ROUND(AVG(oi.price) OVER (
        PARTITION BY p.product_category_name
    ), 2) AS category_avg_price,
    ROUND(
        (oi.price - AVG(oi.price) OVER (PARTITION BY p.product_category_name)) / 
        NULLIF(AVG(oi.price) OVER (PARTITION BY p.product_category_name), 0) * 100,
    1) AS pct_diff_from_avg
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
WHERE p.product_category_name IS NOT NULL
ORDER BY category, oi.price
LIMIT 100;


-- ============================================================================
-- QUERY 9: Delivery Time Percentile by State
-- Business Question: What's the median delivery time by state?
-- Skills: Percentile calculation using NTILE
-- ============================================================================

/*
 * Delivery percentiles help set SLAs:
 * - Median (50th) for typical expectation
 * - 90th percentile for "worst case" promise
 * - Compare performance across regions
 */
WITH delivery_times AS (
    SELECT 
        c.customer_state,
        o.order_id,
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_purchase_timestamp) AS delivery_days,
        NTILE(100) OVER (
            PARTITION BY c.customer_state 
            ORDER BY JULIANDAY(o.order_delivered_customer_date) - 
                     JULIANDAY(o.order_purchase_timestamp)
        ) AS percentile
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT 
    customer_state,
    COUNT(*) AS deliveries,
    ROUND(AVG(delivery_days), 1) AS avg_delivery_days,
    -- Approximate percentiles
    ROUND(MIN(CASE WHEN percentile = 50 THEN delivery_days END), 1) AS median_days,
    ROUND(MIN(CASE WHEN percentile = 90 THEN delivery_days END), 1) AS p90_days,
    ROUND(MIN(CASE WHEN percentile = 95 THEN delivery_days END), 1) AS p95_days
FROM delivery_times
GROUP BY customer_state
HAVING COUNT(*) >= 20
ORDER BY avg_delivery_days;


-- ============================================================================
-- QUERY 10: Review Score Trends with Gap Detection (LEAD)
-- Business Question: Predict next month's review trend
-- Skills: LEAD for forward-looking analysis
-- ============================================================================

/*
 * Forward-looking analysis:
 * - Trend direction indicators
 * - Early warning for satisfaction drops
 * - Validate improvement initiatives
 */
WITH monthly_reviews AS (
    SELECT 
        strftime('%Y-%m', review_creation_date) AS year_month,
        COUNT(*) AS review_count,
        ROUND(AVG(review_score), 2) AS avg_score,
        SUM(CASE WHEN review_score >= 4 THEN 1 ELSE 0 END) AS positive_reviews,
        SUM(CASE WHEN review_score <= 2 THEN 1 ELSE 0 END) AS negative_reviews
    FROM order_reviews
    GROUP BY year_month
)
SELECT 
    year_month,
    review_count,
    avg_score,
    LAG(avg_score) OVER (ORDER BY year_month) AS prev_month_score,
    LEAD(avg_score) OVER (ORDER BY year_month) AS next_month_score,
    ROUND(avg_score - LAG(avg_score) OVER (ORDER BY year_month), 2) AS score_change,
    CASE 
        WHEN avg_score > LAG(avg_score) OVER (ORDER BY year_month) THEN '↑ Improving'
        WHEN avg_score < LAG(avg_score) OVER (ORDER BY year_month) THEN '↓ Declining'
        ELSE '→ Stable'
    END AS trend,
    ROUND(positive_reviews * 100.0 / NULLIF(review_count, 0), 1) AS positive_pct,
    ROUND(negative_reviews * 100.0 / NULLIF(review_count, 0), 1) AS negative_pct
FROM monthly_reviews
ORDER BY year_month;


-- ============================================================================
-- END OF WINDOW FUNCTIONS
-- ============================================================================
