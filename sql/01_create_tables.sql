-- =====================================================================
-- Phase 1: Database setup (PostgreSQL)
-- Safe to re-run: uses IF NOT EXISTS, so it never wipes existing data.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Staging layer: raw extracts from SQL Server (truncated on every run)
-- ---------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE IF NOT EXISTS stg.product_raw (
    productid       INT,
    name            VARCHAR(100),
    productnumber   VARCHAR(25),
    color           VARCHAR(15),
    standardcost    NUMERIC(19,4),
    listprice       NUMERIC(19,4),
    modifieddate    TIMESTAMP
);

CREATE TABLE IF NOT EXISTS stg.customer_raw (
    customerid      INT,
    personid        INT,
    storeid         INT,
    territoryid     INT,
    firstname       VARCHAR(50),
    lastname        VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS stg.territory_raw (
    territoryid       INT,
    name              VARCHAR(50),
    countryregioncode VARCHAR(3),
    territorygroup    VARCHAR(50)
);

-- Header + Detail joined in the source query, one row per order line
CREATE TABLE IF NOT EXISTS stg.sales_raw (
    salesorderid        INT,
    salesorderdetailid  INT,
    orderdate           TIMESTAMP,
    customerid          INT,
    territoryid         INT,
    productid           INT,
    orderqty            INT,
    unitprice           NUMERIC(19,4),
    linetotal           NUMERIC(38,6)
);

-- ---------------------------------------------------------------------
-- Dimension layer
-- ---------------------------------------------------------------------

-- DimDate: one row per calendar day. DateKey looks like 20110531.
CREATE TABLE IF NOT EXISTS dimdate (
    datekey     INT PRIMARY KEY,
    fulldate    DATE NOT NULL UNIQUE,
    year        INT,
    quarter     INT,
    month       INT,
    monthname   VARCHAR(10),
    day         INT,
    dayofweek   INT,
    dayname     VARCHAR(10)
);

-- DimProduct: SCD Type 2 (keeps history of price changes)
CREATE TABLE IF NOT EXISTS dimproduct (
    productkey      SERIAL PRIMARY KEY,      -- surrogate key (one per VERSION)
    productid       INT NOT NULL,            -- business key (same across versions)
    name            VARCHAR(100),
    productnumber   VARCHAR(25),
    color           VARCHAR(15),
    standardcost    NUMERIC(19,4),
    listprice       NUMERIC(19,4),
    validfrom       TIMESTAMP NOT NULL,
    validto         TIMESTAMP,               -- NULL = still the current version
    iscurrent       BOOLEAN NOT NULL DEFAULT TRUE
);
CREATE INDEX IF NOT EXISTS ix_dimproduct_lookup
    ON dimproduct (productid, validfrom, validto);
-- Safety net: only ONE current row per product
CREATE UNIQUE INDEX IF NOT EXISTS ux_dimproduct_current
    ON dimproduct (productid) WHERE iscurrent;

-- DimCustomer: SCD Type 1 (overwrite on change)
CREATE TABLE IF NOT EXISTS dimcustomer (
    customerkey SERIAL PRIMARY KEY,
    customerid  INT NOT NULL UNIQUE,
    personid    INT,
    storeid     INT,
    territoryid INT,
    firstname   VARCHAR(50),
    lastname    VARCHAR(50)
);

-- DimSalesTerritory: SCD Type 1 (overwrite on change)
CREATE TABLE IF NOT EXISTS dimsalesterritory (
    territorykey      SERIAL PRIMARY KEY,
    territoryid       INT NOT NULL UNIQUE,
    name              VARCHAR(50),
    countryregioncode VARCHAR(3),
    territorygroup    VARCHAR(50)
);

-- ---------------------------------------------------------------------
-- Fact layer
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS factsales (
    salesfactkey        SERIAL PRIMARY KEY,
    salesorderid        INT NOT NULL,
    salesorderdetailid  INT NOT NULL,
    datekey             INT NOT NULL REFERENCES dimdate (datekey),
    productkey          INT NOT NULL REFERENCES dimproduct (productkey),
    customerkey         INT NOT NULL REFERENCES dimcustomer (customerkey),
    territorykey        INT NOT NULL REFERENCES dimsalesterritory (territorykey),
    orderqty            INT,
    unitprice           NUMERIC(19,4),
    linetotal           NUMERIC(38,6)
);
