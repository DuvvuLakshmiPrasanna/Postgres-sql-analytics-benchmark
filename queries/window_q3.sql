-- =============================================================================
-- window_q3.sql
-- Query 3: First & Last Order Per User — WINDOW FUNCTION version
--
-- Strategy:
--   FIRST_VALUE and LAST_VALUE over a window partitioned by user_id, ordered
--   by created_at.  The LAST_VALUE frame must be explicitly set to
--   ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING, because the
--   default frame ends at CURRENT ROW, making LAST_VALUE misleading.
--
-- DISTINCT ON is used to collapse the per-row results to one row per user.
-- No self-joins are used.
-- =============================================================================

SELECT DISTINCT ON (user_id)
    user_id,
    FIRST_VALUE(created_at) OVER w  AS first_order_date,
    LAST_VALUE(created_at)  OVER w  AS last_order_date,
    FIRST_VALUE(amount)     OVER w  AS first_order_amount,
    LAST_VALUE(amount)      OVER w  AS last_order_amount
FROM   orders
WINDOW w AS (
    PARTITION BY user_id
    ORDER BY     created_at
    ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
)
ORDER  BY user_id;
