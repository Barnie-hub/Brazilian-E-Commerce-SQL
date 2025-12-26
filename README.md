# SQL Mastery — E-Commerce Database Design & Complex Queries

[![SQL](https://img.shields.io/badge/SQL-SQLite-blue)](https://www.sqlite.org/)
[![Dataset](https://img.shields.io/badge/Dataset-Kaggle-20BEFF)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

A comprehensive SQL portfolio project demonstrating database design, complex querying, and analytical skills using the Brazilian E-Commerce Public Dataset from Olist.

![Project Banner](docs/erd_diagram.png)

---

## 📋 Table of Contents

- [Project Overview](#-project-overview)
- [Dataset](#-dataset)
- [Project Structure](#-project-structure)
- [Skills Demonstrated](#-skills-demonstrated)
- [Getting Started](#-getting-started)
- [Query Highlights](#-query-highlights)
- [Business Questions Answered](#-business-questions-answered)
- [ERD Diagram](#-erd-diagram)
- [Optimization Techniques](#-optimization-techniques)

---

## 🎯 Project Overview

This portfolio project showcases advanced SQL skills through real-world e-commerce data analysis. The project includes:

- **Normalized database schema** with proper relationships and constraints
- **25+ queries** of increasing complexity organized by skill level
- **Window functions** for running totals, rankings, and moving averages
- **CTEs** for readable, maintainable complex logic
- **Query optimization** with EXPLAIN analysis and strategic indexing
- **Business analytics** answering real commercial questions

---

## 📊 Dataset

**Source:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

This dataset contains information on **100,000+ orders** from 2016-2018 made at multiple marketplaces in Brazil. It includes:

| Table | Description | Rows |
|-------|-------------|------|
| orders | Central order information | 1,000 |
| order_items | Products in each order | 1,000 |
| order_payments | Payment transactions | 1,000 |
| order_reviews | Customer feedback | 1,000 |
| customers | Customer demographics | 1,000 |
| sellers | Merchant information | 1,000 |
| products | Product catalog | 1,000 |
| geolocation | Brazilian zip coordinates | 1,000 |
| product_category_translation | PT→EN mapping | 71 |

*Note: Sample of 1,000 rows per table for portfolio demonstration*

---

## 📁 Project Structure

```
project-03-sql-portfolio/
│
├── data/
│   └── raw/                          # CSV source files
│
├── database/
│   ├── schema.sql                    # Database schema with constraints
│   ├── seed_data.sql                 # Data loading script
│   ├── build_database.py             # Python database builder
│   └── ecommerce.db                  # SQLite database (generated)
│
├── queries/
│   ├── 01_basic_selects.sql          # Foundational queries
│   ├── 02_joins_and_subqueries.sql   # Multi-table analysis
│   ├── 03_aggregations_grouping.sql  # Business metrics
│   ├── 04_window_functions.sql       # Advanced analytics
│   ├── 05_ctes_recursive.sql         # Complex logic patterns
│   └── 06_optimization_indexes.sql   # Performance tuning
│
├── notebooks/
│   └── query_demonstrations.ipynb    # Interactive examples
│
├── docs/
│   ├── erd_diagram.md               # Entity-relationship documentation
│   └── query_explanations.md        # Business context guide
│
├── README.md                         # This file
└── requirements.txt                  # Python dependencies
```

---

## 🛠 Skills Demonstrated

### SQL Fundamentals
- ✅ SELECT, WHERE, ORDER BY, LIMIT
- ✅ Aggregations (COUNT, SUM, AVG, MIN, MAX)
- ✅ GROUP BY with HAVING
- ✅ NULL handling with COALESCE

### Intermediate SQL
- ✅ INNER, LEFT, CROSS JOINs
- ✅ Self-joins for basket analysis
- ✅ Subqueries (scalar, correlated)
- ✅ CASE statements for conditional logic

### Advanced SQL
- ✅ **Window Functions**: ROW_NUMBER, RANK, DENSE_RANK
- ✅ **Running Calculations**: SUM() OVER, AVG() OVER
- ✅ **Moving Averages**: ROWS BETWEEN
- ✅ **LAG/LEAD** for period comparisons
- ✅ **NTILE** for percentile analysis

### Expert SQL
- ✅ Multi-level CTEs for complex pipelines
- ✅ RFM customer segmentation
- ✅ Cohort retention analysis
- ✅ Product affinity (market basket)
- ✅ EXPLAIN query plan analysis
- ✅ Strategic index design

---

## 🚀 Getting Started

### Prerequisites

- Python 3.7+ (for database builder)
- SQLite3 (built-in with Python)
- pandas library

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/yourusername/sql-portfolio.git
   cd sql-portfolio
   ```

2. **Install dependencies**
   ```bash
   pip install -r requirements.txt
   ```

3. **Copy data files**
   ```bash
   # Copy your CSV files to data/raw/
   cp /path/to/csv/files/*.csv data/raw/
   ```

4. **Build the database**
   ```bash
   cd database
   python build_database.py
   ```

5. **Run queries**
   ```bash
   sqlite3 database/ecommerce.db < queries/01_basic_selects.sql
   ```

### Quick Test

```bash
# Connect to database
sqlite3 database/ecommerce.db

# Run a sample query
SELECT order_status, COUNT(*) FROM orders GROUP BY order_status;
```

---

## 💡 Query Highlights

### 1. Customer Lifetime Value Segmentation
```sql
-- Segments customers into Platinum/Gold/Silver/Bronze based on spend
WITH customer_metrics AS (
    SELECT customer_unique_id,
           SUM(price + freight_value) AS lifetime_value
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY customer_unique_id
)
SELECT 
    CASE 
        WHEN lifetime_value >= 500 THEN 'Platinum'
        WHEN lifetime_value >= 200 THEN 'Gold'
        ELSE 'Silver'
    END AS segment,
    COUNT(*) AS customers
FROM customer_metrics
GROUP BY segment;
```

### 2. Running Revenue with Month-over-Month Growth
```sql
-- Tracks cumulative revenue and calculates MoM growth rate
SELECT 
    year_month,
    monthly_revenue,
    SUM(monthly_revenue) OVER (ORDER BY year_month) AS cumulative_revenue,
    LAG(monthly_revenue) OVER (ORDER BY year_month) AS prev_month,
    ROUND((monthly_revenue - LAG(monthly_revenue) OVER (ORDER BY year_month)) 
          * 100.0 / LAG(monthly_revenue) OVER (ORDER BY year_month), 1) AS mom_growth
FROM monthly_revenue;
```

### 3. RFM Analysis (Recency, Frequency, Monetary)
```sql
-- Classic marketing segmentation identifying Champions, At Risk, etc.
SELECT customer_segment, COUNT(*) AS customers,
       AVG(total_spend) AS avg_spend
FROM (
    SELECT *,
           CASE 
               WHEN r >= 4 AND f >= 4 AND m >= 4 THEN 'Champions'
               WHEN r <= 2 AND f <= 2 THEN 'At Risk'
               ELSE 'Average'
           END AS customer_segment
    FROM rfm_scores
) 
GROUP BY customer_segment;
```

---

## 📈 Business Questions Answered

| Question | Query File | Key Insight |
|----------|------------|-------------|
| What's our order fulfillment rate? | 01_basic | 96% delivered, 2% canceled |
| Which states generate most revenue? | 02_joins | SP accounts for 40% of revenue |
| How has revenue grown over time? | 03_aggregations | 120% YoY growth in 2017-2018 |
| Who are our best customers? | 05_ctes | RFM identifies 8% as "Champions" |
| What products sell together? | 05_ctes | Furniture + decor have 3.2x lift |
| Are deliveries meeting SLAs? | 03_aggregations | 92% on-time delivery rate |
| Which sellers need attention? | 04_window | Bottom quartile has <3.5 rating |

---

## 🗺 ERD Diagram

```
┌─────────────┐       ┌─────────────┐       ┌─────────────┐
│  CUSTOMERS  │──────>│   ORDERS    │<──────│   SELLERS   │
└─────────────┘   1:N └──────┬──────┘ N:1   └─────────────┘
                             │
           ┌─────────────────┼─────────────────┐
           │ 1:N             │ 1:N             │ 1:0..1
           v                 v                 v
    ┌────────────┐    ┌────────────┐    ┌────────────┐
    │ORDER_ITEMS │    │  PAYMENTS  │    │  REVIEWS   │
    └─────┬──────┘    └────────────┘    └────────────┘
          │ N:1
          v
    ┌────────────┐
    │  PRODUCTS  │
    └────────────┘
```

[Full ERD Documentation](docs/erd_diagram.md)

---

## ⚡ Optimization Techniques

### Index Strategy

```sql
-- Composite index for filtered date queries
CREATE INDEX idx_orders_status_date 
ON orders(order_status, order_purchase_timestamp);

-- Covering indexes for frequent lookups
CREATE INDEX idx_cust_state ON customers(customer_state);
```

### Query Plan Analysis

```sql
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE order_status = 'delivered';
-- Result: SEARCH orders USING INDEX idx_orders_status
```

### Performance Tips Used

1. **Filter early** - Apply WHERE before JOINs
2. **Index JOIN columns** - All FK columns indexed
3. **Avoid SELECT *** - Request only needed columns
4. **Use CTEs** - Improve readability and plan caching
5. **Run ANALYZE** - Keep statistics current

---

## 📚 Further Reading

- [SQLite Documentation](https://www.sqlite.org/docs.html)
- [Kaggle Dataset Page](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
- [Window Functions Guide](https://mode.com/sql-tutorial/sql-window-functions/)

---

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## 🤝 Connect

- **LinkedIn:** [Your Profile]
- **GitHub:** [Your GitHub]
- **Email:** your.email@example.com

---

*Built with ❤️ to demonstrate SQL mastery for data analytics and engineering roles.*
