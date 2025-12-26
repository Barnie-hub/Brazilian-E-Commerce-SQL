-- ============================================================================
-- SQL PORTFOLIO PROJECT: Query Optimization and Indexes
-- Skill Level: Advanced/Expert
-- Demonstrates: EXPLAIN analysis, index strategies, query tuning
-- ============================================================================

-- ============================================================================
-- SECTION 1: UNDERSTANDING QUERY EXECUTION PLANS
-- ============================================================================

/*
 * SQLite EXPLAIN QUERY PLAN shows how the database will execute a query:
 * - SCAN: Full table scan (expensive for large tables)
 * - SEARCH: Index-based lookup (efficient)
 * - USING INDEX: Specifies which index is used
 * - TEMP B-TREE: Temporary structure for sorting/grouping
 * 
 * Goal: Minimize SCANs, maximize SEARCH operations via proper indexing
 */

-- ============================================================================
-- QUERY 1: Unoptimized vs Optimized Order Lookup
-- Scenario: Finding orders by status and date range
-- ============================================================================

-- BEFORE OPTIMIZATION: Full table scan
EXPLAIN QUERY PLAN
SELECT * 
FROM orders 
WHERE order_status = 'delivered' 
  AND order_purchase_timestamp >= '2018-01-01'
  AND order_purchase_timestamp < '2018-02-01';

/*
 * Without proper indexing, this query performs a SCAN of the entire orders table
 * checking every row against the WHERE conditions.
 * 
 * Expected output: SCAN orders
 * 
 * With our schema's composite index (idx_orders_status_date), the query uses:
 * SEARCH orders USING INDEX idx_orders_status_date
 * 
 * The composite index on (order_status, order_purchase_timestamp) is optimal
 * because:
 * 1. It matches the columns in the WHERE clause
 * 2. order_status (equality) comes before timestamp (range)
 * 3. Column order in index matters for range queries
 */

-- The optimized schema already has:
-- CREATE INDEX idx_orders_status_date ON orders(order_status, order_purchase_timestamp);


-- ============================================================================
-- QUERY 2: Join Optimization Analysis
-- Scenario: Common multi-table join pattern
-- ============================================================================

EXPLAIN QUERY PLAN
SELECT 
    o.order_id,
    c.customer_state,
    oi.price,
    p.product_category_name
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
WHERE o.order_status = 'delivered'
  AND c.customer_state = 'SP';

/*
 * Optimal join execution strategy:
 * 1. Start with most selective filter (customer_state = 'SP')
 * 2. Use indexes on join columns
 * 
 * Required indexes (already in schema):
 * - idx_cust_state ON customers(customer_state)
 * - idx_orders_customer ON orders(customer_id)
 * - idx_items_order ON order_items(order_id)
 * - idx_items_product ON order_items(product_id)
 * 
 * The query planner should choose:
 * 1. SEARCH customers USING INDEX idx_cust_state (state='SP')
 * 2. SEARCH orders USING INDEX idx_orders_customer (customer_id=?)
 * 3. SEARCH order_items USING INDEX idx_items_order (order_id=?)
 * 4. SEARCH products USING PRIMARY KEY (product_id=?)
 */


-- ============================================================================
-- QUERY 3: Covering Index Example
-- Scenario: Query that can be satisfied entirely from an index
-- ============================================================================

/*
 * A covering index contains all columns needed for a query.
 * The database doesn't need to access the main table at all.
 * 
 * Example: Frequent query for order counts by status
 */

-- Create a covering index for status-based counting
-- Note: This would be created if frequently used
-- CREATE INDEX idx_orders_status_covering ON orders(order_status, order_id);

EXPLAIN QUERY PLAN
SELECT order_status, COUNT(*)
FROM orders
GROUP BY order_status;

/*
 * With idx_orders_status covering index:
 * - SCAN orders USING COVERING INDEX idx_orders_status
 * - No table access needed, all data comes from index
 */


-- ============================================================================
-- QUERY 4: Avoiding Index Negation
-- Scenario: Demonstrating queries that can't use indexes
-- ============================================================================

/*
 * These patterns PREVENT index usage:
 * 1. Functions on indexed columns
 * 2. OR conditions across different columns
 * 3. LIKE with leading wildcard
 * 4. NOT IN / NOT EXISTS (sometimes)
 * 5. Implicit type conversions
 */

-- BAD: Function on indexed column - can't use index
EXPLAIN QUERY PLAN
SELECT * FROM orders
WHERE UPPER(order_status) = 'DELIVERED';
-- Result: SCAN orders (full table scan)

-- GOOD: Direct comparison - uses index
EXPLAIN QUERY PLAN
SELECT * FROM orders
WHERE order_status = 'delivered';
-- Result: SEARCH orders USING INDEX idx_orders_status

