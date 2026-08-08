# Contributing

## Query Style Guide

All SQL in this repository follows Snowflake's ORGANIZATION_USAGE performance best practices.

### Rules

1. **Always bound the time range** on the view's primary time filter column:
   ```sql
   WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
     AND start_time < CURRENT_TIMESTAMP()
   ```

2. **Select explicit columns** — never use `SELECT *`:
   ```sql
   -- Good
   SELECT account_name, warehouse_name, credits_used ...

   -- Bad
   SELECT * FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
   ```

3. **Filter by account_name** when you don't need the full organization:
   ```sql
   WHERE account_name IN ('PROD', 'DEV')
   ```

4. **Use bounded joins** — when joining multiple ORGANIZATION_USAGE views, apply time predicates on each view independently.

5. **Materialize for dashboards** — if the same query runs on a schedule, write results to a table you own.

### File Header Template

Every SQL file must include this header:

```sql
-- <One-line description of what this file does>
--
-- =============================================================================
-- <TITLE IN CAPS>
-- =============================================================================
-- Description:
--   <What the query does and why>
--
-- Prerequisites:
--   - <Role required>
--   - <Views used and whether standard/premium>
--
-- Primary time filter: <column_name>
-- Lookback period: <N days/months>
-- =============================================================================
```

### Naming Conventions

- **Files**: `snake_case.sql` — descriptive, no section numbers
- **Folders**: `NN_category_name/` — numbered for logical ordering
- **Aliases**: `snake_case` — meaningful names, not abbreviations
- **CTEs**: Named for what they contain (`warehouse_queuing`, `monthly_cost`)

### Anti-Patterns to Avoid

- Unbounded aggregates: `SELECT COUNT(*) FROM QUERY_HISTORY`
- LIMIT without time predicate: `SELECT ... LIMIT 1`
- SELECT * on any view
- Missing NULLIF on denominators in ROUND/division

## Adding New Queries

1. Identify the correct category folder
2. Create a new `.sql` file following the header template
3. Ensure all time predicates are bounded
4. Update the root README.md cross-reference table
5. Test against your organization account

## Reporting Issues

If a query produces unexpected results or errors, check:
- Are you in the **organization account** (not a regular ORGADMIN-enabled account)?
- Is your role **GLOBALORGADMIN** or an appropriate application role?
- Has enough time elapsed for data population (up to 24h latency)?
- Is your lookback period within the 365-day retention window?
