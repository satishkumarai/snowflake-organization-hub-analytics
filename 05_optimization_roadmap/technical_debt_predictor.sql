-- Technical debt predictor: rising failure rates combined with declining login frequency
--
-- =============================================================================
-- TECHNICAL DEBT PREDICTOR — RISING FAILURES + DECLINING LOGINS
-- =============================================================================
-- Description:
--   Flags accounts where query failure rates are increasing month-over-month
--   while login frequency is declining. Computes a composite tech_debt_score
--   and classifies abandonment risk as CRITICAL/HIGH/MODERATE/WATCH/STABLE.
--
-- Prerequisites:
--   - GLOBALORGADMIN or GOVERNANCE_VIEWER + SECURITY_VIEWER
--   - Premium views enabled
--
-- Views: QUERY_HISTORY + LOGIN_HISTORY (Premium)
-- Primary time filter: start_time / event_timestamp
-- Lookback: 3 months
-- =============================================================================

WITH monthly_failures AS (
    SELECT
        account_name,
        DATE_TRUNC('month', start_time)                              AS query_month,
        COUNT(*)                                                      AS total_queries,
        COUNT(CASE WHEN execution_status = 'FAIL' THEN 1 END)        AS failed_queries,
        ROUND(
            COUNT(CASE WHEN execution_status = 'FAIL' THEN 1 END)
            * 100.0 / NULLIF(COUNT(*), 0), 2
        )                                                             AS failure_rate_pct
    FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
    WHERE start_time >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
      AND start_time < DATE_TRUNC('month', CURRENT_TIMESTAMP())
    GROUP BY account_name, query_month
),
monthly_logins AS (
    SELECT
        account_name,
        DATE_TRUNC('month', event_timestamp)                         AS login_month,
        COUNT(CASE WHEN is_success = 'YES' THEN 1 END)              AS successful_logins,
        COUNT(DISTINCT CASE WHEN is_success = 'YES' THEN user_name END) AS active_users
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
      AND event_timestamp < DATE_TRUNC('month', CURRENT_TIMESTAMP())
    GROUP BY account_name, login_month
),
failure_trend AS (
    SELECT
        account_name,
        MAX(CASE WHEN query_month = DATEADD(month, -1, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN failure_rate_pct END)                                AS recent_failure_rate,
        MAX(CASE WHEN query_month = DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN failure_rate_pct END)                                AS earliest_failure_rate,
        MAX(CASE WHEN query_month = DATEADD(month, -1, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN failed_queries END)                                  AS recent_failures,
        MAX(CASE WHEN query_month = DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN failed_queries END)                                  AS earliest_failures
    FROM monthly_failures
    GROUP BY account_name
),
login_trend AS (
    SELECT
        account_name,
        MAX(CASE WHEN login_month = DATEADD(month, -1, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN active_users END)                                    AS recent_users,
        MAX(CASE WHEN login_month = DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN active_users END)                                    AS earliest_users,
        MAX(CASE WHEN login_month = DATEADD(month, -1, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN successful_logins END)                               AS recent_logins,
        MAX(CASE WHEN login_month = DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
            THEN successful_logins END)                               AS earliest_logins
    FROM monthly_logins
    GROUP BY account_name
)
SELECT
    f.account_name,
    f.earliest_failure_rate,
    f.recent_failure_rate,
    ROUND(f.recent_failure_rate - f.earliest_failure_rate, 2)        AS failure_rate_increase,
    f.earliest_failures,
    f.recent_failures,
    l.earliest_users                                                  AS users_3mo_ago,
    l.recent_users                                                    AS users_last_month,
    ROUND(
        (l.recent_users - l.earliest_users) * 100.0
        / NULLIF(l.earliest_users, 0), 1
    )                                                                AS user_change_pct,
    l.earliest_logins                                                 AS logins_3mo_ago,
    l.recent_logins                                                   AS logins_last_month,
    ROUND(
        (l.recent_logins - l.earliest_logins) * 100.0
        / NULLIF(l.earliest_logins, 0), 1
    )                                                                AS login_change_pct,
    ROUND(
        COALESCE(f.recent_failure_rate - f.earliest_failure_rate, 0) * 10
        + CASE WHEN l.recent_users < l.earliest_users
               THEN (l.earliest_users - l.recent_users) * 5.0 / NULLIF(l.earliest_users, 0) * 10
               ELSE 0 END
        + CASE WHEN l.recent_logins < l.earliest_logins
               THEN (l.earliest_logins - l.recent_logins) * 1.0 / NULLIF(l.earliest_logins, 0) * 10
               ELSE 0 END
    , 1)                                                             AS tech_debt_score,
    CASE
        WHEN f.recent_failure_rate > f.earliest_failure_rate * 2
             AND l.recent_users < l.earliest_users * 0.7             THEN 'CRITICAL'
        WHEN f.recent_failure_rate > f.earliest_failure_rate * 1.5
             AND l.recent_users < l.earliest_users * 0.8             THEN 'HIGH'
        WHEN f.recent_failure_rate > f.earliest_failure_rate
             AND l.recent_users < l.earliest_users                   THEN 'MODERATE'
        WHEN f.recent_failure_rate > f.earliest_failure_rate          THEN 'WATCH'
        ELSE 'STABLE'
    END                                                              AS abandonment_risk
FROM failure_trend f
JOIN login_trend l ON f.account_name = l.account_name
WHERE f.earliest_failure_rate IS NOT NULL
  AND f.recent_failure_rate IS NOT NULL
  AND l.earliest_users IS NOT NULL
  AND l.recent_users IS NOT NULL
  AND (f.recent_failure_rate > f.earliest_failure_rate
       OR l.recent_users < l.earliest_users)
ORDER BY tech_debt_score DESC
LIMIT 30;
