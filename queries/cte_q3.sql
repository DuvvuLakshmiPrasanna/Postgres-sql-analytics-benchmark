-- =============================================================================
-- cte_q3.sql
-- Query 3: First & Last Order Per User — CTE version
--
-- Strategy:
--   Rather than a self-join, use two separate CTEs each with DISTINCT ON to
--   retrieve the min/max row per user, then JOIN them.
--   UNION ALL + LIMIT is avoided because it can't guarantee stable results;
--   DISTINCT ON + ORDER BY is deterministic.
-- =============================================================================

WITH first_orders AS (
    -- Pick the earliest order per user (ORDER BY created_at ASC)
    SELECT DISTINCT ON (user_id)
        user_id,
        created_at  AS first_order_date,
        amount      AS first_order_amount
    FROM   orders
    ORDER  BY user_id, created_at ASC
),
last_orders AS (
    -- Pick the latest order per user (ORDER BY created_at DESC)
    SELECT DISTINCT ON (user_id)
        user_id,
        created_at  AS last_order_date,
        amount      AS last_order_amount
    FROM   orders
    ORDER  BY user_id, created_at DESC
)
SELECT
    f.user_id,
    f.first_order_date,
    l.last_order_date,
    f.first_order_amount,
    l.last_order_amount
FROM   first_orders f
JOIN   last_orders  l USING (user_id)
ORDER  BY f.user_id;
