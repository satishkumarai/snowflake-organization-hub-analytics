-- Top cost drivers by service type per account using METERING_DAILY_HISTORY
--
-- =============================================================================
-- COST DRIVERS BY SERVICE TYPE (Last 90 Days)
-- =============================================================================
-- Description:
--   Breaks down credit consumption by service_type and account_name.
--   Maps to the "Cost by service type" tile in Organization Hub.
--
-- Prerequisites:
--   - ORGADMIN role (standard view)
--
-- Views: METERING_DAILY_HISTORY (Standard)
-- Primary time filter: usage_date
-- Lookback: 90 days
-- =============================================================================

SELECT
    account_name,
    service_type,
    ROUND(SUM(credits_used), 2)                                      AS total_credits,
    ROUND(AVG(credits_used), 4)                                      AS avg_daily_credits,
    ROUND(SUM(credits_used) * 100.0 / NULLIF(
        SUM(SUM(credits_used)) OVER (), 0
    ), 2)                                                             AS pct_of_org_total,
    ROUND(SUM(credits_used) * 100.0 / NULLIF(
        SUM(SUM(credits_used)) OVER (PARTITION BY account_name), 0
    ), 2)                                                             AS pct_of_account_total
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND usage_date < CURRENT_DATE()
GROUP BY account_name, service_type
ORDER BY total_credits DESC
LIMIT 50;
