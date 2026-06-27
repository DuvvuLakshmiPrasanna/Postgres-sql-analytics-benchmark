-- =============================================================================
-- window_q1.sql
-- Query 1: 7-Day Rolling Average Revenue — WINDOW FUNCTION version
--
-- Strategy:
--   1. Aggregate daily revenue with GROUP BY + date_trunc.
--   2. Apply AVG() as a window function over a frame of 6 PRECEDING rows.
--
-- The ROWS BETWEEN 6 PRECEDING AND CURRENT ROW frame is evaluated after
-- the ORDER BY day sort.  With the index idx_orders_created_at, the planner
-- can avoid a disk-sort and perform an index-only scan.
-- =============================================================================

WITH daily AS (
    SELECT
        DATE(created_at AT TIME ZONE 'UTC')  AS day,
        ROUND(SUM(amount)::NUMERIC, 2)       AS daily_revenue
    FROM   orders
    WHERE  created_at >= (CURRENT_DATE - INTERVAL '89 days')
      AND  created_at <  (CURRENT_DATE + INTERVAL '1 day')
    GROUP  BY DATE(created_at AT TIME ZONE 'UTC')
)
SELECT
    day,
    daily_revenue,
    ROUND(
        AVG(daily_revenue) OVER (
            ORDER BY day
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )::NUMERIC,
        2
    )  AS rolling_7d_avg
FROM   daily
ORDER  BY day;
