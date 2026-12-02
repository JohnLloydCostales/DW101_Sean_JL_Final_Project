-- load_dim_customer : SCD Type 1 upsert (insert new, overwrite existing)
INSERT INTO dimcustomer (customerid, personid, storeid, territoryid, firstname, lastname)
SELECT customerid, personid, storeid, territoryid, firstname, lastname
FROM   stg.customer_raw
ON CONFLICT (customerid) DO UPDATE
SET    personid    = EXCLUDED.personid,
       storeid     = EXCLUDED.storeid,
       territoryid = EXCLUDED.territoryid,
       firstname   = EXCLUDED.firstname,
       lastname    = EXCLUDED.lastname;
