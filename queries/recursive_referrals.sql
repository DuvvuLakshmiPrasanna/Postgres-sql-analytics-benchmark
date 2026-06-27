-- =============================================================================
-- recursive_referrals.sql
-- Phase 4: Referral Chain Depth Analysis — WITH RECURSIVE
--
-- Requirement: Find the complete referral chain depth for the top 100 users
-- by order count.  Return user_id and their maximum referral chain depth.
--
-- Algorithm:
--   1. top_users CTE: rank users by total order count, take top 100.
--   2. referral_tree (recursive CTE):
--        - Anchor: start from every user who has no referrer (root nodes).
--        - Recursive step: traverse each referral edge (referred_by) downward,
--          incrementing depth at each level.
--        - Cycle guard: track visited user_ids in an array to prevent infinite
--          loops caused by any accidental circular references in the data.
--   3. max_depth CTE: collapse per-user traversal to their maximum depth.
--   4. Final SELECT: join top_users with max_depth.
--
-- Why a Window Function CANNOT solve this:
--   Window functions operate on a FIXED, DEFINED set of rows (the frame).
--   They can compute aggregates across rows but cannot dynamically EXPAND the
--   row set by following foreign-key pointers.  Each iteration of the recursive
--   CTE generates NEW rows that did not exist in the original table scan.
--   This "variable depth traversal" (the number of levels is unknown at query
--   parse time) is structurally incompatible with window function semantics,
--   which require a static partition definition.  See README.md §Phase 4 for
--   the full Fixed Window vs Variable Depth analysis.
-- =============================================================================

WITH top_users AS (
    -- Step 1: identify top 100 users by order count
    SELECT
        user_id,
        COUNT(*) AS order_count
    FROM   orders
    GROUP  BY user_id
    ORDER  BY order_count DESC
    LIMIT  100
),
referral_tree AS (
    -- Step 2a: ANCHOR — all users who are root nodes (no referrer)
    SELECT
        user_id                   AS root_user,
        user_id                   AS current_user,
        1                         AS depth,
        ARRAY[user_id]            AS visited        -- cycle-guard
    FROM   users
    WHERE  referred_by IS NULL

    UNION ALL

    -- Step 2b: RECURSIVE STEP — follow referral edges downward
    SELECT
        rt.root_user,
        u.user_id,
        rt.depth + 1,
        rt.visited || u.user_id
    FROM   referral_tree rt
    JOIN   users u ON u.referred_by = rt.current_user
    WHERE  u.user_id <> ALL(rt.visited)            -- cycle guard
      AND  rt.depth < 50                            -- safety cap
),
max_depth AS (
    -- Step 3: maximum depth reached from each root
    SELECT
        root_user  AS user_id,
        MAX(depth) AS chain_depth
    FROM   referral_tree
    GROUP  BY root_user
)
-- Step 4: join to top 100 users
SELECT
    tu.user_id,
    tu.order_count,
    COALESCE(md.chain_depth, 1) AS chain_depth     -- 1 if user appears but is not a root
FROM   top_users tu
LEFT   JOIN max_depth md ON md.user_id = tu.user_id
ORDER  BY tu.order_count DESC, tu.user_id;
