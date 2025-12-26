# Entity Relationship Diagram (ERD)

## Brazilian E-Commerce Database Schema

This document describes the database schema and relationships for the Olist e-commerce platform.

---

## ERD Diagram (Mermaid)

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : places
    ORDERS ||--|{ ORDER_ITEMS : contains
    ORDERS ||--o{ ORDER_PAYMENTS : has
    ORDERS ||--o| ORDER_REVIEWS : receives
    PRODUCTS ||--o{ ORDER_ITEMS : "is sold in"
    SELLERS ||--o{ ORDER_ITEMS : fulfills
    PRODUCTS }o--|| PRODUCT_CATEGORY_TRANSLATION : "translates to"
    GEOLOCATION }o--o{ CUSTOMERS : "located in"
    GEOLOCATION }o--o{ SELLERS : "located in"
    
    CUSTOMERS {
        string customer_id PK
        string customer_unique_id
        integer customer_zip_code_prefix
        string customer_city
        string customer_state
    }
    
    ORDERS {
        string order_id PK
        string customer_id FK
        string order_status
        datetime order_purchase_timestamp
        datetime order_approved_at
        datetime order_delivered_carrier_date
        datetime order_delivered_customer_date
        datetime order_estimated_delivery_date
    }
    
    ORDER_ITEMS {
        string order_id PK,FK
        integer order_item_id PK
        string product_id FK
        string seller_id FK
        datetime shipping_limit_date
        real price
        real freight_value
    }
    
    ORDER_PAYMENTS {
        string order_id PK,FK
        integer payment_sequential PK
        string payment_type
        integer payment_installments
        real payment_value
    }
    
    ORDER_REVIEWS {
        string review_id PK
        string order_id FK
        integer review_score
        string review_comment_title
        string review_comment_message
        datetime review_creation_date
        datetime review_answer_timestamp
    }
    
    PRODUCTS {
        string product_id PK
        string product_category_name FK
        real product_name_lenght
        real product_description_lenght
        real product_photos_qty
        integer product_weight_g
        integer product_length_cm
        integer product_height_cm
        integer product_width_cm
    }
    
    SELLERS {
        string seller_id PK
        integer seller_zip_code_prefix
        string seller_city
        string seller_state
    }
    
    PRODUCT_CATEGORY_TRANSLATION {
        string product_category_name PK
        string product_category_name_english
    }
    
    GEOLOCATION {
        integer geolocation_zip_code_prefix
        real geolocation_lat
        real geolocation_lng
        string geolocation_city
        string geolocation_state
    }
```

---

## Schema Overview

### Central Fact Table: ORDERS

The **orders** table is the heart of the data model. Every order connects to:
- One **customer** (who placed it)
- One or more **order_items** (what was purchased)
- Zero or more **payments** (how it was paid)
- Zero or one **review** (customer feedback)

### Dimension Tables

| Table | Purpose | Key Relationships |
|-------|---------|-------------------|
| **customers** | Customer demographics & location | Links to orders via customer_id |
| **sellers** | Merchant information | Links to order_items via seller_id |
| **products** | Product catalog | Links to order_items via product_id |
| **geolocation** | Geographic coordinates | Links via zip_code_prefix |
| **product_category_translation** | Portuguese→English mapping | Links to products |

### Transaction Tables

| Table | Purpose | Key Fields |
|-------|---------|------------|
| **order_items** | Line-item details | price, freight_value, seller_id |
| **order_payments** | Payment records | payment_type, installments |
| **order_reviews** | Customer satisfaction | review_score (1-5) |

---

## Key Relationships Explained

### Customer Identification

```
customer_id (unique per order session)
    └── customer_unique_id (unique per actual person)
```

A single person can have multiple `customer_id` values across different order sessions, but they share the same `customer_unique_id`. Use `customer_unique_id` for:
- Repeat purchase analysis
- Customer lifetime value
- Retention metrics

### Order → Items → Sellers

```
Order (order_id)
    ├── Item 1 → Seller A
    ├── Item 2 → Seller B  (different sellers per item!)
    └── Item 3 → Seller A
```

This is a **marketplace model** where:
- Each order can have items from multiple sellers
- Each item has its own freight calculation
- Sellers are responsible for shipping to carrier

### Payment Structure

```
Order
    ├── Payment 1 (credit_card, 8 installments, R$80)
    └── Payment 2 (voucher, 1 installment, R$20)
```

Orders can have **split payments**:
- Multiple payment methods combined
- `payment_sequential` tracks the order

---

## Cardinality Summary

| Relationship | Type | Notes |
|--------------|------|-------|
| Customer → Orders | 1:N | One customer, many orders |
| Order → Items | 1:N | One order, many items |
| Order → Payments | 1:N | Split payments possible |
| Order → Review | 1:0..1 | Optional, max one review |
| Product → Items | 1:N | Same product in many orders |
| Seller → Items | 1:N | Seller fulfills many items |
| Category → Products | 1:N | One category, many products |

---

## Index Strategy by Table

### Orders Table
```sql
-- Primary queries: status filtering, date ranges, customer lookup
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(order_status);
CREATE INDEX idx_orders_status_date ON orders(order_status, order_purchase_timestamp);
```

### Order Items Table
```sql
-- Supports joins and seller/product analysis
CREATE INDEX idx_items_order ON order_items(order_id);
CREATE INDEX idx_items_product ON order_items(product_id);
CREATE INDEX idx_items_seller ON order_items(seller_id);
```

### Customers Table
```sql
-- Geographic and identity lookups
CREATE INDEX idx_cust_unique ON customers(customer_unique_id);
CREATE INDEX idx_cust_state ON customers(customer_state);
```

---

## Data Flow Diagram

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│  CUSTOMER   │────>│   ORDER     │<────│   SELLER    │
│  (buyer)    │     │  (central)  │     │ (fulfills)  │
└─────────────┘     └──────┬──────┘     └─────────────┘
                          │
         ┌────────────────┼────────────────┐
         │                │                │
         v                v                v
  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐
  │ ORDER_ITEMS  │ │ORDER_PAYMENTS│ │ORDER_REVIEWS │
  │ (what/how    │ │ (payment     │ │ (feedback)   │
  │  much)       │ │  method)     │ │              │
  └──────┬───────┘ └──────────────┘ └──────────────┘
         │
         v
  ┌──────────────┐
  │   PRODUCTS   │
  │  (catalog)   │
  └──────────────┘
```

---

## Notes for Analysts

1. **Always use customer_unique_id** for customer-level analysis
2. **Join orders→items first** for revenue calculations
3. **Sum(price + freight_value)** = total customer payment
4. **filter order_status = 'delivered'** for completed transactions
5. **Left join reviews** - not all orders have reviews
