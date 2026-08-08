# Deployment Guide: Enterprise / Business Critical Edition

This guide covers **Enterprise** or **Business Critical** accounts that are ORGADMIN-enabled but do **not** have an organization account. These editions unlock the same standard views as Standard Edition, plus the ability to create an organization account for premium views.

## What You Can Run

### Immediately Executable (Standard Views)

All queries in `03_billing_and_cost/` work immediately:

| File | Purpose |
|------|---------|
| `storage_benchmark.sql` | Storage footprint across accounts |
| `cost_drivers_by_service.sql` | Credit breakdown by service type |
| `cost_allocation.sql` | Warehouse-level cost allocation |
| `cost_anomaly_detection.sql` | Anomaly detection with z-scores |
| `month_over_month_comparison.sql` | MoM spend variance |

### Partially Executable (Standard View Portions Only)

These files contain queries that mix standard and premium views. The **last query** in `warehouse_cost_benchmark.sql` (using `WAREHOUSE_METERING_HISTORY`) works:

| File | Executable Portion |
|------|-------------------|
| `02_query_health/warehouse_cost_benchmark.sql` | Last query only (WAREHOUSE_METERING_HISTORY) |

### Requires Organization Account (Premium Views)

All remaining files require premium views. See "Enabling Premium Views" below.

## Prerequisites

### 1. Verify Your Edition

```sql
SELECT SYSTEM$BOOTSTRAP_DATA_REQUEST('SYSTEM', 'ACCOUNT_EDITION');
-- Or check in Snowsight: Admin → Account → Edition
```

Must be **Enterprise** or **Business Critical** to create an organization account.

### 2. Enable ORGADMIN Role

```sql
USE ROLE ACCOUNTADMIN;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE ORGADMIN;
```

### 3. Verify Standard Views

```sql
USE ROLE ORGADMIN;

SELECT table_name
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE'
ORDER BY table_name;
```

### 4. Run Validation Script

```sql
-- Run validate_accessibility.sql (Step 4) to see your current access
-- It will show EXECUTABLE for all 03_billing_and_cost/ files
```

## Enabling Premium Views (Full Repository Access)

To access `02_query_health/`, `04_security_and_users/`, and `05_optimization_roadmap/`, you need an organization account with premium views.

### Step 1: Create the Organization Account

```sql
USE ROLE ORGADMIN;

CREATE ORGANIZATION ACCOUNT myorgaccount
  ADMIN_NAME = admin
  ADMIN_PASSWORD = '************!'
  EMAIL = 'admin@yourcompany.com'
  MUST_CHANGE_PASSWORD = true
  EDITION = enterprise;  -- or business_critical
```

> **Important considerations:**
> - You cannot convert an existing account to be the organization account
> - Creating the org account starts data population (incurs storage/compute costs)
> - If you have accounts in U.S. SnowGov Regions, create the org account there
> - Custom account locators are not supported for org accounts

### Step 2: Wait for Data Population

Premium views take **up to 2 weeks** to fully populate with historical data after org account creation.

### Step 3: Sign In to the Organization Account

Use the URL provided during creation or find it via:
```sql
USE ROLE ORGADMIN;
SHOW ORGANIZATION ACCOUNTS;
```

### Step 4: Use GLOBALORGADMIN Role

Once in the organization account:
```sql
USE ROLE GLOBALORGADMIN;

-- Verify premium views are available
SELECT table_name
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE'
ORDER BY table_name;
-- Should show 80+ views (vs ~25 in a regular account)
```

### Step 5: Run Full Repository

All 18 SQL files are now executable. Start with:
```sql
-- Validate everything
USE ROLE GLOBALORGADMIN;
-- Run validate_accessibility.sql — all files should show EXECUTABLE
```

## Delegation: Grant Access to Teams

From the organization account with GLOBALORGADMIN:

```sql
USE ROLE GLOBALORGADMIN;

-- Platform team: full governance access
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER TO ROLE PLATFORM_TEAM;

-- Security team: login/user/session visibility
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER TO ROLE SECURITY_TEAM;

-- Finance team: billing views
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_BILLING_VIEWER TO ROLE FINANCE_TEAM;

-- All views (broad)
GRANT APPLICATION ROLE SNOWFLAKE.ORG_USAGE_ADMIN TO ROLE DATA_PLATFORM_ADMIN;
```

## Cost Considerations

Premium views incur additional costs:
- **Storage** — historical data across all accounts is materialized
- **Compute** — queries against premium views run on Snowflake infrastructure

If cost is a concern but you want Organization Hub, contact Snowflake Support to discuss options. You can also request premium views be disabled later without deleting the org account.

## Capacity Contract Requirement

Premium views are available by default to organizations with a **capacity contract**. If your organization is **on-demand**:
1. Contact Snowflake Support
2. Request access to premium views
3. Support will enable them after confirming eligibility
