# Deployment Guide: Standard Edition Accounts

This guide covers accounts on **Standard Edition** or any **ORGADMIN-enabled account** without an organization account.

## What You Can Run

Only the `03_billing_and_cost/` folder is fully executable from your account. These queries use **standard views** available in the `ORGANIZATION_USAGE` schema of any ORGADMIN-enabled account.

| File | Purpose |
|------|---------|
| `storage_benchmark.sql` | Storage footprint across accounts (DB + stage + failsafe) |
| `cost_drivers_by_service.sql` | Credit breakdown by service type per account |
| `cost_allocation.sql` | Warehouse-level cost allocation and monthly trends |
| `cost_anomaly_detection.sql` | Current month vs. 90-day rolling average with z-scores |
| `month_over_month_comparison.sql` | MoM spend variance with service-level drill-down |

## Prerequisites

### 1. Enable ORGADMIN Role on Your Account

If not already enabled, contact your Snowflake account administrator or Snowflake Support.

### 2. Grant Access to the SNOWFLAKE Database

By default, only ACCOUNTADMIN has privileges to the shared SNOWFLAKE database. Grant it to the ORGADMIN role:

```sql
USE ROLE ACCOUNTADMIN;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE ORGADMIN;
```

### 3. Switch to ORGADMIN and Verify Access

```sql
USE ROLE ORGADMIN;

-- Verify you can see the views
SELECT table_name
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE'
ORDER BY table_name;
```

You should see approximately 25 standard views including `METERING_DAILY_HISTORY`, `WAREHOUSE_METERING_HISTORY`, `DATABASE_STORAGE_USAGE_HISTORY`, and `STAGE_STORAGE_USAGE_HISTORY`.

### 4. Verify Data Exists

```sql
SELECT COUNT(*) AS rows_available
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -7, CURRENT_DATE())
  AND usage_date < CURRENT_DATE();
```

If this returns 0, your account may not have enough history yet (latency is up to 2 hours for metering views).

## Available Database Roles (for Delegation)

In an ORGADMIN-enabled account, use these SNOWFLAKE database roles to delegate access:

| Database Role | Views Accessible |
|--------------|-----------------|
| `ORGANIZATION_BILLING_VIEWER` | CONTRACT_ITEMS, RATE_SHEET_DAILY, REMAINING_BALANCE_DAILY, USAGE_IN_CURRENCY_DAILY |
| `ORGANIZATION_USAGE_VIEWER` | METERING_DAILY_HISTORY, WAREHOUSE_METERING_HISTORY, DATABASE_STORAGE_USAGE_HISTORY, STAGE_STORAGE_USAGE_HISTORY, and others |
| `ORGANIZATION_ACCOUNTS_VIEWER` | ACCOUNTS |

```sql
-- Grant billing access to finance team
USE ROLE ACCOUNTADMIN;
GRANT DATABASE ROLE SNOWFLAKE.ORGANIZATION_BILLING_VIEWER TO ROLE FINANCE_ROLE;

-- Grant usage access to platform team
GRANT DATABASE ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE PLATFORM_TEAM;
```

## Running the Queries

```sql
USE ROLE ORGADMIN;
USE WAREHOUSE COMPUTE_WH;  -- or your preferred warehouse

-- Run any file from 03_billing_and_cost/
-- Example: detect cost anomalies
-- Copy and paste from: 03_billing_and_cost/cost_anomaly_detection.sql
```

## What You Cannot Run

The following folders require premium views (organization account only):

- `01_governance_and_access/` — Requires GLOBALORGADMIN
- `02_query_health/` — Requires QUERY_HISTORY, QUERY_INSIGHTS, WAREHOUSE_LOAD_HISTORY
- `04_security_and_users/` — Requires LOGIN_HISTORY, USERS
- `05_optimization_roadmap/` — Requires combinations of premium views

## Upgrading

To access the full repository, you need an **organization account**. See `DEPLOY_ORGANIZATION_ACCOUNT.md` for instructions on creating one, or contact Snowflake Support.
