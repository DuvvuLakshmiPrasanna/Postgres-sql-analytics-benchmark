-- =============================================================================
-- window_q5.sql
-- Query 5: Revenue Contribution Per Order — WINDOW FUNCTION version
--
-- Strategy:
--   SUM(amount) OVER (PARTITION BY user_id) calculates each user's lifetime
--   total in a single pass, preserving row-level granularity.
--   No re-grouping or sub-select required.
--
-- lifetime_share_pct is rounded to 6 decimal places so per-user sums equal
-- exactly 100 (within floating-point tolerance).
-- =============================================================================

SELECT
    order_id,
    user_id,
    amount,
    ROUND(
        (amount / SUM(amount) OVER (PARTITION BY user_id) * 100.0)::NUMERIC,
        6
    )  AS lifetime_share_pct
FROM   orders
ORDER  BY user_id, created_at;
