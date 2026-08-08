# Deployment Guide: Organization Account (Full Access)

This guide is for accounts operating as the **organization account** with the **GLOBALORGADMIN** role. This is the only account type with full access to all premium views and the Organization Hub Insights dashboard.

## What You Can Run

**Everything.** All 18 SQL files across all 5 folders are fully executable.

| Folder | Files | Status |
|--------|-------|--------|
| `01_governance_and_access/` | 1 | EXECUTABLE |
| `02_query_health/` | 6 | EXECUTABLE |
| `03_billing_and_cost/` | 5 | EXECUTABLE |
| `04_security_and_users/` | 3 | EXECUTABLE |
| `05_optimization_roadmap/` | 4 | EXECUTABLE |

## Prerequisites Checklist

### 1. Confirm You're in the Organization Account

```sql
-- The GLOBALORGADMIN role only exists in the organization account
USE ROLE GLOBALORGADMIN;
-- If this fails, you're not in the organization account
```

### 2. Verify Premium Views Are Populated

```sql
SELECT table_name
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE'
ORDER BY table_name;
```

Expected: **80+ views** (standard + premium). If you see only ~25, premium views haven't finished populating (allow up to 2 weeks after org account creation).

### 3. Verify Data Freshness

```sql
-- Check that premium views have recent data
SELECT MAX(start_time) AS latest_data
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -2, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP();

SELECT MAX(event_timestamp) AS latest_login
FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
WHERE event_timestamp >= DATEADD(day, -2, CURRENT_TIMESTAMP())
  AND event_timestamp < CURRENT_TIMESTAMP();
```

If NULL, data hasn't reached the 24-hour latency window yet.

### 4. Confirm Capacity Contract

```sql
-- Check remaining balance (will error if no capacity contract)
SELECT *
FROM SNOWFLAKE.ORGANIZATION_USAGE.REMAINING_BALANCE_DAILY
WHERE date = CURRENT_DATE() - 1;
```

If this errors, you may be on-demand. Contact Snowflake Support to enable premium views.

### 5. Run Full Validation

```sql
-- Run validate_accessibility.sql (Step 4)
-- All 18 files should show EXECUTABLE with 0 missing views
```

## Recommended Execution Order

### First Run: Quick Health Check

```sql
USE ROLE GLOBALORGADMIN;
USE WAREHOUSE COMPUTE_WH;

-- 1. See what you're spending
-- Run: 03_billing_and_cost/cost_drivers_by_service.sql

-- 2. Check for cost anomalies
-- Run: 03_billing_and_cost/cost_anomaly_detection.sql

-- 3. Find performance issues
-- Run: 02_query_health/top_performance_issues.sql

-- 4. Identify dormant users
-- Run: 04_security_and_users/dormant_users.sql
```

### Second Run: Deep Analysis

```sql
-- 5. Warehouse queuing analysis
-- Run: 02_query_health/warehouse_queuing_hotspots.sql
-- Run: 02_query_health/warehouse_queuing_correlation.sql

-- 6. Slow query patterns
-- Run: 02_query_health/top_slow_queries.sql

-- 7. Month-over-month cost variance
-- Run: 03_billing_and_cost/month_over_month_comparison.sql
```

### Third Run: Optimization Roadmap

```sql
-- 8. Credit efficiency outliers
-- Run: 05_optimization_roadmap/credit_efficiency_outliers.sql

-- 9. Technical debt indicators
-- Run: 05_optimization_roadmap/technical_debt_predictor.sql

-- 10. Consolidated remediation plan (run last — depends on patterns from above)
-- Run: 05_optimization_roadmap/prioritized_remediation_roadmap.sql
```

## Delegating Access to Teams

### Application Roles (Organization Account Only)

| Role | Best For | Access |
|------|----------|--------|
| `SNOWFLAKE.ORG_USAGE_ADMIN` | Data Platform Admins | All views |
| `SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER` | Platform/Analytics Teams | QUERY_HISTORY, QUERY_INSIGHTS, ACCESS_HISTORY, policies |
| `SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER` | Security/Compliance Teams | LOGIN_HISTORY, USERS, ROLES, SESSIONS, TRUST_CENTER |
| `SNOWFLAKE.ORGANIZATION_USAGE_VIEWER` | FinOps Teams | Metering, warehouse, storage, task history |
| `SNOWFLAKE.ORGANIZATION_BILLING_VIEWER` | Finance Teams | CONTRACT_ITEMS, RATE_SHEET, REMAINING_BALANCE |
| `SNOWFLAKE.ORGANIZATION_OBJECT_VIEWER` | Data Governance Teams | DATABASES, TABLES, COLUMNS, TAGS, STAGES |

### Setup Script

```sql
USE ROLE GLOBALORGADMIN;

-- Run the full governance grant setup
-- File: 01_governance_and_access/grant_governance_viewer.sql

-- Additional team-specific grants:

-- Security team
CREATE ROLE IF NOT EXISTS SECURITY_OPS;
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER TO ROLE SECURITY_OPS;
GRANT ROLE SECURITY_OPS TO USER security_analyst;

-- FinOps team
CREATE ROLE IF NOT EXISTS FINOPS_TEAM;
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE FINOPS_TEAM;
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_BILLING_VIEWER TO ROLE FINOPS_TEAM;
GRANT ROLE FINOPS_TEAM TO USER cost_analyst;
```

## Scheduling Recurring Analysis

For dashboards that run on a schedule, materialize results to avoid repeated premium view scans:

```sql
-- Create a table for recurring cost anomaly monitoring
CREATE TABLE IF NOT EXISTS org_analytics.cost_anomalies AS
SELECT * FROM (
    -- Paste cost_anomaly_detection.sql query here
);

-- Create a task to refresh daily
CREATE TASK refresh_cost_anomalies
  WAREHOUSE = COMPUTE_WH
  SCHEDULE = 'USING CRON 0 6 * * * UTC'
AS
  INSERT OVERWRITE INTO org_analytics.cost_anomalies
  SELECT * FROM (
      -- Paste cost_anomaly_detection.sql query here
  );
```

## Organization Hub UI Access

With GLOBALORGADMIN, you also have access to the visual Organization Hub:

1. Sign in to Snowsight (organization account)
2. Switch to **GLOBALORGADMIN** role
3. Navigate: **Organization Hub → Insights**

The Insights dashboard provides the same data as these queries in an interactive tile format. Use the SQL queries for deeper analysis and automation.

## Troubleshooting

| Issue | Resolution |
|-------|-----------|
| "Object does not exist" on premium views | Wait up to 2 weeks for data population after org account creation |
| "Insufficient privileges" | Ensure you're using GLOBALORGADMIN, not ORGADMIN |
| Queries return 0 rows | Check view latency (up to 24 hours) — data may not be fresh yet |
| "Insights unavailable" in UI | Premium views not enabled — confirm capacity contract |
| Very slow queries | Add `account_name IN (...)` filters; avoid unbounded time ranges |
