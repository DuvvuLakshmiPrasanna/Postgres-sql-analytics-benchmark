-- =============================================================================
-- cte_q5.sql
-- Query 5: Revenue Contribution Per Order — CTE version
--
-- Strategy:
--   1. user_totals CTE: aggregate lifetime spend per user (GROUP BY user_id).
--   2. JOIN back to orders to calculate each order's percentage share.
--
-- This requires a full table scan on orders TWICE — once for the aggregate and
-- once for the per-row join — whereas the WF version does it in a single pass.
-- On large tables the CTE version is therefore usually slower.
-- =============================================================================

WITH user_totals AS (
    SELECT
        user_id,
        SUM(amount) AS lifetime_total
    FROM   orders
    GROUP  BY user_id
)
SELECT
    o.order_id,
    o.user_id,
    o.amount,
    ROUND(
        (o.amount / ut.lifetime_total * 100.0)::NUMERIC,
        6
    )  AS lifetime_share_pct
FROM   orders o
JOIN   user_totals ut ON ut.user_id = o.user_id
ORDER  BY o.user_id, o.created_at;
