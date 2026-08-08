-- Credit efficiency outlier detection with z-scores across all warehouses and accounts
--
-- =============================================================================
-- WAREHOUSE CREDIT EFFICIENCY — OUTLIER DETECTION
-- =============================================================================
-- Description:
--   Calculates credits_used per query per warehouse per account and identifies
--   outlier accounts with abnormally high per-query costs using z-scores against
--   the organization-wide distribution.
--
-- Prerequisites:
--   - GLOBALORGADMIN or GOVERNANCE_VIEWER + USAGE_VIEWER
--   - Premium views for QUERY_HISTORY; standard for WAREHOUSE_METERING_HISTORY
--
-- Views: WAREHOUSE_METERING_HISTORY (Standard) + QUERY_HISTORY (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

-- Credits per query by account and warehouse with z-score
WITH warehouse_credits AS (
    SELECT
        account_name,
        warehouse_name,
        ROUND(SUM(credits_used), 4)          AS total_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name, warehouse_name
),
warehouse_queries AS (
    SELECT
        account_name,
        warehouse_name,
        COUNT(*)                              AS total_queries,
        ROUND(AVG(total_elapsed_time) / 1000, 2) AS avg_elapsed_sec
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
      AND warehouse_name IS NOT NULL
    GROUP BY account_name, warehouse_name
)
SELECT
    c.account_name,
    c.warehouse_name,
    c.total_credits,
    q.total_queries,
    q.avg_elapsed_sec,
    ROUND(c.total_credits / NULLIF(q.total_queries, 0), 6)           AS credits_per_query,
    ROUND(c.total_credits * 1000.0 / NULLIF(q.total_queries, 0), 4)  AS millicredits_per_query,
    ROUND(
        (c.total_credits / NULLIF(q.total_queries, 0)
         - AVG(c.total_credits / NULLIF(q.total_queries, 0)) OVER ())
        / NULLIF(STDDEV(c.total_credits / NULLIF(q.total_queries, 0)) OVER (), 0), 2
    )                                                                AS z_score_vs_org,
    CASE
        WHEN (c.total_credits / NULLIF(q.total_queries, 0))
             > AVG(c.total_credits / NULLIF(q.total_queries, 0)) OVER () * 3 THEN 'CRITICAL_OUTLIER'
        WHEN (c.total_credits / NULLIF(q.total_queries, 0))
             > AVG(c.total_credits / NULLIF(q.total_queries, 0)) OVER () * 2 THEN 'HIGH_OUTLIER'
        WHEN (c.total_credits / NULLIF(q.total_queries, 0))
             > AVG(c.total_credits / NULLIF(q.total_queries, 0)) OVER () * 1.5 THEN 'MODERATE_OUTLIER'
        ELSE 'NORMAL'
    END                                                              AS outlier_status
FROM warehouse_credits c
JOIN warehouse_queries q
  ON c.account_name = q.account_name
  AND c.warehouse_name = q.warehouse_name
WHERE q.total_queries > 100
ORDER BY credits_per_query DESC
LIMIT 30;


-- Account-level credit efficiency summary
WITH account_credits AS (
    SELECT
        account_name,
        ROUND(SUM(credits_used), 2) AS total_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name
),
account_queries AS (
    SELECT
        account_name,
        COUNT(*) AS total_queries
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
      AND warehouse_name IS NOT NULL
    GROUP BY account_name
)
SELECT
    c.account_name,
    c.total_credits,
    q.total_queries,
    ROUND(c.total_credits / NULLIF(q.total_queries, 0), 6)           AS credits_per_query,
    ROUND(
        AVG(c.total_credits / NULLIF(q.total_queries, 0)) OVER (), 6
    )                                                                AS org_avg_credits_per_query,
    ROUND(
        (c.total_credits / NULLIF(q.total_queries, 0))
        / NULLIF(AVG(c.total_credits / NULLIF(q.total_queries, 0)) OVER (), 0), 2
    )                                                                AS ratio_to_org_avg,
    RANK() OVER (ORDER BY c.total_credits / NULLIF(q.total_queries, 0) DESC) AS cost_efficiency_rank
FROM account_credits c
JOIN account_queries q ON c.account_name = q.account_name
WHERE q.total_queries > 500
ORDER BY credits_per_query DESC;
