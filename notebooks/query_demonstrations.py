#!/usr/bin/env python3
"""
SQL Portfolio Project: Brazilian E-Commerce Analysis
=====================================================

This script demonstrates SQL queries of varying complexity using the 
Olist Brazilian E-Commerce dataset.

Skills Demonstrated:
- Basic SELECT, WHERE, GROUP BY
- Multi-table JOINs
- Window Functions
- CTEs (Common Table Expressions)
- Query Optimization

Usage:
    python query_demonstrations.py
"""

import sqlite3
import os

# Optional: import pandas for prettier output (falls back to basic printing)
try:
    import pandas as pd
    USE_PANDAS = True
except ImportError:
    USE_PANDAS = False
    print("Note: pandas not installed. Using basic output format.\n")

# Optional: import matplotlib for visualizations
try:
    import matplotlib.pyplot as plt
    USE_MATPLOTLIB = True
except ImportError:
    USE_MATPLOTLIB = False
    print("Note: matplotlib not installed. Skipping visualizations.\n")


# ============================================================================
# DATABASE CONNECTION
# ============================================================================

# Adjust path based on where script is run from
DB_PATH = 'database/ecommerce.db'
if not os.path.exists(DB_PATH):
    DB_PATH = '../database/ecommerce.db'
if not os.path.exists(DB_PATH):
    DB_PATH = 'ecommerce.db'

if not os.path.exists(DB_PATH):
    print(f"ERROR: Database not found. Please run build_database.py first.")
    print(f"Looked in: database/ecommerce.db, ../database/ecommerce.db, ecommerce.db")
    exit(1)

conn = sqlite3.connect(DB_PATH)
print(f"Connected to database: {DB_PATH}\n")


# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

def run_query(sql, title=None):
    """Execute SQL query and display results."""
    if title:
        print(f"\n{'='*70}")
        print(f"  {title}")
        print(f"{'='*70}")
    
    if USE_PANDAS:
        df = pd.read_sql(sql, conn)
        print(df.to_string(index=False))
        print()
        return df
    else:
        cursor = conn.cursor()
        cursor.execute(sql)
        columns = [description[0] for description in cursor.description]
        rows = cursor.fetchall()
        
        # Print header
        print(" | ".join(columns))
        print("-" * (len(" | ".join(columns))))
        
        # Print rows
        for row in rows:
            print(" | ".join(str(val) for val in row))
        print()
        return rows


def section_header(section_num, title):
    """Print a section header."""
    print(f"\n\n{'#'*70}")
    print(f"# SECTION {section_num}: {title}")
    print(f"{'#'*70}")


# ============================================================================
# SECTION 1: BASIC QUERIES
# ============================================================================

section_header(1, "BASIC QUERIES")

# Query 1.1: Order Status Distribution
sql = """
SELECT 
    order_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM orders), 2) AS percentage
FROM orders
GROUP BY order_status
ORDER BY order_count DESC
"""
run_query(sql, "Order Status Distribution")


# Query 1.2: Payment Method Analysis
sql = """
SELECT 
    payment_type,
    COUNT(*) AS transaction_count,
    ROUND(SUM(payment_value), 2) AS total_value,
    ROUND(AVG(payment_value), 2) AS avg_transaction_value,
    ROUND(AVG(payment_installments), 1) AS avg_installments
FROM order_payments
GROUP BY payment_type
ORDER BY total_value DESC
"""
df = run_query(sql, "Payment Method Analysis")

# Visualization (if matplotlib available)
if USE_MATPLOTLIB and USE_PANDAS:
    fig, ax = plt.subplots(1, 2, figsize=(12, 4))
    ax[0].pie(df['transaction_count'], labels=df['payment_type'], autopct='%1.1f%%')
    ax[0].set_title('Transactions by Payment Type')
    ax[1].bar(df['payment_type'], df['total_value'])
    ax[1].set_title('Total Value by Payment Type')
    ax[1].set_ylabel('R$')
    plt.tight_layout()
    plt.savefig('payment_analysis.png')
    print("Saved visualization: payment_analysis.png")


# ============================================================================
# SECTION 2: MULTI-TABLE JOINS
# ============================================================================

section_header(2, "MULTI-TABLE JOINS")

