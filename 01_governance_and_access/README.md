# 01 — Governance and Access

Role grants and access delegation for Organization Hub and ORGANIZATION_USAGE views.

## Queries

| File | Purpose |
|------|---------|
| `grant_governance_viewer.sql` | Create a dedicated governance team role and grant org-wide query/policy visibility |

## Prerequisites

- GLOBALORGADMIN role in the organization account
- Knowledge of which users need access

## Application Roles Reference

| Application Role | Views Accessible |
|-----------------|-----------------|
| `SNOWFLAKE.ORG_USAGE_ADMIN` | All ORGANIZATION_USAGE views |
| `SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER` | ACCESS_HISTORY, QUERY_HISTORY, QUERY_INSIGHTS, policies |
| `SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER` | LOGIN_HISTORY, USERS, ROLES, SESSIONS |
| `SNOWFLAKE.ORGANIZATION_USAGE_VIEWER` | Metering, warehouse, storage usage |
| `SNOWFLAKE.ORGANIZATION_BILLING_VIEWER` | CONTRACT_ITEMS, RATE_SHEET, REMAINING_BALANCE |
| `SNOWFLAKE.ORGANIZATION_OBJECT_VIEWER` | DATABASES, TABLES, COLUMNS, STAGES |
