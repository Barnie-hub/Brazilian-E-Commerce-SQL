-- ============================================================================
-- SQL PORTFOLIO PROJECT: CTEs and Complex Logic
-- Skill Level: Advanced
-- Demonstrates: Common Table Expressions, multi-step analysis, readable queries
-- ============================================================================

-- ============================================================================
-- QUERY 1: Customer RFM Analysis (Recency, Frequency, Monetary)
-- Business Question: Segment customers using RFM methodology
-- Skills: Multi-CTE pipeline, scoring methodology
-- ============================================================================

/*
 * RFM Analysis is a classic customer segmentation technique:
 * - Recency: How recently did they purchase? (lower = better)
 * - Frequency: How often do they purchase? (higher = better)
 * - Monetary: How much do they spend? (higher = better)
 * 
 * Each customer gets a 1-5 score for each dimension
 */
WITH customer_base AS (
    -- Step 1: Aggregate customer metrics
    SELECT 
        c.customer_unique_id,
        c.customer_state,
        MAX(o.order_purchase_timestamp) AS last_order_date,
        COUNT(DISTINCT o.order_id) AS order_count,
        ROUND(SUM(oi.price + oi.freight_value), 2) AS total_spend
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id, c.customer_state
),
rfm_scores AS (
    -- Step 2: Calculate RFM scores using NTILE
    SELECT 
        customer_unique_id,
        customer_state,
        last_order_date,
        order_count,
        total_spend,
        -- Recency: 5 = most recent, 1 = least recent
        6 - NTILE(5) OVER (ORDER BY last_order_date) AS recency_score,
        -- Frequency: 5 = most frequent
        NTILE(5) OVER (ORDER BY order_count) AS frequency_score,
        -- Monetary: 5 = highest spender
        NTILE(5) OVER (ORDER BY total_spend) AS monetary_score
    FROM customer_base
),
rfm_segments AS (
    -- Step 3: Combine scores and create segments
    SELECT 
        *,
        recency_score || frequency_score || monetary_score AS rfm_combined,
        recency_score + frequency_score + monetary_score AS rfm_total,
        CASE 
            WHEN recency_score >= 4 AND frequency_score >= 4 AND monetary_score >= 4 
                THEN 'Champions'
            WHEN recency_score >= 4 AND frequency_score >= 3 
                THEN 'Loyal Customers'
            WHEN recency_score >= 4 AND monetary_score >= 4 
                THEN 'Big Spenders'
            WHEN recency_score >= 4 
                THEN 'Recent Customers'
            WHEN frequency_score >= 4 
                THEN 'Frequent Buyers'
            WHEN recency_score <= 2 AND frequency_score <= 2 
                THEN 'At Risk'
            WHEN recency_score <= 2 
                THEN 'Need Attention'
            ELSE 'Average'
        END AS customer_segment
    FROM rfm_scores
)
-- Final output with segment summary
SELECT 
    customer_segment,
    COUNT(*) AS customer_count,
    ROUND(AVG(recency_score), 1) AS avg_recency,
    ROUND(AVG(frequency_score), 1) AS avg_frequency,
    ROUND(AVG(monetary_score), 1) AS avg_monetary,
    ROUND(AVG(total_spend), 2) AS avg_spend,
    ROUND(SUM(total_spend), 2) AS segment_total_revenue
FROM rfm_segments
GROUP BY customer_segment
ORDER BY avg_spend DESC;


-- ============================================================================
-- QUERY 2: Cohort Retention Analysis
-- Business Question: How well do we retain customers from each cohort?
-- Skills: Date-based cohort creation, pivot-style analysis
-- ============================================================================

/*
 * Cohort analysis tracks customer groups over time:
 * - Each customer is assigned to their first-purchase month cohort
 * - Track how many return in subsequent months
 * - Essential for understanding customer lifecycle
 */