# Query 2.1: Customer States with Revenue
sql = """
SELECT 
    c.customer_state,
    COUNT(DISTINCT o.order_id) AS total_orders,
    COUNT(DISTINCT c.customer_unique_id) AS unique_customers,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS total_revenue,
    ROUND(AVG(oi.price + oi.freight_value), 2) AS avg_order_value
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY total_revenue DESC
LIMIT 10
"""
run_query(sql, "Top 10 States by Revenue")


# Query 2.2: Product Category Performance
sql = """
SELECT 
    COALESCE(t.product_category_name_english, p.product_category_name, 'Unknown') AS category,
    COUNT(DISTINCT oi.order_id) AS orders,
    ROUND(SUM(oi.price), 2) AS revenue,
    ROUND(AVG(oi.price), 2) AS avg_price,
    ROUND(AVG(r.review_score), 2) AS avg_rating
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_translation t ON p.product_category_name = t.product_category_name
JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY category
HAVING orders >= 5
ORDER BY revenue DESC
LIMIT 10
"""
run_query(sql, "Top 10 Categories by Revenue")


# ============================================================================
# SECTION 3: WINDOW FUNCTIONS
# ============================================================================

section_header(3, "WINDOW FUNCTIONS")

# Query 3.1: Monthly Revenue with Running Total
sql = """
WITH monthly_revenue AS (
    SELECT 
        strftime('%Y-%m', o.order_purchase_timestamp) AS year_month,
        ROUND(SUM(oi.price), 2) AS monthly_revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY year_month
)
SELECT 
    year_month,
    monthly_revenue,
    SUM(monthly_revenue) OVER (ORDER BY year_month) AS cumulative_revenue,
    LAG(monthly_revenue, 1) OVER (ORDER BY year_month) AS prev_month,
    ROUND(
        (monthly_revenue - LAG(monthly_revenue, 1) OVER (ORDER BY year_month)) * 100.0 
        / NULLIF(LAG(monthly_revenue, 1) OVER (ORDER BY year_month), 0), 
    1) AS mom_growth_pct
FROM monthly_revenue
ORDER BY year_month
"""
df = run_query(sql, "Monthly Revenue with Running Total & MoM Growth")

# Visualization
if USE_MATPLOTLIB and USE_PANDAS and len(df) > 0:
    fig, ax = plt.subplots(figsize=(12, 5))
    ax.bar(df['year_month'], df['monthly_revenue'], alpha=0.7, label='Monthly Revenue')
    ax.plot(df['year_month'], df['cumulative_revenue'], 'r-o', label='Cumulative')
    ax.set_xlabel('Month')
    ax.set_ylabel('Revenue (R$)')
    ax.set_title('Revenue Trend with Cumulative Total')
    ax.legend()
    plt.xticks(rotation=45)
    plt.tight_layout()
    plt.savefig('revenue_trend.png')
    print("Saved visualization: revenue_trend.png")


# Query 3.2: Seller Ranking by Revenue
sql = """
WITH seller_revenue AS (
    SELECT 
        s.seller_id,
        s.seller_state,
        COUNT(DISTINCT oi.order_id) AS total_orders,
        ROUND(SUM(oi.price), 2) AS total_revenue
    FROM sellers s
    JOIN order_items oi ON s.seller_id = oi.seller_id
    GROUP BY s.seller_id, s.seller_state
)
SELECT 
    seller_id,
    seller_state,
    total_orders,
    total_revenue,
    RANK() OVER (ORDER BY total_revenue DESC) AS overall_rank,
    RANK() OVER (PARTITION BY seller_state ORDER BY total_revenue DESC) AS state_rank,
    NTILE(4) OVER (ORDER BY total_revenue) AS revenue_quartile
FROM seller_revenue
WHERE total_revenue > 0
ORDER BY overall_rank
LIMIT 15
"""
run_query(sql, "Top 15 Sellers with Rankings")


# ============================================================================
# SECTION 4: CTEs - CUSTOMER LIFETIME VALUE
# ============================================================================

section_header(4, "CTEs - CUSTOMER LIFETIME VALUE")

