-- load_dim_territory : SCD Type 1 upsert (insert new, overwrite existing)
INSERT INTO dimsalesterritory (territoryid, name, countryregioncode, territorygroup)
SELECT territoryid, name, countryregioncode, territorygroup
FROM   stg.territory_raw
ON CONFLICT (territoryid) DO UPDATE
SET    name              = EXCLUDED.name,
       countryregioncode = EXCLUDED.countryregioncode,
       territorygroup    = EXCLUDED.territorygroup;
