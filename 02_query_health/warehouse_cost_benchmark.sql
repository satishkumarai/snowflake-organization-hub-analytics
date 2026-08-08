-- Warehouse cost and queuing benchmark with daily trends and individual offenders
--
-- =============================================================================
-- WAREHOUSE COST & QUEUING BENCHMARK
-- =============================================================================
-- Description:
--   Comprehensive cost-per-warehouse analysis combining elapsed time, queue
--   time, cloud services credits, and failure rates. Includes daily trends
--   and individual top queue offenders.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER
--   - Premium views enabled (QUERY_HISTORY)
--   - WAREHOUSE_METERING_HISTORY is a standard view (works from ORGADMIN accounts)
--
-- Views: QUERY_HISTORY (Premium) + WAREHOUSE_METERING_HISTORY (Standard)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

-- Warehouse cost and queuing summary by account + warehouse
SELECT
    account_name,
    warehouse_name,
    COUNT(*)                                                          AS total_queries,
    ROUND(SUM(total_elapsed_time) / 1000 / 60, 2)                    AS total_elapsed_min,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_elapsed_sec,
    ROUND(MEDIAN(total_elapsed_time) / 1000, 2)                      AS median_elapsed_sec,
    ROUND(SUM(queued_overload_time) / 1000 / 60, 2)                  AS total_queued_min,
    ROUND(AVG(queued_overload_time) / 1000, 2)                       AS avg_queued_sec,
    COUNT(CASE WHEN queued_overload_time > 0 THEN 1 END)             AS queued_query_count,
    ROUND(
        COUNT(CASE WHEN queued_overload_time > 0 THEN 1 END)
        * 100.0 / NULLIF(COUNT(*), 0), 2
    )                                                                 AS queue_rate_pct,
    ROUND(SUM(credits_used_cloud_services), 4)                       AS cloud_services_credits,
    COUNT(CASE WHEN execution_status = 'FAIL' THEN 1 END)            AS failed_queries
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND warehouse_name IS NOT NULL
GROUP BY account_name, warehouse_name
ORDER BY total_queued_min DESC
LIMIT 50;


-- Daily queuing trend per warehouse
SELECT
    account_name,
    warehouse_name,
    DATE_TRUNC('day', start_time)                                     AS query_date,
    COUNT(*)                                                          AS daily_queries,
    ROUND(SUM(queued_overload_time) / 1000 / 60, 2)                  AS daily_queued_min,
    ROUND(
        COUNT(CASE WHEN queued_overload_time > 0 THEN 1 END)
        * 100.0 / NULLIF(COUNT(*), 0), 2
    )                                                                 AS daily_queue_rate_pct,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_elapsed_sec
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND warehouse_name IS NOT NULL
GROUP BY account_name, warehouse_name, query_date
HAVING daily_queued_min > 0
ORDER BY account_name, warehouse_name, query_date;


-- Top queuing offenders: individual queries with longest queue waits
SELECT
    account_name,
    query_id,
    warehouse_name,
    user_name,
    start_time,
    ROUND(queued_overload_time / 1000, 2)                            AS queued_sec,
    ROUND(total_elapsed_time / 1000, 2)                              AS elapsed_sec,
    ROUND(queued_overload_time * 100.0
          / NULLIF(total_elapsed_time, 0), 1)                        AS pct_time_queued,
    query_type,
    execution_status
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND queued_overload_time > 0
  AND warehouse_name IS NOT NULL
ORDER BY queued_overload_time DESC
LIMIT 100;


-- Warehouse credit comparison (Standard view — works from ORGADMIN accounts)
SELECT
    account_name,
    warehouse_name,
    ROUND(SUM(credits_used), 2)                                      AS total_credits,
    ROUND(AVG(credits_used), 4)                                      AS avg_credits_per_hour,
    COUNT(*)                                                          AS metering_hours
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, warehouse_name
ORDER BY total_credits DESC
LIMIT 50;
