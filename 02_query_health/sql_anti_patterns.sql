-- Extract SQL anti-patterns from QUERY_INSIGHTS and build account efficiency scorecard
--
-- =============================================================================
-- SQL ANTI-PATTERNS & EFFICIENCY BENCHMARK
-- =============================================================================
-- Description:
--   Extracts the most common performance anti-patterns detected by Snowflake's
--   query insight engine. Benchmarks query efficiency across accounts using
--   insights-per-1000-queries as a normalized metric.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER
--   - Premium views enabled
--
-- Views: QUERY_INSIGHTS + QUERY_HISTORY (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

-- Top anti-patterns by total time impact
SELECT
    insight_type_id,
    insight_topic,
    COUNT(*)                                                          AS total_occurrences,
    COUNT(DISTINCT account_name)                                     AS accounts_affected,
    COUNT(DISTINCT query_parameterized_hash)                          AS distinct_query_patterns,
    COUNT(DISTINCT warehouse_name)                                    AS warehouses_affected,
    ROUND(SUM(total_elapsed_time) / 1000 / 3600, 2)                  AS total_wasted_hours,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_elapsed_sec,
    ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY total_elapsed_time) / 1000, 2) AS p95_elapsed_sec,
    COUNT(CASE WHEN is_opportunity = TRUE THEN 1 END)                 AS actionable_count
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY insight_type_id, insight_topic
ORDER BY total_wasted_hours DESC
LIMIT 20;


-- Anti-pattern distribution per account (efficiency benchmark)
SELECT
    account_name,
    COUNT(*)                                                          AS total_insights,
    COUNT(CASE WHEN is_opportunity = TRUE THEN 1 END)                 AS opportunities,
    ROUND(
        COUNT(CASE WHEN is_opportunity = TRUE THEN 1 END)
        * 100.0 / NULLIF(COUNT(*), 0), 1
    )                                                                AS opportunity_pct,
    COUNT(DISTINCT insight_type_id)                                   AS distinct_anti_patterns,
    ROUND(SUM(total_elapsed_time) / 1000 / 3600, 2)                  AS total_insight_hours,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_insight_query_sec
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name
ORDER BY total_insight_hours DESC;


-- Most repeated anti-pattern query patterns with suggestions
SELECT
    account_name,
    query_parameterized_hash,
    insight_type_id,
    insight_topic,
    warehouse_name,
    COUNT(*)                                                          AS repetitions,
    ROUND(SUM(total_elapsed_time) / 1000 / 3600, 3)                  AS cumulative_hours,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_elapsed_sec,
    MAX(suggestions)                                                  AS suggested_fix,
    MAX(message)                                                      AS insight_detail
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
  AND is_opportunity = TRUE
GROUP BY account_name, query_parameterized_hash, insight_type_id, insight_topic, warehouse_name
HAVING COUNT(*) >= 5
ORDER BY cumulative_hours DESC
LIMIT 30;


-- Account efficiency scorecard: insights per 1000 queries
WITH account_queries AS (
    SELECT
        account_name,
        COUNT(*) AS total_queries
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name
),
account_insights AS (
    SELECT
        account_name,
        COUNT(*) AS total_insights,
        COUNT(CASE WHEN is_opportunity = TRUE THEN 1 END) AS opportunities,
        ROUND(SUM(total_elapsed_time) / 1000 / 3600, 2) AS insight_hours
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name
)
SELECT
    q.account_name,
    q.total_queries,
    COALESCE(i.total_insights, 0)                                    AS total_insights,
    COALESCE(i.opportunities, 0)                                     AS opportunities,
    ROUND(
        COALESCE(i.total_insights, 0) * 1000.0 / NULLIF(q.total_queries, 0), 2
    )                                                                AS insights_per_1k_queries,
    ROUND(
        COALESCE(i.opportunities, 0) * 1000.0 / NULLIF(q.total_queries, 0), 2
    )                                                                AS opportunities_per_1k_queries,
    COALESCE(i.insight_hours, 0)                                     AS insight_hours,
    ROUND(
        COALESCE(i.insight_hours, 0) * 100.0 / NULLIF(q.total_queries * 0.001, 0), 2
    )                                                                AS hours_per_1k_queries
FROM account_queries q
LEFT JOIN account_insights i ON q.account_name = i.account_name
ORDER BY insights_per_1k_queries DESC;
