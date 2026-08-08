-- Benchmark storage costs across accounts using database and stage storage views
--
-- =============================================================================
-- STORAGE COST BENCHMARK (Last 90 Days)
-- =============================================================================
-- Description:
--   Combines DATABASE_STORAGE_USAGE_HISTORY and STAGE_STORAGE_USAGE_HISTORY
--   to show total storage footprint by account with growth trends.
--
-- Prerequisites:
--   - ORGADMIN role (standard views)
--
-- Views: DATABASE_STORAGE_USAGE_HISTORY + STAGE_STORAGE_USAGE_HISTORY (Standard)
-- Primary time filter: usage_date
-- Lookback: 90 days
-- =============================================================================

-- Database storage by account with growth percentage
SELECT
    account_name,
    ROUND(AVG(average_database_bytes) / POWER(1024, 4), 4)            AS avg_db_tb,
    ROUND(AVG(average_failsafe_bytes) / POWER(1024, 4), 4)           AS avg_failsafe_tb,
    ROUND(MAX(average_database_bytes) / POWER(1024, 4), 4)           AS peak_db_tb,
    ROUND(
        (MAX(average_database_bytes) - MIN(average_database_bytes))
        * 100.0 / NULLIF(MIN(average_database_bytes), 0), 2
    )                                                                 AS storage_growth_pct
FROM SNOWFLAKE.ORGANIZATION_USAGE.DATABASE_STORAGE_USAGE_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND usage_date < CURRENT_DATE()
GROUP BY account_name
ORDER BY avg_db_tb DESC;


-- Stage storage by account
SELECT
    account_name,
    ROUND(AVG(average_stage_bytes) / POWER(1024, 4), 4)              AS avg_stage_tb,
    ROUND(MAX(average_stage_bytes) / POWER(1024, 4), 4)              AS peak_stage_tb
FROM SNOWFLAKE.ORGANIZATION_USAGE.STAGE_STORAGE_USAGE_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND usage_date < CURRENT_DATE()
GROUP BY account_name
ORDER BY avg_stage_tb DESC;


-- Combined storage summary: total footprint per account
WITH db_storage AS (
    SELECT
        account_name,
        AVG(average_database_bytes) AS avg_db_bytes,
        AVG(average_failsafe_bytes) AS avg_failsafe_bytes
    FROM SNOWFLAKE.ORGANIZATION_USAGE.DATABASE_STORAGE_USAGE_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
      AND usage_date < CURRENT_DATE()
    GROUP BY account_name
),
stage_storage AS (
    SELECT
        account_name,
        AVG(average_stage_bytes) AS avg_stage_bytes
    FROM SNOWFLAKE.ORGANIZATION_USAGE.STAGE_STORAGE_USAGE_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
      AND usage_date < CURRENT_DATE()
    GROUP BY account_name
)
SELECT
    COALESCE(d.account_name, s.account_name)                         AS account_name,
    ROUND(COALESCE(d.avg_db_bytes, 0) / POWER(1024, 4), 4)          AS avg_database_tb,
    ROUND(COALESCE(d.avg_failsafe_bytes, 0) / POWER(1024, 4), 4)    AS avg_failsafe_tb,
    ROUND(COALESCE(s.avg_stage_bytes, 0) / POWER(1024, 4), 4)       AS avg_stage_tb,
    ROUND(
        (COALESCE(d.avg_db_bytes, 0) + COALESCE(d.avg_failsafe_bytes, 0) + COALESCE(s.avg_stage_bytes, 0))
        / POWER(1024, 4), 4
    )                                                                 AS total_storage_tb
FROM db_storage d
FULL OUTER JOIN stage_storage s ON d.account_name = s.account_name
ORDER BY total_storage_tb DESC;
