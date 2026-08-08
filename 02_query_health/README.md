# 02 — Query Health

Queries that surface performance issues, warehouse congestion, slow queries, and SQL anti-patterns across all organization accounts. Maps to the **Query Health** section of Organization Hub Insights.

## Queries

| File | Purpose | Hub Tile |
|------|---------|----------|
| `top_performance_issues.sql` | Most common performance insights from QUERY_INSIGHTS | Failed Queries |
| `warehouse_queuing_hotspots.sql` | Warehouses with highest queue rates and hourly patterns | Warehouse Queued Load |
| `warehouse_queuing_correlation.sql` | Correlate queuing with query failures | Warehouse Load and Queueing |
| `warehouse_cost_benchmark.sql` | Cost and queuing summary per warehouse | Warehouse Load and Queueing |
| `top_slow_queries.sql` | Top 20 slowest queries with bottleneck classification | Top Grouped Queries by Cost |
| `sql_anti_patterns.sql` | Extract anti-patterns and efficiency scorecard | Top Grouped Queries by Cost |

## Prerequisites

- Organization account with premium views enabled
- GLOBALORGADMIN role or `SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER`

## Views Used

- `SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_LOAD_HISTORY` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY` (Standard)
