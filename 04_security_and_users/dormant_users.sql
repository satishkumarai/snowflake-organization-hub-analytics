-- Identify dormant users across all accounts using USERS and LOGIN_HISTORY premium views
--
-- =============================================================================
-- DORMANT USER IDENTIFICATION
-- =============================================================================
-- Description:
--   Joins USERS view with LOGIN_HISTORY to find users with no logins in 90+
--   days. Classifies dormancy severity. Maps to the "Dormant users" tile.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER
--   - Premium views enabled
--
-- Views: USERS + LOGIN_HISTORY (Premium)
-- Primary time filter: event_timestamp (LOGIN_HISTORY)
-- Lookback: 365 days for login check
-- =============================================================================

WITH last_login AS (
    SELECT
        account_name,
        user_name,
        MAX(event_timestamp) AS last_login_time
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(day, -365, CURRENT_TIMESTAMP())
      AND event_timestamp < CURRENT_TIMESTAMP()
      AND is_success = 'YES'
    GROUP BY account_name, user_name
)
SELECT
    u.account_name,
    u.name                                                            AS user_name,
    u.login_name,
    u.type                                                            AS user_type,
    u.has_password,
    u.has_rsa_public_key,
    u.disabled,
    u.created_on,
    l.last_login_time,
    DATEDIFF(day, l.last_login_time, CURRENT_TIMESTAMP())            AS days_since_login,
    CASE
        WHEN l.last_login_time IS NULL THEN 'NEVER_LOGGED_IN'
        WHEN DATEDIFF(day, l.last_login_time, CURRENT_TIMESTAMP()) > 180 THEN 'DORMANT_180+'
        WHEN DATEDIFF(day, l.last_login_time, CURRENT_TIMESTAMP()) > 90  THEN 'DORMANT_90+'
    END                                                               AS dormancy_status
FROM SNOWFLAKE.ORGANIZATION_USAGE.USERS u
LEFT JOIN last_login l
  ON u.account_name = l.account_name
  AND u.name = l.user_name
WHERE u.disabled = 'false'
  AND (
      l.last_login_time IS NULL
      OR DATEDIFF(day, l.last_login_time, CURRENT_TIMESTAMP()) > 90
  )
ORDER BY days_since_login DESC NULLS FIRST;
