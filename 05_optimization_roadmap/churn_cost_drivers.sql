-- Cost drivers for churn-risk accounts with per-service intervention recommendations
--
-- =============================================================================
-- COST DRIVERS FOR CHURN-RISK ACCOUNTS
-- =============================================================================
-- Description:
--   Identifies which service types (compute, storage, data transfer) drive
--   the highest costs for accounts flagged as churn risks. Provides targeted
--   intervention recommendations per service type.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SECURITY_VIEWER + USAGE_VIEWER
--   - Premium views for LOGIN_HISTORY; standard for METERING_DAILY_HISTORY
--
-- Views: LOGIN_HISTORY (Premium) + METERING_DAILY_HISTORY (Standard)
-- Primary time filter: event_timestamp / usage_date
-- Lookback: 90 days
-- =============================================================================

WITH churn_accounts AS (
    SELECT m1.account_name
    FROM (
        SELECT account_name,
               COUNT(DISTINCT CASE WHEN is_success = 'YES' THEN user_name END) AS active_users
        FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
        WHERE event_timestamp >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
          AND event_timestamp < DATEADD(month, -2, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
        GROUP BY account_name
    ) m1
    JOIN (
        SELECT account_name,
               COUNT(DISTINCT CASE WHEN is_success = 'YES' THEN user_name END) AS active_users
        FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
        WHERE event_timestamp >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
          AND event_timestamp < DATE_TRUNC('month', CURRENT_TIMESTAMP())
        GROUP BY account_name
    ) m3 ON m1.account_name = m3.account_name
    WHERE m3.active_users < m1.active_users * 0.7
      AND m1.active_users >= 3
)
SELECT
    m.account_name,
    m.service_type,
    ROUND(SUM(m.credits_used), 2)                                    AS total_credits_90d,
    ROUND(SUM(m.credits_used) * 100.0 / NULLIF(
        SUM(SUM(m.credits_used)) OVER (PARTITION BY m.account_name), 0
    ), 1)                                                            AS pct_of_account_spend,
    ROUND(SUM(m.credits_used) * 100.0 / NULLIF(
        SUM(SUM(m.credits_used)) OVER (), 0
    ), 1)                                                            AS pct_of_churn_cohort_spend,
    RANK() OVER (
        PARTITION BY m.account_name ORDER BY SUM(m.credits_used) DESC
    )                                                                AS cost_rank_in_account,
    CASE
        WHEN m.service_type IN ('WAREHOUSE_METERING', 'WAREHOUSE_METERING_READER')
            THEN 'Suspend idle warehouses, downsize, or enable auto-suspend'
        WHEN m.service_type IN ('AUTO_CLUSTERING', 'SEARCH_OPTIMIZATION')
            THEN 'Review clustering keys and SOS targets for unused tables'
        WHEN m.service_type = 'MATERIALIZED_VIEW_MAINTENANCE'
            THEN 'Drop unused materialized views'
        WHEN m.service_type IN ('PIPE', 'SNOWPIPE_STREAMING')
            THEN 'Pause unused Snowpipes or streaming ingestion'
        WHEN m.service_type = 'REPLICATION'
            THEN 'Review replication groups, consolidate cross-region config'
        WHEN m.service_type = 'QUERY_ACCELERATION'
            THEN 'Review QAS eligibility — disable for warehouses with low benefit'
        ELSE 'Review service usage for optimization'
    END                                                              AS intervention_recommendation
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY m
JOIN churn_accounts ca ON m.account_name = ca.account_name
WHERE m.usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND m.usage_date < CURRENT_DATE()
GROUP BY m.account_name, m.service_type
ORDER BY m.account_name, total_credits_90d DESC;
