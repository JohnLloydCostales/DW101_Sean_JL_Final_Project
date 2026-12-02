-- load_dim_date : one row per day, covering every full calendar year
-- from the earliest to the latest OrderDate in the staged sales.
-- Re-running is safe (ON CONFLICT DO NOTHING).
WITH bounds AS (
    SELECT date_trunc('year', MIN(orderdate))::date                          AS d_from,
           (date_trunc('year', MAX(orderdate)) + INTERVAL '1 year - 1 day')::date AS d_to
    FROM   stg.sales_raw
)
INSERT INTO dimdate (datekey, fulldate, year, quarter, month, monthname, day, dayofweek, dayname)
SELECT to_char(d, 'YYYYMMDD')::int,
       d::date,
       EXTRACT(YEAR    FROM d)::int,
       EXTRACT(QUARTER FROM d)::int,
       EXTRACT(MONTH   FROM d)::int,
       trim(to_char(d, 'Month')),
       EXTRACT(DAY     FROM d)::int,
       EXTRACT(ISODOW  FROM d)::int,
       trim(to_char(d, 'Day'))
FROM   bounds,
       generate_series(bounds.d_from, bounds.d_to, INTERVAL '1 day') AS g(d)
WHERE  bounds.d_from IS NOT NULL
ON CONFLICT (datekey) DO NOTHING;
