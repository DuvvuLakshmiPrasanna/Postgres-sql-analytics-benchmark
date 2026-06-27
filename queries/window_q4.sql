-- =============================================================================
-- window_q4.sql
-- Query 4: Customer Churn Risk — WINDOW FUNCTION version
--
-- Strategy:
--   A user is "at risk" when their order count in the most recent 30 days is
--   lower than their order count in the 30 days prior to that.
--
--   Using LAG() to read the previous period's count in one pass:
--   1. Assign each order to either period 0 (last 30d) or period 1 (prev 30d).
--   2. Count orders per user per period.
--   3. Use LAG(order_count, 1) OVER (PARTITION BY user_id ORDER BY period DESC)
--      to bring the previous period's count into the current row.
--   4. Filter rows where the current count < the lagged count.
-- =============================================================================

WITH period_orders AS (
    SELECT
        user_id,
        CASE
            WHEN created_at >= (CURRENT_TIMESTAMP - INTERVAL '30 days') THEN 0
            ELSE 1
        END                         AS period,   -- 0 = recent, 1 = previous
        COUNT(*)::INT               AS order_count
    FROM   orders
    WHERE  created_at >= (CURRENT_TIMESTAMP - INTERVAL '60 days')
    GROUP  BY user_id, period
),
with_lag AS (
    SELECT
        user_id,
        period,
        order_count,
        LAG(order_count, 1) OVER (
            PARTITION BY user_id
            ORDER BY     period DESC     -- period 0 first, then 1 (lagging forward in time)
        )  AS prev_period_count
    FROM   period_orders
)
SELECT
    user_id,
    order_count  AS orders_last_30d,
    prev_period_count  AS orders_prev_30d
FROM   with_lag
WHERE  period = 0                             -- only show the "recent" row
  AND  prev_period_count IS NOT NULL          -- must have existed in previous period
  AND  order_count < prev_period_count        -- declining volume = at risk
ORDER  BY user_id;
