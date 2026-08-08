-- Correlate warehouse queuing with query failures and daily trend analysis
--
-- =============================================================================
-- WAREHOUSE QUEUING & FAILURE CORRELATION
-- =============================================================================
-- Description:
--   Joins WAREHOUSE_LOAD_HISTORY queue metrics with QUERY_HISTORY failures to
--   determine if overloaded warehouses are causing query failures. Includes
--   daily trend view showing failure spikes alongside queue load.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER
--   - Premium views enabled
--
-- Views: WAREHOUSE_LOAD_HISTORY + QUERY_HISTORY (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

-- Failed queries grouped by warehouse and error type
SELECT
    account_name,
    warehouse_name,
    error_code,
    error_message,
    COUNT(*)                                                          AS failure_count,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_elapsed_sec,
    MIN(start_time)                                                   AS first_failure,
    MAX(start_time)                                                   AS last_failure,
    COUNT(DISTINCT user_name)                                         AS affected_users,
    COUNT(DISTINCT query_parameterized_hash)                          AS distinct_query_patterns
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND execution_status = 'FAIL'
  AND warehouse_name IS NOT NULL
GROUP BY account_name, warehouse_name, error_code, error_message
ORDER BY failure_count DESC
LIMIT 50;


-- Correlation: warehouses with BOTH high queuing AND high failure rates
WITH warehouse_queuing AS (
    SELECT
        account_name,
        warehouse_name,
        ROUND(AVG(avg_queued_load), 3)       AS avg_queued_load,
        ROUND(MAX(avg_queued_load), 3)       AS peak_queued_load,
        COUNT(CASE WHEN avg_queued_load > 0 THEN 1 END) AS queued_intervals,
        COUNT(*)                             AS total_intervals
    FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_LOAD_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name, warehouse_name
),
warehouse_failures AS (
    SELECT
        account_name,
        warehouse_name,
        COUNT(*)                                                      AS total_queries,
        COUNT(CASE WHEN execution_status = 'FAIL' THEN 1 END)        AS failed_queries,
        ROUND(
            COUNT(CASE WHEN execution_status = 'FAIL' THEN 1 END)
            * 100.0 / NULLIF(COUNT(*), 0), 2
        )                                                             AS failure_rate_pct,
        ROUND(AVG(queued_overload_time) / 1000, 2)                   AS avg_queue_wait_sec,
        COUNT(CASE WHEN queued_overload_time > 0 THEN 1 END)         AS queries_that_queued
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
      AND warehouse_name IS NOT NULL
    GROUP BY account_name, warehouse_name
)
SELECT
    q.account_name,
    q.warehouse_name,
    q.avg_queued_load,
    q.peak_queued_load,
    ROUND(q.queued_intervals * 100.0 / NULLIF(q.total_intervals, 0), 2) AS queue_frequency_pct,
    f.total_queries,
    f.failed_queries,
    f.failure_rate_pct,
    f.avg_queue_wait_sec,
    f.queries_that_queued
FROM warehouse_queuing q
JOIN warehouse_failures f
  ON q.account_name = f.account_name
  AND q.warehouse_name = f.warehouse_name
WHERE q.avg_queued_load > 0
   OR f.failure_rate_pct > 1
ORDER BY q.avg_queued_load DESC, f.failure_rate_pct DESC
LIMIT 30;


-- Daily trend: do failures spike when queuing is high?
WITH daily_load AS (
    SELECT
        account_name,
        warehouse_name,
        DATE_TRUNC('day', start_time)        AS load_date,
        ROUND(AVG(avg_queued_load), 3)       AS daily_avg_queued
    FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_LOAD_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name, warehouse_name, load_date
),
daily_failures AS (
    SELECT
        account_name,
        warehouse_name,
        DATE_TRUNC('day', start_time)        AS query_date,
        COUNT(*)                             AS total_queries,
        COUNT(CASE WHEN execution_status = 'FAIL' THEN 1 END) AS failed_queries
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
      AND warehouse_name IS NOT NULL
    GROUP BY account_name, warehouse_name, query_date
)
SELECT
    l.account_name,
    l.warehouse_name,
    l.load_date,
    l.daily_avg_queued,
    f.total_queries,
    f.failed_queries,
    ROUND(f.failed_queries * 100.0 / NULLIF(f.total_queries, 0), 2) AS daily_failure_rate_pct
FROM daily_load l
JOIN daily_failures f
  ON l.account_name = f.account_name
  AND l.warehouse_name = f.warehouse_name
  AND l.load_date = f.query_date
WHERE l.daily_avg_queued > 0
   OR f.failed_queries > 0
ORDER BY l.account_name, l.warehouse_name, l.load_date;
