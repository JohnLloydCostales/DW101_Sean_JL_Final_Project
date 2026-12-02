-- =====================================================================
-- Reset the warehouse to its EMPTY state (tables stay, rows are removed).
-- Use before recording the video / re-running the initial load.
-- NOT part of the DAG.
-- =====================================================================
TRUNCATE TABLE
    factsales,
    dimproduct,
    dimcustomer,
    dimsalesterritory,
    dimdate,
    stg.product_raw,
    stg.customer_raw,
    stg.territory_raw,
    stg.sales_raw
RESTART IDENTITY;
