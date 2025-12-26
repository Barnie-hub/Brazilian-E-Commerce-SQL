# Query Explanations Guide

## Business Context & SQL Logic Documentation

This document explains the business context and SQL logic behind each query in this portfolio project.

---

## Table of Contents

1. [Basic Selects (01_basic_selects.sql)](#basic-selects)
2. [JOINs and Subqueries (02_joins_and_subqueries.sql)](#joins-and-subqueries)
3. [Aggregations and Grouping (03_aggregations_grouping.sql)](#aggregations-and-grouping)
4. [Window Functions (04_window_functions.sql)](#window-functions)
5. [CTEs and Complex Logic (05_ctes_recursive.sql)](#ctes-and-complex-logic)
6. [Optimization and Indexes (06_optimization_indexes.sql)](#optimization-and-indexes)

---

## Basic Selects

### Query 1: Order Status Distribution

**Business Question:** What is the breakdown of orders by status?

**Why It Matters:**
- Healthy marketplaces have >90% delivered orders
- High canceled rates indicate payment or inventory issues
- "Unavailable" status suggests seller problems

**SQL Concepts:**
- `COUNT(*)` - Counts all rows in each group
- `GROUP BY` - Aggregates by unique status values
- Subquery for percentage calculation

---

### Query 2: Top Cities by Customer Count

**Business Question:** Where are our customers concentrated?

**Why It Matters:**
- Guides warehouse placement decisions
- Informs regional marketing spend
- Helps prioritize delivery partnerships

**SQL Concepts:**
- `COUNT(DISTINCT)` - Counts unique customers (avoids double-counting repeat buyers)
- `LIMIT` - Restricts to top 10 results

---

## JOINs and Subqueries

### Query 1: Complete Order Details

**Business Question:** Get full order context for analysis

**Why It Matters:**
- Creates denormalized datasets for BI tools
- Enables cross-dimensional analysis
- Foundation for most business reporting

**SQL Concepts:**
- `INNER JOIN` - Returns only matching rows
- `LEFT JOIN` - Keeps all orders even without reviews/payments
- Multiple table joins following the star schema

---

### Query 4: Products Ordered Together (Basket Analysis)

**Business Question:** What products are frequently bought together?

**Why It Matters:**
- Powers "Customers also bought" recommendations
- Enables bundle pricing strategies
- Identifies cross-sell opportunities

**SQL Concepts:**
- **Self-join** on order_items table
- `a.product_id < b.product_id` prevents duplicate pairs
- `HAVING` filters for meaningful co-occurrence counts

---

## Aggregations and Grouping

### Query 3: Customer Lifetime Value Segments

**Business Question:** How do we segment customers by value?

**Why It Matters:**
- Enables tiered loyalty programs
- Guides marketing spend allocation
- Prioritizes retention efforts

**SQL Concepts:**
- **CTE (WITH clause)** for readability
- Multiple aggregations per customer
- `CASE` statement for segment assignment
- `customer_unique_id` tracks real people across sessions

---

### Query 5: Time-to-Delivery Analysis

**Business Question:** How does delivery time vary by destination?

**Why It Matters:**
- Sets realistic customer expectations
- Identifies logistics bottlenecks
- Measures carrier performance

**SQL Concepts:**
- `JULIANDAY()` for date arithmetic in SQLite
- Multiple `SUM(CASE...)` for bucket counting
- `HAVING` filters for statistical significance

---

## Window Functions

### Query 2: Cumulative Revenue (Running Total)

**Business Question:** Track cumulative revenue growth over time

**Why It Matters:**
- Tracks progress to annual targets
- Visualizes growth trajectory
- Enables YTD comparisons

**SQL Concepts:**
```sql
SUM(value) OVER (ORDER BY date)
```
- Window function accumulates values
- `ORDER BY` determines accumulation sequence
- Result: each row shows total up to that point

---

### Query 4: Month-over-Month Growth Rate

**Business Question:** Calculate revenue growth rate between periods

**Why It Matters:**
- Tracks business momentum
- Identifies acceleration/deceleration
- Compares to growth targets

**SQL Concepts:**
```sql
LAG(revenue, 1) OVER (ORDER BY month)
```
- `LAG()` accesses previous row's value
- Second parameter (1) specifies offset
- Growth rate = (current - previous) / previous × 100

---

### Query 5: Customer Order Sequence

**Business Question:** Track each customer's order history progression

**Why It Matters:**
- Analyzes first order vs. repeat behavior
- Calculates time between purchases
- Tracks value progression over time

**SQL Concepts:**
```sql
ROW_NUMBER() OVER (PARTITION BY customer ORDER BY date)
```
- `PARTITION BY` restarts numbering per customer
- `ORDER BY` determines sequence
- Combined with `LAG()` calculates days between orders

---

## CTEs and Complex Logic

### Query 1: RFM Analysis

**Business Question:** Segment customers using RFM methodology

**Why It Matters:**
- Classic marketing segmentation
- Identifies "Champions" (best customers)
- Flags "At Risk" customers for retention

**SQL Concepts:**
- Multi-CTE pipeline (4 CTEs building on each other)
- `NTILE(5)` divides customers into quintiles
- Composite segment logic combining R, F, M scores

**RFM Explained:**
- **Recency**: Days since last purchase (lower = better)
- **Frequency**: Number of orders (higher = better)
- **Monetary**: Total spend (higher = better)

---

### Query 2: Cohort Retention Analysis

**Business Question:** How well do we retain customers from each cohort?

**Why It Matters:**
- Measures customer stickiness
- Compares acquisition channel quality
- Tracks retention improvements over time

**SQL Concepts:**
- First-order identification per customer
- Date arithmetic for "months since first"
- Pivot-style output using MAX(CASE...)

---

### Query 5: Product Affinity Analysis

**Business Question:** What products have strong purchase correlation?

**Why It Matters:**
- Powers recommendation engines
- Guides cross-sell strategies
- Identifies bundle opportunities

**Metrics Calculated:**
- **Support**: % of orders containing both products
- **Confidence**: P(B|A) - probability of B given A
- **Lift**: Observed / Expected co-occurrence (>1 = positive affinity)

---

## Optimization and Indexes

### Index Strategy Principles

**Column Selection:**
1. Index columns in WHERE clauses
2. Index columns in JOIN conditions
3. Index columns in ORDER BY (if large result sets)

**Composite Index Order:**
```sql
CREATE INDEX idx_orders_status_date 
ON orders(order_status, order_purchase_timestamp);
```
- Put equality columns first (order_status = 'delivered')
- Put range columns last (date >= '2018-01-01')

**When to Avoid Indexes:**
- Very small tables (<1000 rows)
- Frequently updated columns
- Low selectivity columns (e.g., boolean with 50/50 split)

---

### EXPLAIN QUERY PLAN Reading

**Good Signs:**
- `SEARCH ... USING INDEX` = efficient lookup
- `USING COVERING INDEX` = all data from index

**Warning Signs:**
- `SCAN` = full table scan (okay for small tables)
- `TEMP B-TREE` = sorting in memory (okay if needed)

---

## Performance Tips Summary

1. **Filter early**: Apply WHERE before JOINs when possible
2. **Use indexes**: Ensure JOIN columns are indexed
3. **Avoid SELECT ***: Request only needed columns
4. **Limit wisely**: Use LIMIT for exploratory queries
5. **Run ANALYZE**: Keep statistics current
6. **Test with EXPLAIN**: Verify index usage

---

## Query Complexity Reference

| Level | Techniques | Use Case |
|-------|------------|----------|
| Basic | SELECT, WHERE, GROUP BY | Simple reports |
| Intermediate | JOINs, Subqueries | Multi-table analysis |
| Advanced | Window Functions, CTEs | Time series, rankings |
| Expert | Optimization, EXPLAIN | Production systems |

---

*This documentation accompanies the SQL Portfolio Project demonstrating e-commerce database analysis.*
