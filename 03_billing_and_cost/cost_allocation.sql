-- Cost allocation by warehouse and monthly trend for contract utilization benchmarking
--
-- =============================================================================
-- COST ALLOCATION — SERVICE TYPE BENCHMARK VS CONTRACT UTILIZATION
-- =============================================================================
-- Description:
--   Combines WAREHOUSE_METERING_HISTORY with METERING_DAILY_HISTORY to produce
--   a cost allocation view comparable to the Contract Utilization tile.
--
-- Prerequisites:
--   - ORGADMIN role (standard views)
--
-- Views: WAREHOUSE_METERING_HISTORY + METERING_DAILY_HISTORY (Standard)
-- Primary time filter: start_time / usage_date
-- Lookback: 90 days
-- =============================================================================

-- Credit consumption by warehouse (compute vs cloud services)
SELECT
    account_name,
    warehouse_name,
    ROUND(SUM(credits_used), 2)                                      AS compute_credits,
    ROUND(SUM(credits_used_cloud_services), 4)                       AS cloud_services_credits,
    ROUND(SUM(credits_used_compute), 2)                              AS pure_compute_credits,
    ROUND(SUM(credits_used), 2) + ROUND(SUM(credits_used_cloud_services), 4) AS total_credits
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATEADD(day, -90, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, warehouse_name
ORDER BY total_credits DESC
LIMIT 30;


-- Monthly cost trend by service type
SELECT
    account_name,
    service_type,
    DATE_TRUNC('month', usage_date)                                  AS usage_month,
    ROUND(SUM(credits_used), 2)                                      AS monthly_credits,
    ROUND(SUM(credits_billed), 2)                                    AS monthly_credits_billed
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND usage_date < CURRENT_DATE()
GROUP BY account_name, service_type, usage_month
ORDER BY usage_month DESC, monthly_credits DESC;


-- Organization-wide cost allocation summary
SELECT
    service_type,
    ROUND(SUM(credits_used), 2)                                      AS org_total_credits,
    ROUND(SUM(credits_used) * 100.0 / NULLIF(
        SUM(SUM(credits_used)) OVER (), 0
    ), 2)                                                             AS pct_of_total,
    COUNT(DISTINCT account_name)                                     AS accounts_using_service
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND usage_date < CURRENT_DATE()
GROUP BY service_type
ORDER BY org_total_credits DESC;