-- BAD: Leading wildcard - can't use index
EXPLAIN QUERY PLAN
SELECT * FROM customers
WHERE customer_city LIKE '%paulo%';
-- Result: SCAN customers

-- GOOD: Trailing wildcard - can use index
EXPLAIN QUERY PLAN
SELECT * FROM customers
WHERE customer_city LIKE 'sao paulo%';
-- Result: SEARCH customers USING INDEX (if one exists on customer_city)


-- ============================================================================
-- QUERY 5: Optimizing Aggregation Queries
-- Scenario: Large aggregation with filtering
-- ============================================================================

-- Suboptimal: Filtering after aggregation
EXPLAIN QUERY PLAN
SELECT 
    seller_id,
    SUM(price) AS total_revenue
FROM order_items
GROUP BY seller_id
HAVING SUM(price) > 1000;

/*
 * This requires:
 * 1. SCAN of all order_items
 * 2. GROUP BY using TEMP B-TREE
 * 3. Filter results
 * 
 * For frequently run queries, consider a pre-aggregated summary table
 */

-- Optimized approach: Filter early when possible
EXPLAIN QUERY PLAN
SELECT 
    oi.seller_id,
    SUM(oi.price) AS total_revenue
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= '2018-01-01'
GROUP BY oi.seller_id;

/*
 * This benefits from:
 * 1. Date filter reduces rows early
 * 2. Status filter further reduces
 * 3. Index on orders helps filtering
 */


-- ============================================================================
-- QUERY 6: Subquery vs JOIN Performance
-- Scenario: Comparing execution plans
-- ============================================================================

-- Method 1: Correlated Subquery (often slower)
EXPLAIN QUERY PLAN
SELECT 
    p.product_id,
    p.product_category_name,
    (SELECT COUNT(*) FROM order_items oi WHERE oi.product_id = p.product_id) AS order_count
FROM products p
LIMIT 100;

/*
 * Execution:
 * - SCAN products
 * - For EACH product: SEARCH order_items (N+1 query pattern)
 * 
 * This can be slow for large product catalogs
 */

-- Method 2: JOIN with GROUP BY (usually faster)
EXPLAIN QUERY PLAN
SELECT 
    p.product_id,
    p.product_category_name,
    COUNT(oi.order_id) AS order_count
FROM products p
LEFT JOIN order_items oi ON p.product_id = oi.product_id
GROUP BY p.product_id, p.product_category_name
LIMIT 100;

/*
 * Execution:
 * - SCAN products
 * - SEARCH order_items USING INDEX
 * - Single pass aggregation
 * 
 * Generally more efficient for set-based operations
 */


-- ============================================================================
-- SECTION 2: INDEX STRATEGY RECOMMENDATIONS
-- ============================================================================

/*
 * INDEX DESIGN PRINCIPLES:
 * 
 * 1. Index columns used in WHERE clauses
 * 2. Index columns used in JOIN conditions
 * 3. Consider column order for composite indexes:
 *    - Equality conditions first
 *    - Range conditions last
 *    - Higher selectivity columns first
 * 
 * 4. Balance read vs write performance:
 *    - More indexes = faster reads, slower writes
 *    - Each index adds overhead to INSERT/UPDATE/DELETE
 * 
 * 5. Monitor and adjust based on actual query patterns
 */

-- ============================================================================
-- RECOMMENDED INDEXES FOR THIS DATASET
-- (Already included in schema.sql)
-- ============================================================================

-- Primary lookup patterns
-- CREATE INDEX idx_orders_customer ON orders(customer_id);
-- CREATE INDEX idx_orders_status ON orders(order_status);
-- CREATE INDEX idx_orders_purchase_ts ON orders(order_purchase_timestamp);

-- Composite for common filtered date queries
-- CREATE INDEX idx_orders_status_date ON orders(order_status, order_purchase_timestamp);

-- Foreign key columns (critical for JOINs)
-- CREATE INDEX idx_items_order ON order_items(order_id);
-- CREATE INDEX idx_items_product ON order_items(product_id);
-- CREATE INDEX idx_items_seller ON order_items(seller_id);

-- Customer analysis
-- CREATE INDEX idx_cust_unique ON customers(customer_unique_id);
-- CREATE INDEX idx_cust_state ON customers(customer_state);

-- Review analysis
-- CREATE INDEX idx_review_score ON order_reviews(review_score);
-- CREATE INDEX idx_review_date ON order_reviews(review_creation_date);


-- ============================================================================
-- QUERY 7: Analyzing Real Query Performance
-- ============================================================================

/*
 * To measure actual performance (not just the plan), you would run:
 * 
 * .timer on
 * SELECT ... (your query)
 * .timer off
 * 
 * Or use EXPLAIN (not EXPLAIN QUERY PLAN) for detailed opcodes
 */

-- Complex analytics query - testing all optimizations
EXPLAIN QUERY PLAN
WITH monthly_seller_performance AS (
    SELECT 
        strftime('%Y-%m', o.order_purchase_timestamp) AS month,
        s.seller_id,
        s.seller_state,
        COUNT(DISTINCT o.order_id) AS orders,
        SUM(oi.price) AS revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN sellers s ON oi.seller_id = s.seller_id
    WHERE o.order_status = 'delivered'
    GROUP BY month, s.seller_id, s.seller_state
)
SELECT 
    month,
    seller_state,
    SUM(orders) AS total_orders,
    SUM(revenue) AS total_revenue,
    COUNT(DISTINCT seller_id) AS active_sellers
FROM monthly_seller_performance
GROUP BY month, seller_state
ORDER BY month, total_revenue DESC;

/*
 * Expected execution with proper indexes:
 * 1. SEARCH orders USING INDEX (for delivered status)
 * 2. SEARCH order_items USING INDEX (order_id join)
 * 3. SEARCH sellers USING PRIMARY KEY (seller_id join)
 * 4. USE TEMP B-TREE for GROUP BY
 * 5. USE TEMP B-TREE for ORDER BY
 */


-- ============================================================================
-- QUERY 8: Index Impact Analysis
-- Scenario: Before/After index performance comparison
-- ============================================================================

/*
 * To demonstrate index impact, you would:
 * 
 * 1. Run query WITHOUT index, record time
 * 2. Create index
 * 3. Run same query WITH index, record time
 * 4. Compare execution plans and times
 * 
 * Example timing test:
 */

-- Test query: Find high-value orders by state
-- Without state index, this scans customers table
-- With idx_cust_state, it searches efficiently

EXPLAIN QUERY PLAN
SELECT 
    c.customer_state,
    COUNT(*) AS high_value_orders
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_state IN ('SP', 'RJ', 'MG')
GROUP BY c.customer_state;


-- ============================================================================
-- SECTION 3: QUERY TUNING BEST PRACTICES
-- ============================================================================

/*
 * GENERAL OPTIMIZATION CHECKLIST:
 * 
 * ✓ SELECT only needed columns (avoid SELECT *)
 * ✓ Filter early in the query (WHERE before JOIN when logical)
 * ✓ Use appropriate JOIN types (INNER vs LEFT)
 * ✓ Limit result sets when possible (LIMIT)
 * ✓ Avoid DISTINCT if not necessary
 * ✓ Use EXISTS instead of IN for large subqueries
 * ✓ Batch large operations
 * ✓ Consider query result caching for frequent queries
 * ✓ Use EXPLAIN QUERY PLAN to verify index usage
 * ✓ Monitor slow query logs in production
 * 
 * SQLITE-SPECIFIC:
 * ✓ VACUUM periodically to reclaim space
 * ✓ ANALYZE to update query planner statistics
 * ✓ Consider WAL mode for concurrent reads
 * ✓ Tune page_size and cache_size for workload
 */

-- Run ANALYZE to update statistics (improves query planning)
ANALYZE;

-- Check index usage statistics
-- SELECT * FROM sqlite_stat1;


-- ============================================================================
-- QUERY 9: Optimized Business Intelligence Query
-- Scenario: Dashboard query optimized for regular execution
-- ============================================================================

/*
 * This query is designed for a KPI dashboard, optimized for:
 * - Fast execution
 * - Index utilization
 * - Minimal resource usage
 */
EXPLAIN QUERY PLAN
SELECT 
    DATE(o.order_purchase_timestamp) AS order_date,
    COUNT(DISTINCT o.order_id) AS orders,
    COUNT(DISTINCT o.customer_id) AS customers,
    ROUND(SUM(oi.price), 2) AS revenue,
    ROUND(AVG(r.review_score), 2) AS avg_rating
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= DATE('now', '-30 days')
GROUP BY order_date
ORDER BY order_date DESC;


-- ============================================================================
-- END OF OPTIMIZATION AND INDEXES
-- ============================================================================

/*
 * SUMMARY OF OPTIMIZATION TECHNIQUES DEMONSTRATED:
 * 
 * 1. Index creation for filtered columns
 * 2. Composite indexes for multi-column filters
 * 3. Covering indexes for frequent queries
 * 4. JOIN optimization via foreign key indexes
 * 5. Query plan analysis with EXPLAIN
 * 6. Avoiding anti-patterns (functions on columns, leading wildcards)
 * 7. Early filtering strategies
 * 8. Subquery vs JOIN comparison
 * 9. Statistics maintenance with ANALYZE
 */
