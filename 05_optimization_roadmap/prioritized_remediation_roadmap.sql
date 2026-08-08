-- Prioritized remediation roadmap: top 50 optimization candidates with estimated savings
--
-- =============================================================================
-- PRIORITIZED REMEDIATION ROADMAP — TOP 50 OPTIMIZATION CANDIDATES
-- =============================================================================
-- Description:
--   Consolidates slow queries, inefficient warehouses, and QUERY_INSIGHTS
--   anti-patterns into a single prioritized list ranked by estimated credit
--   savings. Each candidate includes fix type, impact summary, and priority tier.
--
--   Savings estimates are conservative:
--   - Slow queries: 30% improvement assumption
--   - Inefficient warehouses: reduce to 1.5x org average
--   - Anti-patterns: 25% improvement assumption
--
-- Prerequisites:
--   - GLOBALORGADMIN or GOVERNANCE_VIEWER
--   - Premium views enabled
--
-- Views: QUERY_HISTORY + WAREHOUSE_METERING_HISTORY + QUERY_INSIGHTS (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

WITH slow_query_candidates AS (
    SELECT
        account_name,
        'SLOW_QUERY' AS category,
        query_parameterized_hash AS object_id,
        warehouse_name,
        COUNT(*) AS occurrences,
        ROUND(SUM(total_elapsed_time) / 1000 / 3600, 3) AS cumulative_hours,
        ROUND(AVG(total_elapsed_time) / 1000, 1) AS avg_elapsed_sec,
        ROUND(AVG(bytes_spilled_to_remote_storage) / POWER(1024, 3), 3) AS avg_remote_spill_gb,
        CASE
            WHEN AVG(bytes_spilled_to_remote_storage) > 0            THEN 'RESIZE_WAREHOUSE'
            WHEN AVG(queued_overload_time) > AVG(total_elapsed_time) * 0.2 THEN 'REDUCE_CONCURRENCY'
            WHEN AVG(partitions_scanned) > AVG(partitions_total) * 0.7
                 AND AVG(partitions_total) > 500                     THEN 'ADD_CLUSTERING_KEY'
            WHEN COUNT(*) > 50                                       THEN 'MATERIALIZE_RESULTS'
            ELSE 'OPTIMIZE_SQL'
        END AS fix_type,
        ROUND(SUM(total_elapsed_time) / 1000 / 3600 * 0.30, 3) AS estimated_hours_saved
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
      AND warehouse_name IS NOT NULL
      AND total_elapsed_time > 60000
    GROUP BY account_name, query_parameterized_hash, warehouse_name
    HAVING COUNT(*) >= 3
),
inefficient_warehouses AS (
    SELECT
        wm.account_name,
        'INEFFICIENT_WAREHOUSE' AS category,
        wm.warehouse_name AS object_id,
        wm.warehouse_name,
        qh.total_queries AS occurrences,
        ROUND(wm.total_credits, 2) AS cumulative_hours,
        ROUND(wm.total_credits / NULLIF(qh.total_queries, 0) * 1000, 3) AS avg_elapsed_sec,
        0 AS avg_remote_spill_gb,
        CASE
            WHEN wm.total_credits / NULLIF(qh.total_queries, 0)
                 > org_avg.avg_cpq * 3                               THEN 'DOWNSIZE_WAREHOUSE'
            WHEN wm.total_credits / NULLIF(qh.total_queries, 0)
                 > org_avg.avg_cpq * 2                               THEN 'ENABLE_AUTO_SUSPEND'
            ELSE 'REVIEW_WORKLOAD'
        END AS fix_type,
        ROUND(
            GREATEST(
                wm.total_credits - (org_avg.avg_cpq * 1.5 * qh.total_queries), 0
            ), 2
        ) AS estimated_hours_saved
    FROM (
        SELECT account_name, warehouse_name, SUM(credits_used) AS total_credits
        FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
        WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
          AND start_time < CURRENT_TIMESTAMP()
        GROUP BY account_name, warehouse_name
    ) wm
    JOIN (
        SELECT account_name, warehouse_name, COUNT(*) AS total_queries
        FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
        WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
          AND start_time < CURRENT_TIMESTAMP()
          AND warehouse_name IS NOT NULL
        GROUP BY account_name, warehouse_name
        HAVING COUNT(*) > 100
    ) qh ON wm.account_name = qh.account_name AND wm.warehouse_name = qh.warehouse_name
    CROSS JOIN (
        SELECT AVG(total_credits / NULLIF(total_queries, 0)) AS avg_cpq
        FROM (
            SELECT wm2.account_name, wm2.warehouse_name,
                   SUM(wm2.credits_used) AS total_credits, qh2.total_queries
            FROM (
                SELECT account_name, warehouse_name, SUM(credits_used) AS credits_used
                FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
                WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
                  AND start_time < CURRENT_TIMESTAMP()
                GROUP BY account_name, warehouse_name
            ) wm2
            JOIN (
                SELECT account_name, warehouse_name, COUNT(*) AS total_queries
                FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
                WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
                  AND start_time < CURRENT_TIMESTAMP()
                  AND warehouse_name IS NOT NULL
                GROUP BY account_name, warehouse_name
                HAVING COUNT(*) > 100
            ) qh2 ON wm2.account_name = qh2.account_name AND wm2.warehouse_name = qh2.warehouse_name
            GROUP BY wm2.account_name, wm2.warehouse_name, qh2.total_queries
        )
    ) org_avg
    WHERE wm.total_credits / NULLIF(qh.total_queries, 0) > org_avg.avg_cpq * 1.5
),
insight_candidates AS (
    SELECT
        account_name,
        'ANTI_PATTERN' AS category,
        query_parameterized_hash AS object_id,
        warehouse_name,
        COUNT(*) AS occurrences,
        ROUND(SUM(total_elapsed_time) / 1000 / 3600, 3) AS cumulative_hours,
        ROUND(AVG(total_elapsed_time) / 1000, 1) AS avg_elapsed_sec,
        0 AS avg_remote_spill_gb,
        insight_type_id AS fix_type,
        ROUND(SUM(total_elapsed_time) / 1000 / 3600 * 0.25, 3) AS estimated_hours_saved
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
      AND is_opportunity = TRUE
    GROUP BY account_name, query_parameterized_hash, warehouse_name, insight_type_id
    HAVING COUNT(*) >= 5
),
all_candidates AS (
    SELECT * FROM slow_query_candidates
    UNION ALL
    SELECT * FROM inefficient_warehouses
    UNION ALL
    SELECT * FROM insight_candidates
)
SELECT
    ROW_NUMBER() OVER (ORDER BY estimated_hours_saved DESC)          AS priority_rank,
    account_name,
    category,
    object_id,
    warehouse_name,
    fix_type,
    occurrences,
    CASE category
        WHEN 'SLOW_QUERY'            THEN cumulative_hours || ' hrs runtime'
        WHEN 'INEFFICIENT_WAREHOUSE' THEN cumulative_hours || ' credits spent'
        WHEN 'ANTI_PATTERN'          THEN cumulative_hours || ' hrs impacted'
    END                                                              AS impact_summary,
    avg_elapsed_sec                                                   AS detail_metric,
    CASE category
        WHEN 'SLOW_QUERY'            THEN ROUND(estimated_hours_saved, 2) || ' hrs/month'
        WHEN 'INEFFICIENT_WAREHOUSE' THEN ROUND(estimated_hours_saved, 2) || ' credits/month'
        WHEN 'ANTI_PATTERN'          THEN ROUND(estimated_hours_saved, 2) || ' hrs/month'
    END                                                              AS estimated_savings,
    estimated_hours_saved                                             AS savings_sort_key,
    CASE
        WHEN estimated_hours_saved > 10  THEN 'P1 — Immediate action'
        WHEN estimated_hours_saved > 3   THEN 'P2 — This sprint'
        WHEN estimated_hours_saved > 1   THEN 'P3 — Next sprint'
        ELSE 'P4 — Backlog'
    END                                                              AS priority_tier
FROM all_candidates
ORDER BY estimated_hours_saved DESC
LIMIT 50;
