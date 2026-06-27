-- =============================================================================
-- cte_q4.sql
-- Query 4: Customer Churn Risk — CTE version
--
-- Strategy:
--   Calculate two temporal "buckets" independently, then JOIN and compare.
--   This is the natural CTE approach: isolate each business period as a named
--   logical step and combine at the end.
-- =============================================================================

WITH recent_30d AS (
    -- Orders placed in the LAST 30 days
    SELECT
        user_id,
        COUNT(*)::INT AS orders_last_30d
    FROM   orders
    WHERE  created_at >= (CURRENT_TIMESTAMP - INTERVAL '30 days')
    GROUP  BY user_id
),
prev_30d AS (
    -- Orders placed in the 30-DAY PERIOD BEFORE that
    SELECT
        user_id,
        COUNT(*)::INT AS orders_prev_30d
    FROM   orders
    WHERE  created_at >= (CURRENT_TIMESTAMP - INTERVAL '60 days')
      AND  created_at <  (CURRENT_TIMESTAMP - INTERVAL '30 days')
    GROUP  BY user_id
)
SELECT
    r.user_id,
    r.orders_last_30d,
    p.orders_prev_30d
FROM   recent_30d r
JOIN   prev_30d   p ON p.user_id = r.user_id
WHERE  r.orders_last_30d < p.orders_prev_30d    -- declining = at risk
ORDER  BY r.user_id;
