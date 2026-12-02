-- =====================================================================
-- 98_verify.sql : data-quality checks for the whole pipeline
-- Run after any load. Every row should say PASS. NOT part of the DAG.
-- =====================================================================
SELECT check_name,
       expected,
       actual,
       CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END AS status
FROM (
    -- 1. nothing lost between staging and the fact table
    SELECT '01 fact rows = staged sales rows' AS check_name,
           (SELECT COUNT(*) FROM stg.sales_raw)::numeric AS expected,
           (SELECT COUNT(*) FROM factsales)::numeric     AS actual
    UNION ALL
    SELECT '02 SUM(linetotal) fact = staging',
           (SELECT COALESCE(SUM(linetotal),0) FROM stg.sales_raw),
           (SELECT COALESCE(SUM(linetotal),0) FROM factsales)
    UNION ALL
    SELECT '03 SUM(orderqty) fact = staging',
           (SELECT COALESCE(SUM(orderqty),0) FROM stg.sales_raw),
           (SELECT COALESCE(SUM(orderqty),0) FROM factsales)
    UNION ALL
    -- 2. no double loading
    SELECT '04 duplicate order lines in fact (want 0)', 0,
           (SELECT COUNT(*) FROM (SELECT 1 FROM factsales
                                  GROUP BY salesorderid, salesorderdetailid
                                  HAVING COUNT(*) > 1) d)
    UNION ALL
    -- 3. SCD Type 2 integrity
    SELECT '05 products without exactly 1 current row (want 0)', 0,
           (SELECT COUNT(*) FROM (SELECT productid FROM dimproduct
                                  GROUP BY productid
                                  HAVING SUM(CASE WHEN iscurrent THEN 1 ELSE 0 END) <> 1) x)
    UNION ALL
    SELECT '06 current price differs from source (want 0)', 0,
           (SELECT COUNT(*) FROM stg.product_raw s
            JOIN dimproduct d ON d.productid = s.productid AND d.iscurrent
            WHERE d.listprice IS DISTINCT FROM s.listprice)
    UNION ALL
    SELECT '07 gaps/overlaps between versions (want 0)', 0,
           (SELECT COUNT(*) FROM (
                SELECT validto,
                       LEAD(validfrom) OVER (PARTITION BY productid ORDER BY validfrom) AS next_from
                FROM dimproduct) v
            WHERE next_from IS NOT NULL AND validto IS DISTINCT FROM next_from)
    UNION ALL
    SELECT '08 distinct products in dim = products in source',
           (SELECT COUNT(*) FROM stg.product_raw),
           (SELECT COUNT(DISTINCT productid) FROM dimproduct)
    UNION ALL
    -- 4. the time-aware join: every sale points at the version valid on its date
    SELECT '09 sales linked to WRONG product version (want 0)', 0,
           (SELECT COUNT(*) FROM factsales f
            JOIN stg.sales_raw s ON s.salesorderid = f.salesorderid
                                AND s.salesorderdetailid = f.salesorderdetailid
            JOIN dimproduct p ON p.productkey = f.productkey
            WHERE NOT (s.orderdate >= p.validfrom
                       AND (p.validto IS NULL OR s.orderdate < p.validto)))
    UNION ALL
    -- 5. Type 1 dimensions match the source
    SELECT '10 dimcustomer rows = source customers',
           (SELECT COUNT(*) FROM stg.customer_raw),
           (SELECT COUNT(*) FROM dimcustomer)
    UNION ALL
    SELECT '11 dimsalesterritory rows = source territories',
           (SELECT COUNT(*) FROM stg.territory_raw),
           (SELECT COUNT(*) FROM dimsalesterritory)
) t
ORDER BY check_name;
