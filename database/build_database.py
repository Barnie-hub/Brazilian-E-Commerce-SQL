#!/usr/bin/env python3
"""
SQL Portfolio Project: Database Builder
========================================
This script creates the SQLite database from the Brazilian E-Commerce CSV files.

Usage:
    python build_database.py

Requirements:
    - Python 3.7+
    - pandas (pip install pandas)
    - sqlite3 (built-in)
"""

import sqlite3
import pandas as pd
import os
from pathlib import Path

# Configuration
DATABASE_PATH = Path(__file__).parent / "ecommerce.db"
DATA_DIR = Path(__file__).parent.parent / "data" / "raw"
SCHEMA_PATH = Path(__file__).parent / "schema.sql"

# CSV file mappings (filename -> table name)
CSV_MAPPINGS = {
    "olist_geolocation_dataset.csv": "geolocation",
    "product_category_name_translation.csv": "product_category_translation",
    "olist_customers_dataset.csv": "customers",
    "olist_sellers_dataset.csv": "sellers",
    "olist_products_dataset.csv": "products",
    "olist_orders_dataset.csv": "orders",
    "olist_order_items_dataset.csv": "order_items",
    "olist_order_payments_dataset.csv": "order_payments",
    "olist_order_reviews_dataset.csv": "order_reviews",
}


def create_database():
    """Create the database and load all data."""
    print("=" * 60)
    print("Building Brazilian E-Commerce Database")
    print("=" * 60)
    
    # Remove existing database
    if DATABASE_PATH.exists():
        print(f"\n[INFO] Removing existing database: {DATABASE_PATH}")
        DATABASE_PATH.unlink()
    
    # Connect to database
    conn = sqlite3.connect(DATABASE_PATH)
    cursor = conn.cursor()
    
    # Disable foreign keys during loading (sampled data may have orphan references)
    cursor.execute("PRAGMA foreign_keys = OFF;")
    
    # Execute schema
    print(f"\n[STEP 1] Creating schema from: {SCHEMA_PATH}")
    with open(SCHEMA_PATH, 'r') as f:
        schema_sql = f.read()
    cursor.executescript(schema_sql)
    print("         Schema created successfully!")
    
    # Load data from CSV files
    print(f"\n[STEP 2] Loading data from CSV files...")
    
    for csv_file, table_name in CSV_MAPPINGS.items():
        csv_path = DATA_DIR / csv_file
        
        if not csv_path.exists():
            print(f"         [WARN] File not found: {csv_path}")
            continue
        
        try:
            # Read CSV with pandas
            df = pd.read_csv(csv_path, encoding='utf-8')
            
            # Handle the BOM in category translation file
            if 'product_category_name' in df.columns:
                df.columns = [c.replace('\ufeff', '') for c in df.columns]
            
            # Load to SQLite
            df.to_sql(table_name, conn, if_exists='append', index=False)
            
            print(f"         ✓ {table_name}: {len(df):,} rows loaded")
            
        except Exception as e:
            print(f"         [ERROR] {table_name}: {e}")
    
    # Verify data load
    print(f"\n[STEP 3] Verifying data load...")
    
    for table_name in CSV_MAPPINGS.values():
        cursor.execute(f"SELECT COUNT(*) FROM {table_name}")
        count = cursor.fetchone()[0]
        print(f"         {table_name}: {count:,} rows")
    
    # Run ANALYZE for query optimization
    print(f"\n[STEP 4] Running ANALYZE for query optimization...")
    cursor.execute("ANALYZE;")
    print("         Statistics updated!")
    
    # Commit and close
    conn.commit()
    conn.close()
    
    # Show file size
    size_mb = DATABASE_PATH.stat().st_size / (1024 * 1024)
    print(f"\n[COMPLETE] Database created: {DATABASE_PATH}")
    print(f"           Size: {size_mb:.2f} MB")
    print("=" * 60)


def test_queries():
    """Run a few test queries to verify the database."""
    print("\n[TEST] Running sample queries...")
    
    conn = sqlite3.connect(DATABASE_PATH)
    cursor = conn.cursor()
    
    # Test 1: Order status distribution
    cursor.execute("""
        SELECT order_status, COUNT(*) as count
        FROM orders
        GROUP BY order_status
        ORDER BY count DESC
    """)
    print("\nOrder Status Distribution:")
    for row in cursor.fetchall():
        print(f"  {row[0]}: {row[1]}")
    
    # Test 2: Top states by revenue
    cursor.execute("""
        SELECT c.customer_state, ROUND(SUM(oi.price), 2) as revenue
        FROM orders o
        JOIN customers c ON o.customer_id = c.customer_id
        JOIN order_items oi ON o.order_id = oi.order_id
        GROUP BY c.customer_state
        ORDER BY revenue DESC
        LIMIT 5
    """)
    print("\nTop 5 States by Revenue:")
    for row in cursor.fetchall():
        print(f"  {row[0]}: R${row[1]:,.2f}")
    
    # Test 3: Category count
    cursor.execute("""
        SELECT COUNT(DISTINCT product_category_name_english) 
        FROM product_category_translation
    """)
    print(f"\nUnique Product Categories: {cursor.fetchone()[0]}")
    
    conn.close()
    print("\n[TEST] All queries executed successfully!")


if __name__ == "__main__":
    create_database()
    test_queries()
