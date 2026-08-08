-- Top 20 slowest queries with bottleneck classification and repeated pattern analysis
--
-- =============================================================================
-- TOP SLOW QUERIES — EXECUTION PATTERN ANALYSIS
-- =============================================================================
-- Description:
--   Extracts the slowest queries by total_elapsed_time and classifies each by
--   bottleneck type (queue-bound, spilling, compilation, full-scan). Also finds
--   repeated slow patterns with optimization recommendations.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER
--   - Premium views enabled
--
-- Views: QUERY_HISTORY (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

-- Top 20 slowest queries with execution breakdown and bottleneck classification
SELECT
    account_name,
    query_id,
    query_parameterized_hash,
    query_type,
    warehouse_name,
    user_name,
    start_time,
    ROUND(total_elapsed_time / 1000, 2)                              AS elapsed_sec,
    ROUND(compilation_time / 1000, 2)                                AS compilation_sec,
    ROUND(execution_time / 1000, 2)                                  AS execution_sec,
    ROUND(queued_overload_time / 1000, 2)                            AS queued_sec,
    ROUND(queued_provisioning_time / 1000, 2)                        AS provisioning_sec,
    ROUND(bytes_scanned / POWER(1024, 3), 3)                         AS gb_scanned,
    ROUND(bytes_spilled_to_local_storage / POWER(1024, 3), 3)        AS gb_spilled_local,
    ROUND(bytes_spilled_to_remote_storage / POWER(1024, 3), 3)       AS gb_spilled_remote,
    partitions_scanned,
    partitions_total,
    ROUND(partitions_scanned * 100.0 / NULLIF(partitions_total, 0), 1) AS partition_scan_pct,
    CASE
        WHEN queued_overload_time > total_elapsed_time * 0.3         THEN 'QUEUE_BOUND'
        WHEN bytes_spilled_to_remote_storage > 0                     THEN 'REMOTE_SPILL'
        WHEN bytes_spilled_to_local_storage > bytes_scanned * 0.5    THEN 'HEAVY_LOCAL_SPILL'
        WHEN compilation_time > total_elapsed_time * 0.3             THEN 'COMPILATION_HEAVY'
        WHEN partitions_scanned > partitions_total * 0.8
             AND partitions_total > 1000                             THEN 'FULL_SCAN'
        ELSE 'EXECUTION_BOUND'
    END                                                              AS bottleneck_type
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND warehouse_name IS NOT NULL
  AND total_elapsed_time > 0
ORDER BY total_elapsed_time DESC
LIMIT 20;


-- Repeated slow query patterns with optimization recommendations
SELECT
    account_name,
    query_parameterized_hash,
    warehouse_name,
    COUNT(*)                                                          AS executions,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_elapsed_sec,
    ROUND(MAX(total_elapsed_time) / 1000, 2)                         AS max_elapsed_sec,
    ROUND(SUM(total_elapsed_time) / 1000 / 3600, 3)                  AS cumulative_hours,
    ROUND(AVG(bytes_scanned) / POWER(1024, 3), 3)                    AS avg_gb_scanned,
    ROUND(AVG(bytes_spilled_to_remote_storage) / POWER(1024, 3), 3)  AS avg_gb_remote_spill,
    ROUND(AVG(queued_overload_time) / 1000, 2)                       AS avg_queued_sec,
    COUNT(DISTINCT user_name)                                         AS distinct_users,
    CASE
        WHEN AVG(bytes_spilled_to_remote_storage) > 0                THEN 'RESIZE_WAREHOUSE'
        WHEN AVG(queued_overload_time) > AVG(total_elapsed_time) * 0.2 THEN 'ADD_CAPACITY'
        WHEN AVG(partitions_scanned) > AVG(partitions_total) * 0.7   THEN 'ADD_CLUSTERING'
        WHEN COUNT(*) > 100                                          THEN 'CACHE_OR_MATERIALIZE'
        ELSE 'REVIEW_QUERY'
    END                                                              AS optimization_recommendation
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND warehouse_name IS NOT NULL
  AND total_elapsed_time > 60000
GROUP BY account_name, query_parameterized_hash, warehouse_name
HAVING COUNT(*) >= 3
ORDER BY cumulative_hours DESC
LIMIT 30;
