-- =====================================================================
-- load_dim_product : SCD Type 2 on ListPrice
--
-- A new product version becomes effective on the date the source says the
-- product was changed (Product.ModifiedDate), NOT on the day the ETL runs.
-- This lets old sales keep the old price and new sales get the new price,
-- because the fact join compares OrderDate with ValidFrom / ValidTo.
-- =====================================================================

-- 1) EXPIRE: close the current row of every product whose price changed.
--    ValidTo = the change date from the source. (If the source date is not
--    later than the row's own ValidFrom, fall back to NOW() so the version
--    never ends before it starts.)
UPDATE dimproduct d
SET    validto   = CASE WHEN s.modifieddate > d.validfrom
                        THEN s.modifieddate
                        ELSE NOW()
                   END,
       iscurrent = FALSE
FROM   stg.product_raw s
WHERE  d.productid = s.productid
  AND  d.iscurrent = TRUE
  AND  d.listprice IS DISTINCT FROM s.listprice;

-- 2) INSERT: a new current row for
--      (a) products whose current row was just expired (new version), and
--      (b) products never seen before (brand-new products).
--    ValidFrom rules:
--      * product has an expired row -> ValidFrom = that row's ValidTo
--        (no gap and no overlap between versions)
--      * product never seen before  -> 1900-01-01, so its sales history
--        (old order dates) can still find it in the fact join
INSERT INTO dimproduct
       (productid, name, productnumber, color, standardcost, listprice,
        validfrom, validto, iscurrent)
SELECT s.productid, s.name, s.productnumber, s.color, s.standardcost, s.listprice,
       COALESCE((SELECT MAX(x.validto)
                 FROM   dimproduct x
                 WHERE  x.productid = s.productid),
                TIMESTAMP '1900-01-01'),
       NULL,
       TRUE
FROM   stg.product_raw s
WHERE  NOT EXISTS (SELECT 1
                   FROM   dimproduct c
                   WHERE  c.productid = s.productid
                     AND  c.iscurrent = TRUE);
