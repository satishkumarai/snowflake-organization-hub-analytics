-- Warehouse queuing hotspots and hourly congestion patterns across all accounts
--
-- =============================================================================
-- WAREHOUSE QUEUING HOTSPOTS
-- =============================================================================
-- Description:
--   Identifies warehouses with the highest average queued load and queue
--   frequency. Includes hourly pattern analysis to find peak congestion times.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER
--   - Premium views enabled
--
-- Views: WAREHOUSE_LOAD_HISTORY (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

-- Warehouse queuing summary: ranks by avg queued load
SELECT
    account_name,
    warehouse_name,
    ROUND(AVG(avg_running), 2)                                        AS avg_running_load,
    ROUND(AVG(avg_queued_load), 2)                                    AS avg_queued_load,
    ROUND(MAX(avg_queued_load), 2)                                    AS peak_queued_load,
    ROUND(AVG(avg_queued_provisioning), 2)                            AS avg_queued_provisioning,
    COUNT(CASE WHEN avg_queued_load > 0 THEN 1 END)                   AS intervals_with_queuing,
    COUNT(*)                                                          AS total_intervals,
    ROUND(
        COUNT(CASE WHEN avg_queued_load > 0 THEN 1 END)
        * 100.0 / NULLIF(COUNT(*), 0), 2
    )                                                                 AS queue_rate_pct
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_LOAD_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, warehouse_name
ORDER BY avg_queued_load DESC
LIMIT 30;


-- Hourly queuing pattern: find peak congestion hours per warehouse
SELECT
    account_name,
    warehouse_name,
    EXTRACT(hour FROM start_time)                                     AS hour_of_day,
    ROUND(AVG(avg_queued_load), 3)                                    AS avg_queued_load,
    ROUND(MAX(avg_queued_load), 3)                                    AS peak_queued_load,
    ROUND(AVG(avg_running), 2)                                        AS avg_running_load,
    COUNT(CASE WHEN avg_queued_load > 0 THEN 1 END)                   AS queued_intervals
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_LOAD_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, warehouse_name, hour_of_day
HAVING avg_queued_load > 0
ORDER BY account_name, warehouse_name, avg_queued_load DESC;
