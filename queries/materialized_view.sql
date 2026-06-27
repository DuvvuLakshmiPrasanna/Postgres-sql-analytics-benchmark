-- =============================================================================
-- materialized_view.sql
-- Phase 5: Materialized View for 7-Day Rolling Revenue Average
--
-- Creates daily_revenue_stats MV and supporting refresh function.
-- =============================================================================

-- Drop and recreate for idempotency
DROP MATERIALIZED VIEW IF EXISTS daily_revenue_stats;

-- =============================================================================
-- Materialized View: daily_revenue_stats
-- Physically stores the result of the rolling-average computation.
-- READ: SELECT * FROM daily_revenue_stats  (sequential scan on ~90 rows)
-- WRITE: REFRESH MATERIALIZED VIEW daily_revenue_stats  (recalculates fully)
-- =============================================================================
CREATE MATERIALIZED VIEW daily_revenue_stats AS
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
ORDER  BY day
WITH DATA;

-- Index on the MV for efficient date-range reads
CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_daily_day
    ON daily_revenue_stats (day);

-- =============================================================================
-- Validate MV was created
-- =============================================================================
SELECT
    matviewname,
    ispopulated
FROM   pg_matviews
WHERE  matviewname = 'daily_revenue_stats';

-- =============================================================================
-- Sample refresh (run after inserting new orders):
--   REFRESH MATERIALIZED VIEW CONCURRENTLY daily_revenue_stats;
-- CONCURRENTLY requires a unique index (created above) and does not lock reads.
-- =============================================================================
