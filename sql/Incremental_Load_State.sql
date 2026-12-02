SELECT productkey, productid, name, listprice, validfrom, validto, iscurrent
FROM dimproduct
WHERE productid IN (SELECT productid FROM dimproduct
                    GROUP BY productid HAVING COUNT(*) > 1)
ORDER BY productid, validfrom
LIMIT 20;

SELECT p.iscurrent AS is_current_version, COUNT(*) AS fact_rows
FROM factsales f
JOIN dimproduct p ON p.productkey = f.productkey
WHERE p.productid IN (SELECT productid FROM dimproduct
                      GROUP BY productid HAVING COUNT(*) > 1)
GROUP BY p.iscurrent;

SELECT to_char(date_trunc('month', orderdate), 'YYYY-MM') AS month, COUNT(*) AS lines
FROM stg.sales_raw
GROUP BY 1
ORDER BY 1 DESC
LIMIT 8;

SELECT modifieddate::date AS modified, COUNT(*) AS changed_products
FROM stg.product_raw
WHERE productid IN (SELECT productid FROM dimproduct
                    GROUP BY productid HAVING COUNT(*) > 1)
GROUP BY 1
ORDER BY 1 DESC
LIMIT 5;

SELECT 'dimproduct' AS tbl, COUNT(*) AS rows FROM dimproduct
UNION ALL SELECT 'dimcustomer', COUNT(*) FROM dimcustomer
UNION ALL SELECT 'dimsalesterritory', COUNT(*) FROM dimsalesterritory
UNION ALL SELECT 'dimdate', COUNT(*) FROM dimdate
UNION ALL SELECT 'factsales', COUNT(*) FROM factsales;

SELECT p.productid, COUNT(DISTINCT p.productkey) AS versions,
       COUNT(DISTINCT f.unitprice) AS prices,
       COUNT(*) AS order_lines
FROM factsales f
JOIN dimproduct p ON p.productkey = f.productkey
WHERE p.productid IN (SELECT productid FROM dimproduct
                      GROUP BY productid HAVING COUNT(*) > 1)
GROUP BY p.productid
HAVING COUNT(DISTINCT p.productkey) = 2
ORDER BY prices, p.productid
LIMIT 10;

SELECT p.productid, p.productkey, p.validfrom, p.validto,
       f.unitprice, COUNT(*) AS order_lines,
       (SELECT COUNT(*) FROM factsales) AS factsales_rows
FROM factsales f
JOIN dimproduct p ON p.productkey = f.productkey
WHERE p.productid = 836
  AND f.unitprice IN (594.8300, 535.3470)
GROUP BY p.productid, p.productkey, p.validfrom, p.validto, f.unitprice
ORDER BY f.unitprice DESC;