WITH first_orders AS (
    -- Get each customer's first order date (cohort assignment)
    SELECT 
        c.customer_unique_id,
        MIN(DATE(o.order_purchase_timestamp)) AS first_order_date,
        strftime('%Y-%m', MIN(o.order_purchase_timestamp)) AS cohort_month
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
customer_orders AS (
    -- Get all orders with cohort info
    SELECT 
        c.customer_unique_id,
        f.cohort_month,
        strftime('%Y-%m', o.order_purchase_timestamp) AS order_month,
        -- Calculate months since first order
        (CAST(strftime('%Y', o.order_purchase_timestamp) AS INTEGER) - 
         CAST(strftime('%Y', f.first_order_date) AS INTEGER)) * 12 +
        (CAST(strftime('%m', o.order_purchase_timestamp) AS INTEGER) - 
         CAST(strftime('%m', f.first_order_date) AS INTEGER)) AS months_since_first
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN first_orders f ON c.customer_unique_id = f.customer_unique_id
    WHERE o.order_status = 'delivered'
),
cohort_data AS (
    -- Aggregate by cohort and period
    SELECT 
        cohort_month,
        months_since_first,
        COUNT(DISTINCT customer_unique_id) AS customers
    FROM customer_orders
    WHERE months_since_first >= 0
    GROUP BY cohort_month, months_since_first
)
SELECT 
    cohort_month,
    MAX(CASE WHEN months_since_first = 0 THEN customers END) AS month_0,
    MAX(CASE WHEN months_since_first = 1 THEN customers END) AS month_1,
    MAX(CASE WHEN months_since_first = 2 THEN customers END) AS month_2,
    MAX(CASE WHEN months_since_first = 3 THEN customers END) AS month_3,
    MAX(CASE WHEN months_since_first = 6 THEN customers END) AS month_6,
    MAX(CASE WHEN months_since_first = 12 THEN customers END) AS month_12
FROM cohort_data
GROUP BY cohort_month
ORDER BY cohort_month;


-- ============================================================================
-- QUERY 3: Seller Competitive Analysis
-- Business Question: How do sellers compare within their category?
-- Skills: Multi-level CTEs, statistical comparison
-- ============================================================================

/*
 * Seller benchmarking against category peers:
 * - Identify outperformers and underperformers
 * - Set realistic performance targets
 * - Prioritize seller development efforts
 */
WITH seller_category_sales AS (
    -- Step 1: Calculate seller performance by category
    SELECT 
        oi.seller_id,
        s.seller_state,
        COALESCE(t.product_category_name_english, p.product_category_name) AS category,
        COUNT(DISTINCT oi.order_id) AS orders,
        ROUND(SUM(oi.price), 2) AS revenue,
        ROUND(AVG(r.review_score), 2) AS avg_rating
    FROM order_items oi
    JOIN sellers s ON oi.seller_id = s.seller_id
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
    JOIN orders o ON oi.order_id = o.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
    GROUP BY oi.seller_id, s.seller_state, category
    HAVING category IS NOT NULL
),
category_benchmarks AS (
    -- Step 2: Calculate category-level benchmarks
    SELECT 
        category,
        COUNT(DISTINCT seller_id) AS seller_count,
        ROUND(AVG(revenue), 2) AS avg_revenue,
        ROUND(AVG(orders), 1) AS avg_orders,
        ROUND(AVG(avg_rating), 2) AS avg_category_rating,
        ROUND(MAX(revenue), 2) AS max_revenue
    FROM seller_category_sales
    GROUP BY category
),
seller_vs_benchmark AS (
    -- Step 3: Compare each seller to benchmarks
    SELECT 
        scs.seller_id,
        scs.seller_state,
        scs.category,
        scs.orders,
        scs.revenue,
        scs.avg_rating,
        cb.avg_revenue AS category_avg_revenue,
        cb.avg_category_rating,
        ROUND((scs.revenue - cb.avg_revenue) / NULLIF(cb.avg_revenue, 0) * 100, 1) AS revenue_vs_avg_pct,
        ROUND(scs.avg_rating - cb.avg_category_rating, 2) AS rating_vs_avg,
        CASE 
            WHEN scs.revenue > cb.avg_revenue * 1.5 AND scs.avg_rating >= cb.avg_category_rating 
                THEN 'Category Leader'
            WHEN scs.revenue > cb.avg_revenue AND scs.avg_rating >= cb.avg_category_rating 
                THEN 'Above Average'
            WHEN scs.revenue < cb.avg_revenue * 0.5 
                THEN 'Underperformer'
            WHEN scs.avg_rating < cb.avg_category_rating - 0.5 
                THEN 'Quality Concern'
            ELSE 'Average'
        END AS performance_tier
    FROM seller_category_sales scs
    JOIN category_benchmarks cb ON scs.category = cb.category
)
SELECT 
    category,
    performance_tier,
    COUNT(*) AS seller_count,
    ROUND(AVG(revenue), 2) AS avg_tier_revenue,
    ROUND(AVG(avg_rating), 2) AS avg_tier_rating
FROM seller_vs_benchmark
GROUP BY category, performance_tier
HAVING COUNT(*) >= 2
ORDER BY category, avg_tier_revenue DESC;


-- ============================================================================
-- QUERY 4: Order Funnel Analysis
-- Business Question: Where do orders drop off in the fulfillment process?
-- Skills: Sequential CTE logic, funnel metrics
-- ============================================================================

/*
 * Order funnel analysis shows:
 * - Conversion rates between stages
 * - Bottleneck identification
 * - Process improvement priorities
 */
WITH order_stages AS (
    SELECT 
        order_id,
        order_status,
        order_purchase_timestamp IS NOT NULL AS has_purchase,
        order_approved_at IS NOT NULL AS has_approval,
        order_delivered_carrier_date IS NOT NULL AS has_carrier,
        order_delivered_customer_date IS NOT NULL AS has_delivery
    FROM orders
),
funnel_counts AS (
    SELECT 
        'Stage 1: Purchased' AS stage,
        1 AS stage_order,
        COUNT(*) AS count
    FROM order_stages WHERE has_purchase
    UNION ALL
    SELECT 
        'Stage 2: Approved',
        2,
        COUNT(*)
    FROM order_stages WHERE has_approval
    UNION ALL
    SELECT 
        'Stage 3: Shipped to Carrier',
        3,
        COUNT(*)
    FROM order_stages WHERE has_carrier
    UNION ALL
    SELECT 
        'Stage 4: Delivered to Customer',
        4,
        COUNT(*)
    FROM order_stages WHERE has_delivery
    UNION ALL
    SELECT 
        'Final: Delivered Status',
        5,
        COUNT(*)
    FROM orders WHERE order_status = 'delivered'
)
SELECT 
    stage,
    count AS orders_at_stage,
    LAG(count) OVER (ORDER BY stage_order) AS prev_stage_count,
    ROUND(count * 100.0 / FIRST_VALUE(count) OVER (ORDER BY stage_order), 1) AS pct_of_total,
    ROUND(count * 100.0 / NULLIF(LAG(count) OVER (ORDER BY stage_order), 0), 1) AS conversion_rate
FROM funnel_counts
ORDER BY stage_order;


-- ============================================================================
-- QUERY 5: Product Affinity Analysis (Advanced Basket)
-- Business Question: What products have strong purchase correlation?
-- Skills: Self-join with CTE, association metrics
-- ============================================================================

/*
 * Product affinity measures how often products are bought together:
 * - Support: How common is the combination?
 * - Confidence: If you buy A, how likely to buy B?
 * - Lift: Is the combination more common than random chance?
 * 
 * Used for recommendation engines and cross-sell strategies
 */
WITH product_pairs AS (
    -- Find all product pairs bought in same order
    SELECT 
        a.product_id AS product_a,
        b.product_id AS product_b,
        COUNT(DISTINCT a.order_id) AS pair_count
    FROM order_items a
    JOIN order_items b ON a.order_id = b.order_id 
        AND a.product_id < b.product_id  -- Avoid duplicates
    GROUP BY a.product_id, b.product_id
    HAVING COUNT(DISTINCT a.order_id) >= 3  -- Minimum support
),
product_counts AS (
    -- Individual product purchase counts
    SELECT 
        product_id,
        COUNT(DISTINCT order_id) AS purchase_count
    FROM order_items
    GROUP BY product_id
),
total_orders AS (
    SELECT COUNT(DISTINCT order_id) AS total FROM orders
),
affinity_metrics AS (
    SELECT 
        pp.product_a,
        pp.product_b,
        pp.pair_count,
        pca.purchase_count AS product_a_count,
        pcb.purchase_count AS product_b_count,
        t.total AS total_orders,
        -- Support: % of all orders containing both
        ROUND(pp.pair_count * 100.0 / t.total, 3) AS support_pct,
        -- Confidence A→B: If bought A, probability of buying B
        ROUND(pp.pair_count * 100.0 / pca.purchase_count, 1) AS confidence_a_to_b,
        -- Confidence B→A
        ROUND(pp.pair_count * 100.0 / pcb.purchase_count, 1) AS confidence_b_to_a,
        -- Lift: Observed / Expected (if independent)
        ROUND(
            (pp.pair_count * 1.0 / t.total) / 
            ((pca.purchase_count * 1.0 / t.total) * (pcb.purchase_count * 1.0 / t.total)),
        2) AS lift
    FROM product_pairs pp
    JOIN product_counts pca ON pp.product_a = pca.product_id
    JOIN product_counts pcb ON pp.product_b = pcb.product_id
    CROSS JOIN total_orders t
)
SELECT 
    pa.product_category_name AS category_a,
    pb.product_category_name AS category_b,
    am.pair_count,
    am.support_pct,
    am.confidence_a_to_b,
    am.lift,
    CASE 
        WHEN am.lift > 3 THEN 'Strong Affinity'
        WHEN am.lift > 1.5 THEN 'Moderate Affinity'
        WHEN am.lift > 1 THEN 'Weak Affinity'
        ELSE 'Negative Affinity'
    END AS affinity_strength
FROM affinity_metrics am
JOIN products pa ON am.product_a = pa.product_id
JOIN products pb ON am.product_b = pb.product_id
WHERE pa.product_category_name IS NOT NULL 
  AND pb.product_category_name IS NOT NULL
ORDER BY am.lift DESC
LIMIT 30;


-- ============================================================================
-- QUERY 6: Geographic Delivery Performance Deep Dive
-- Business Question: Multi-dimensional delivery analysis by region
-- Skills: Hierarchical CTEs, multiple metric calculation
-- ============================================================================

/*
 * Comprehensive delivery analysis examining:
 * - Average delivery times
 * - On-time delivery rates
 * - Impact on customer satisfaction
 * - State-by-state comparison
 */
WITH delivery_base AS (
    -- Base delivery metrics per order
    SELECT 
        o.order_id,
        c.customer_state,
        s.seller_state,
        CASE WHEN c.customer_state = s.seller_state THEN 'Intra-state' ELSE 'Inter-state' END AS route_type,
        JULIANDAY(o.order_delivered_customer_date) - JULIANDAY(o.order_purchase_timestamp) AS delivery_days,
        JULIANDAY(o.order_delivered_customer_date) - JULIANDAY(o.order_estimated_delivery_date) AS days_vs_estimate,
        r.review_score
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN sellers s ON oi.seller_id = s.seller_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
state_metrics AS (
    -- Aggregate by destination state
    SELECT 
        customer_state,
        route_type,
        COUNT(*) AS deliveries,
        ROUND(AVG(delivery_days), 1) AS avg_delivery_days,
        ROUND(AVG(CASE WHEN days_vs_estimate <= 0 THEN 1.0 ELSE 0.0 END) * 100, 1) AS on_time_pct,
        ROUND(AVG(review_score), 2) AS avg_review,
        ROUND(AVG(CASE WHEN delivery_days <= 7 THEN review_score END), 2) AS review_when_fast,
        ROUND(AVG(CASE WHEN delivery_days > 14 THEN review_score END), 2) AS review_when_slow
    FROM delivery_base
    GROUP BY customer_state, route_type
    HAVING COUNT(*) >= 10
)
SELECT 
    customer_state,
    route_type,
    deliveries,
    avg_delivery_days,
    on_time_pct,
    avg_review,
    review_when_fast,
    review_when_slow,
    ROUND(review_when_fast - review_when_slow, 2) AS fast_vs_slow_review_diff
FROM state_metrics
ORDER BY customer_state, route_type;


-- ============================================================================
-- QUERY 7: Revenue Attribution by First-Touch Category
-- Business Question: Which categories bring in new customers?
-- Skills: First-value determination, attribution logic
-- ============================================================================

/*
 * First-touch attribution:
 * - Which categories attract new customers?
 * - Customer acquisition by product type
 * - Marketing investment guidance
 */
WITH first_purchases AS (
    SELECT 
        c.customer_unique_id,
        o.order_id AS first_order_id,
        o.order_purchase_timestamp AS first_order_date,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id 
            ORDER BY o.order_purchase_timestamp
        ) AS rn
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
),
first_order_details AS (
    SELECT 
        fp.customer_unique_id,
        fp.first_order_id,
        COALESCE(t.product_category_name_english, p.product_category_name, 'Unknown') AS first_category,
        SUM(oi.price + oi.freight_value) AS first_order_value
    FROM first_purchases fp
    JOIN order_items oi ON fp.first_order_id = oi.order_id
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
    WHERE fp.rn = 1
    GROUP BY fp.customer_unique_id, fp.first_order_id, first_category
),
customer_totals AS (
    SELECT 
        c.customer_unique_id,
        SUM(oi.price + oi.freight_value) AS lifetime_value
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT 
    fod.first_category,
    COUNT(DISTINCT fod.customer_unique_id) AS customers_acquired,
    ROUND(AVG(fod.first_order_value), 2) AS avg_first_order_value,
    ROUND(AVG(ct.lifetime_value), 2) AS avg_customer_ltv,
    ROUND(SUM(ct.lifetime_value), 2) AS total_ltv_attributed
FROM first_order_details fod
JOIN customer_totals ct ON fod.customer_unique_id = ct.customer_unique_id
GROUP BY fod.first_category
HAVING COUNT(DISTINCT fod.customer_unique_id) >= 5
ORDER BY total_ltv_attributed DESC;


-- ============================================================================
-- END OF CTEs AND COMPLEX LOGIC
-- ============================================================================
