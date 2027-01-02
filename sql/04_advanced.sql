USE ROLE PIPELINE_ROLE; USE WAREHOUSE PIPELINE_WH; USE SCHEMA ECOMMERCE.RAW;

-- 1. Top 20 products by revenue (QUALIFY replaces LIMIT and the outer filter)
WITH product_revenue AS (
    SELECT oi.product_id, SUM(oi.price) AS revenue
    FROM ORDER_ITEMS oi
    JOIN ORDERS o USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY oi.product_id
)
SELECT product_id, revenue,
       RANK() OVER (ORDER BY revenue DESC) AS revenue_rank
FROM product_revenue
QUALIFY revenue_rank <= 20
ORDER BY revenue_rank;

-- 2. Monthly sales
SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS sales_month,
       SUM(oi.price) AS monthly_sales
FROM ORDER_ITEMS oi
JOIN ORDERS o USING (order_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY sales_month
ORDER BY sales_month;

-- 3. Each customer's most recent order (QUALIFY replaces the ranked CTE)
SELECT c.customer_unique_id, o.order_id, o.order_purchase_timestamp
FROM ORDERS o
JOIN CUSTOMERS c USING (customer_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY c.customer_unique_id
    ORDER BY o.order_purchase_timestamp DESC) = 1
ORDER BY o.order_purchase_timestamp DESC;

-- 4. Running revenue
WITH daily_sales AS (
    SELECT o.order_purchase_timestamp::DATE AS order_date,
           SUM(oi.price) AS daily_revenue
    FROM ORDERS o
    JOIN ORDER_ITEMS oi USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY 1
)
SELECT order_date, daily_revenue,
       SUM(daily_revenue) OVER (ORDER BY order_date) AS running_total_revenue
FROM daily_sales
ORDER BY order_date;

-- 5. Month-over-month change
WITH monthly_sales AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS sales_month,
           SUM(oi.price) AS current_month_sales
    FROM ORDERS o
    JOIN ORDER_ITEMS oi USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY 1
),
with_previous AS (
    SELECT sales_month, current_month_sales,
           LAG(current_month_sales) OVER (ORDER BY sales_month) AS previous_month_sales
    FROM monthly_sales
)
SELECT sales_month, current_month_sales, previous_month_sales,
       current_month_sales - previous_month_sales AS sales_diff,
       ROUND(100.0 * (current_month_sales - previous_month_sales)
             / NULLIF(previous_month_sales, 0), 2) AS pct_change
FROM with_previous
ORDER BY sales_month DESC;

-- 6. Orders by status
SELECT order_status, COUNT(*) AS orders
FROM ORDERS
GROUP BY order_status
ORDER BY orders DESC;

-- CHECKS (compare with Postgres)
-- total revenue: expect 13,494,400.74 (= sum of query 2 = last running_total in query 4)
SELECT SUM(oi.price) FROM ORDER_ITEMS oi JOIN ORDERS o USING (order_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable');
-- query 3 row count: must equal this
SELECT COUNT(DISTINCT c.customer_unique_id)
FROM ORDERS o JOIN CUSTOMERS c USING (customer_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable');