-- Top performance issues from QUERY_INSIGHTS across all organization accounts
--
-- =============================================================================
-- TOP PERFORMANCE ISSUES (Last 30 Days)
-- =============================================================================
-- Description:
--   Identifies the most common and impactful performance insights across all
--   organization accounts. Maps directly to Organization Hub Query Health tiles.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER
--   - Premium views enabled
--
-- Views: QUERY_INSIGHTS (Premium)
-- Primary time filter: start_time
-- Lookback: 30 days
-- =============================================================================

SELECT
    account_name,
    insight_topic,
    insight_type_id,
    COUNT(*)                                                          AS insight_count,
    COUNT(DISTINCT query_id)                                          AS affected_queries,
    COUNT(DISTINCT warehouse_name)                                    AS affected_warehouses,
    COUNT(CASE WHEN is_opportunity = TRUE THEN 1 END)                 AS actionable_opportunities,
    ROUND(AVG(total_elapsed_time) / 1000, 2)                         AS avg_query_elapsed_sec,
    ROUND(SUM(total_elapsed_time) / 1000 / 3600, 2)                  AS total_elapsed_hours
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, insight_topic, insight_type_id
ORDER BY insight_count DESC
LIMIT 50;
