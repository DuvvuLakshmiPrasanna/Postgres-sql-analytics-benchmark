-- =============================================================================
-- cte_q1.sql
-- Query 1: 7-Day Rolling Average Revenue — CTE version
--
-- Strategy:
--   1. daily_revenue CTE: aggregates revenue per calendar day (last 90 days).
--   2. date_spine   CTE: guarantees a row for every day (even zero-revenue days).
--   3. rolling      CTE: self-joins the date_spine to collect the preceding
--                        6 days for each target day, then averages.
--
-- Note: This approach requires a range self-join on the date_spine, which is
-- more expensive than the single-pass window frame.  On PostgreSQL 12+, this
-- CTE is inlined (not materialized) because each sub-CTE is referenced once.
-- =============================================================================

WITH daily_revenue AS (
    -- Step 1: aggregate raw revenue per calendar day
    SELECT
        DATE(created_at AT TIME ZONE 'UTC')  AS day,
        ROUND(SUM(amount)::NUMERIC, 2)       AS daily_revenue
    FROM   orders
    WHERE  created_at >= (CURRENT_DATE - INTERVAL '89 days')
      AND  created_at <  (CURRENT_DATE + INTERVAL '1 day')
    GROUP  BY DATE(created_at AT TIME ZONE 'UTC')
),
date_spine AS (
    -- Step 2: generate a complete list of calendar days (no gaps)
    SELECT (CURRENT_DATE - s.d)::DATE AS day
    FROM   generate_series(0, 89) AS s(d)
),
spine_with_revenue AS (
    -- Step 3: left-join to fill missing days with 0
    SELECT
        ds.day,
        COALESCE(dr.daily_revenue, 0.00) AS daily_revenue
    FROM   date_spine  ds
    LEFT   JOIN daily_revenue dr ON dr.day = ds.day
),
rolling AS (
    -- Step 4: self-join to gather the 7-day window (current + 6 preceding)
    SELECT
        s1.day,
        s1.daily_revenue,
        ROUND(AVG(s2.daily_revenue)::NUMERIC, 2) AS rolling_7d_avg
    FROM   spine_with_revenue s1
    JOIN   spine_with_revenue s2
           ON  s2.day BETWEEN (s1.day - INTERVAL '6 days')::DATE AND s1.day
    GROUP  BY s1.day, s1.daily_revenue
)
SELECT
    day,
    daily_revenue,
    rolling_7d_avg
FROM   rolling
ORDER  BY day;
