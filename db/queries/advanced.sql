-- Rank products by revenue.
WITH product_revenue AS (
    SELECT oi.product_id,
        SUM(oi.price) AS revenue
    FROM order_items oi
        JOIN orders o USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY oi.product_id
)
SELECT product_id,
    revenue,
    RANK() OVER (ORDER BY revenue DESC) AS revenue_rank
FROM product_revenue
ORDER BY revenue_rank
LIMIT BY 20;

-- Calculate monthly sales.
SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS sales_month,
    SUM(oi.price) AS monthly_sales
FROM order_items oi
JOIN orders o USING (order_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY sales_month
ORDER BY sales_month;

-- Identify each customer's most recent order.
WITH ranked AS (
    SELECT c.customer_unique_id,
        o.order_id,
        o.order_purchase_timestamp,
           ROW_NUMBER() OVER (
               PARTITION BY c.customer_unique_id
               ORDER BY o.order_purchase_timestamp DESC
           ) AS rn
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
)
SELECT customer_unique_id, order_id, order_purchase_timestamp
FROM ranked
WHERE rn = 1
ORDER BY order_purchase_timestamp DESC;

-- Calculate running revenue.
WITH daily_sales AS (
    SELECT 
        CAST(o.order_purchase_timestamp AS DATE) AS order_date,
        SUM(oi.price) AS daily_revenue
    FROM orders o
    JOIN order_items oi USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY CAST(o.order_purchase_timestamp AS DATE)
)
SELECT 
    order_date,
    daily_revenue,
    SUM(daily_revenue) OVER (ORDER BY order_date) AS running_total_revenue
FROM daily_sales
ORDER BY order_date;

-- Compare current-month sales with previous-month sales.
WITH monthly_sales AS (
    SELECT 
        DATE_TRUNC('month', o.order_purchase_timestamp) AS sales_month,
        SUM(oi.price) AS current_month_sales
    FROM orders o
    JOIN order_items oi USING(order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable') 
    GROUP BY 1
),
with_previous AS (
    SELECT sales_month,
           current_month_sales,
           LAG(current_month_sales) OVER (ORDER BY sales_month) AS previous_month_sales
    FROM monthly_sales
)

SELECT 
    sales_month,
    current_month_sales,
    previous_month_sales,
    current_month_sales - previous_month_sales AS sales_diff,
    ROUND(100.0 * (current_month_sales - previous_month_sales)
      / NULLIF(previous_month_sales, 0), 2) AS pct_change
FROM with_previous
ORDER BY sales_month DESC;

-- orders by status (GROUP BY)
SELECT order_status, COUNT(*) AS orders
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- 