sql = """
WITH customer_metrics AS (
    SELECT 
        c.customer_unique_id,
        c.customer_state,
        COUNT(DISTINCT o.order_id) AS total_orders,
        ROUND(SUM(oi.price + oi.freight_value), 2) AS lifetime_value,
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
        WHEN lifetime_value >= 500 THEN '1. Platinum (500+)'
        WHEN lifetime_value >= 200 THEN '2. Gold (200-499)'
        WHEN lifetime_value >= 100 THEN '3. Silver (100-199)'
        ELSE '4. Bronze (<100)'
    END AS value_segment,
    COUNT(*) AS customer_count,
    ROUND(AVG(total_orders), 2) AS avg_orders,
    ROUND(AVG(lifetime_value), 2) AS avg_clv,
    ROUND(SUM(lifetime_value), 2) AS segment_total_value,
    ROUND(AVG(avg_review_given), 2) AS avg_satisfaction
FROM customer_metrics
GROUP BY value_segment
ORDER BY value_segment
"""
df = run_query(sql, "Customer Lifetime Value Segments")

# Visualization
if USE_MATPLOTLIB and USE_PANDAS and len(df) > 0:
    fig, ax = plt.subplots(1, 2, figsize=(12, 4))
    ax[0].bar(df['value_segment'], df['customer_count'])
    ax[0].set_title('Customers by Value Segment')
    ax[0].set_ylabel('Count')
    ax[0].tick_params(axis='x', rotation=45)
    ax[1].bar(df['value_segment'], df['segment_total_value'])
    ax[1].set_title('Total Revenue by Segment')
    ax[1].set_ylabel('R$')
    ax[1].tick_params(axis='x', rotation=45)
    plt.tight_layout()
    plt.savefig('clv_segments.png')
    print("Saved visualization: clv_segments.png")


# ============================================================================
# SECTION 5: DELIVERY ANALYSIS
# ============================================================================

section_header(5, "DELIVERY SPEED IMPACT ON REVIEWS")

sql = """
WITH delivery_analysis AS (
    SELECT 
        o.order_id,
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_purchase_timestamp) AS delivery_days,
        JULIANDAY(o.order_delivered_customer_date) - 
        JULIANDAY(o.order_estimated_delivery_date) AS days_vs_estimate,
        r.review_score
    FROM orders o
    JOIN order_reviews r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT 
    CASE 
        WHEN delivery_days <= 7 THEN '1. Fast (<=7 days)'
        WHEN delivery_days <= 14 THEN '2. Normal (8-14 days)'
        WHEN delivery_days <= 21 THEN '3. Slow (15-21 days)'
        ELSE '4. Very Slow (>21 days)'
    END AS delivery_speed,
    COUNT(*) AS orders,
    ROUND(AVG(review_score), 2) AS avg_review,
    SUM(CASE WHEN review_score >= 4 THEN 1 ELSE 0 END) AS positive_reviews,
    SUM(CASE WHEN review_score <= 2 THEN 1 ELSE 0 END) AS negative_reviews,
    ROUND(SUM(CASE WHEN days_vs_estimate <= 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1) AS on_time_pct
FROM delivery_analysis
GROUP BY delivery_speed
ORDER BY delivery_speed
"""
run_query(sql, "Delivery Speed Impact on Reviews")


# ============================================================================
# SECTION 6: QUERY OPTIMIZATION - EXPLAIN
# ============================================================================

section_header(6, "QUERY OPTIMIZATION - EXPLAIN EXAMPLE")

sql = """
EXPLAIN QUERY PLAN
SELECT * FROM orders 
WHERE order_status = 'delivered' 
AND order_purchase_timestamp >= '2018-01-01'
"""
print("Query Execution Plan:")
print("(Shows index usage for optimized queries)\n")
run_query(sql, "EXPLAIN QUERY PLAN")


# ============================================================================
# SUMMARY STATISTICS
# ============================================================================

section_header("", "DATABASE SUMMARY")

tables = ['orders', 'order_items', 'order_payments', 'order_reviews', 
          'customers', 'sellers', 'products', 'geolocation']

print("\nTable Row Counts:")
print("-" * 30)
for table in tables:
    cursor = conn.cursor()
    cursor.execute(f"SELECT COUNT(*) FROM {table}")
    count = cursor.fetchone()[0]
    print(f"  {table}: {count:,} rows")

print("\n" + "=" * 70)
conn.close()
print("\n✅ Script execution complete!")
print("   Database connection closed.")

if USE_MATPLOTLIB:
    print("\n   Visualizations saved as PNG files in current directory.")
