-- =============================================================================
-- window_q2.sql
-- Query 2: Top-10 Spenders Per Cohort — WINDOW FUNCTION version
--
-- Strategy:
--   1. Aggregate lifetime spend per user.
--   2. RANK() partitioned by cohort_month, ordered by total_spend DESC.
--   3. Filter WHERE rank_in_cohort <= 10 in outer query.
--
-- DENSE_RANK() is used so tied users within a cohort do not skip rank numbers
-- (more useful for business reporting).
-- =============================================================================

WITH user_spend AS (
    SELECT
        u.user_id,
        u.cohort_month,
        COALESCE(ROUND(SUM(o.amount)::NUMERIC, 2), 0.00) AS total_spend
    FROM   users u
    LEFT   JOIN orders o ON o.user_id = u.user_id
    GROUP  BY u.user_id, u.cohort_month
),
ranked AS (
    SELECT
        cohort_month,
        user_id,
        total_spend,
        DENSE_RANK() OVER (
            PARTITION BY cohort_month
            ORDER BY     total_spend DESC
        )  AS rank_in_cohort
    FROM   user_spend
)
SELECT
    cohort_month,
    user_id,
    total_spend,
    rank_in_cohort
FROM   ranked
WHERE  rank_in_cohort <= 10
ORDER  BY cohort_month, rank_in_cohort;
