-- =============================================================================
-- cte_q2.sql
-- Query 2: Top-10 Spenders Per Cohort — CTE version
--
-- Strategy:
--   1. user_spend CTE: aggregates lifetime total per user (joined with cohort).
--   2. cohort_totals CTE: for each cohort, find the 10th-highest spend threshold
--      using a LATERAL subquery.
--   3. Join to filter only users at or above the cohort threshold.
--   4. Assign row_number() as rank_in_cohort for final ordering.
--
-- Note: Using LATERAL JOIN avoids the need for a correlated sub-select per row.
-- This CTE is MATERIALIZED (AS MATERIALIZED) because user_spend is referenced
-- twice, making materializing it once more efficient.
-- =============================================================================

WITH user_spend AS MATERIALIZED (
    -- Step 1: lifetime spend per user + cohort
    SELECT
        u.user_id,
        u.cohort_month,
        COALESCE(ROUND(SUM(o.amount)::NUMERIC, 2), 0.00) AS total_spend
    FROM   users u
    LEFT   JOIN orders o ON o.user_id = u.user_id
    GROUP  BY u.user_id, u.cohort_month
),
cohorts AS (
    -- Step 2: distinct cohort months
    SELECT DISTINCT cohort_month FROM user_spend
),
top_per_cohort AS (
    -- Step 3: for each cohort, pick top 10 via LATERAL
    SELECT
        c.cohort_month,
        top10.user_id,
        top10.total_spend,
        ROW_NUMBER() OVER (
            PARTITION BY c.cohort_month
            ORDER BY     top10.total_spend DESC
        ) AS rank_in_cohort
    FROM   cohorts c
    CROSS  JOIN LATERAL (
        SELECT user_id, total_spend
        FROM   user_spend us
        WHERE  us.cohort_month = c.cohort_month
        ORDER  BY total_spend DESC
        LIMIT  10
    ) top10
)
SELECT
    cohort_month,
    user_id,
    total_spend,
    rank_in_cohort
FROM   top_per_cohort
ORDER  BY cohort_month, rank_in_cohort;
