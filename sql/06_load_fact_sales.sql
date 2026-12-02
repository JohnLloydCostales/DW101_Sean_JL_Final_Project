-- load_fact_sales : truncate and load from stg.sales_raw
-- Reloading everything is safe because the product lookup is deterministic:
-- the same OrderDate always resolves to the same product version.
TRUNCATE TABLE factsales RESTART IDENTITY;

INSERT INTO factsales
       (salesorderid, salesorderdetailid, datekey, productkey, customerkey,
        territorykey, orderqty, unitprice, linetotal)
SELECT s.salesorderid,
       s.salesorderdetailid,
       dd.datekey,
       p.productkey,
       c.customerkey,
       t.territorykey,
       s.orderqty,
       s.unitprice,
       s.linetotal
FROM   stg.sales_raw s
JOIN   dimdate            dd ON dd.fulldate    = s.orderdate::date
JOIN   dimcustomer        c  ON c.customerid   = s.customerid
JOIN   dimsalesterritory  t  ON t.territoryid  = s.territoryid
-- THE HARD PART: time-aware lookup. Pick the product VERSION that was
-- valid on the day of the sale.
JOIN   dimproduct         p  ON p.productid    = s.productid
                            AND s.orderdate   >= p.validfrom
                            AND (p.validto IS NULL OR s.orderdate < p.validto);
