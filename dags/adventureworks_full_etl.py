"""
adventureworks_full_etl
SQL Server (AdventureWorks) -> Airflow -> PostgreSQL data warehouse

Step 1  Extract & Stage   : 4 extract tasks (truncate + load into stg.*)
Step 2  Load Dimensions   : product (SCD Type 2), customer (Type 1),
                            territory (Type 1), date
Step 3  Load Fact         : factsales with the time-aware product lookup
"""
from datetime import datetime

from airflow import DAG
from airflow.exceptions import AirflowException
from airflow.operators.python import PythonOperator
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator
from airflow.providers.microsoft.mssql.hooks.mssql import MsSqlHook
from airflow.providers.postgres.hooks.postgres import PostgresHook
from psycopg2.extras import execute_values

MSSQL_CONN_ID = "mssql_aw"
POSTGRES_CONN_ID = "postgres_dw"


# ---------------------------------------------------------------------
# Generic extract: run a query on SQL Server, truncate + load a stg table
# ---------------------------------------------------------------------
def extract_to_stage(query, stage_table, columns):
    mssql = MsSqlHook(mssql_conn_id=MSSQL_CONN_ID)
    rows = mssql.get_records(query)
    print(f"Extracted {len(rows)} rows from SQL Server for {stage_table}")

    pg = PostgresHook(postgres_conn_id=POSTGRES_CONN_ID)
    conn = pg.get_conn()
    try:
        cur = conn.cursor()
        cur.execute(f"TRUNCATE TABLE {stage_table}")
        if rows:
            execute_values(
                cur,
                f"INSERT INTO {stage_table} ({', '.join(columns)}) VALUES %s",
                [tuple(r) for r in rows],
                page_size=5000,
            )
        conn.commit()
    finally:
        conn.close()
    print(f"Loaded {len(rows)} rows into {stage_table}")


PRODUCT_QUERY = """
SELECT ProductID, Name, ProductNumber, Color, StandardCost, ListPrice, ModifiedDate
FROM Production.Product
"""

CUSTOMER_QUERY = """
SELECT c.CustomerID, c.PersonID, c.StoreID, c.TerritoryID,
       p.FirstName, p.LastName
FROM Sales.Customer AS c
LEFT JOIN Person.Person AS p
       ON c.PersonID = p.BusinessEntityID
"""

TERRITORY_QUERY = """
SELECT TerritoryID, Name, CountryRegionCode, [Group] AS TerritoryGroup
FROM Sales.SalesTerritory
"""

# Header + Detail joined in the SOURCE query (one row per order line)
SALES_QUERY = """
SELECT h.SalesOrderID, d.SalesOrderDetailID, h.OrderDate,
       h.CustomerID, h.TerritoryID,
       d.ProductID, d.OrderQty, d.UnitPrice, d.LineTotal
FROM Sales.SalesOrderHeader AS h
JOIN Sales.SalesOrderDetail AS d
  ON h.SalesOrderID = d.SalesOrderID
"""


def validate_fact_sales():
    """Every staged sales line must end up in FactSales. Fail loudly if not."""
    pg = PostgresHook(postgres_conn_id=POSTGRES_CONN_ID)
    staged = pg.get_first("SELECT COUNT(*) FROM stg.sales_raw")[0]
    loaded = pg.get_first("SELECT COUNT(*) FROM factsales")[0]
    print(f"stg.sales_raw rows: {staged} | factsales rows: {loaded}")
    if staged != loaded:
        raise AirflowException(
            f"{staged - loaded} sales rows were not loaded into FactSales "
            "(a lookup did not match - check DimProduct ValidFrom/ValidTo)."
        )


with DAG(
    dag_id="adventureworks_full_etl",
    description="AdventureWorks SQL Server -> PostgreSQL DW (SCD Type 2 products)",
    start_date=datetime(2026, 1, 1),
    schedule=None,          # triggered manually
    catchup=False,
    template_searchpath=["/opt/airflow/sql"],
    tags=["dw1", "final-project"],
) as dag:

    # ---------------- Step 1: Extract & Stage ----------------
    extract_product = PythonOperator(
        task_id="extract_product",
        python_callable=extract_to_stage,
        op_kwargs={
            "query": PRODUCT_QUERY,
            "stage_table": "stg.product_raw",
            "columns": ["productid", "name", "productnumber", "color",
                        "standardcost", "listprice", "modifieddate"],
        },
    )

    extract_customer = PythonOperator(
        task_id="extract_customer",
        python_callable=extract_to_stage,
        op_kwargs={
            "query": CUSTOMER_QUERY,
            "stage_table": "stg.customer_raw",
            "columns": ["customerid", "personid", "storeid", "territoryid",
                        "firstname", "lastname"],
        },
    )

    extract_territory = PythonOperator(
        task_id="extract_territory",
        python_callable=extract_to_stage,
        op_kwargs={
            "query": TERRITORY_QUERY,
            "stage_table": "stg.territory_raw",
            "columns": ["territoryid", "name", "countryregioncode",
                        "territorygroup"],
        },
    )

    extract_sales_fact = PythonOperator(
        task_id="extract_sales_fact",
        python_callable=extract_to_stage,
        op_kwargs={
            "query": SALES_QUERY,
            "stage_table": "stg.sales_raw",
            "columns": ["salesorderid", "salesorderdetailid", "orderdate",
                        "customerid", "territoryid", "productid", "orderqty",
                        "unitprice", "linetotal"],
        },
    )

    # ---------------- Step 2: Load Dimensions ----------------
    load_dim_product = SQLExecuteQueryOperator(
        task_id="load_dim_product",
        conn_id=POSTGRES_CONN_ID,
        sql="02_load_dim_product.sql",          # SCD Type 2
    )

    load_dim_customer = SQLExecuteQueryOperator(
        task_id="load_dim_customer",
        conn_id=POSTGRES_CONN_ID,
        sql="03_load_dim_customer.sql",         # Type 1 upsert
    )

    load_dim_territory = SQLExecuteQueryOperator(
        task_id="load_dim_territory",
        conn_id=POSTGRES_CONN_ID,
        sql="04_load_dim_territory.sql",        # Type 1 upsert
    )

    load_dim_date = SQLExecuteQueryOperator(
        task_id="load_dim_date",
        conn_id=POSTGRES_CONN_ID,
        sql="05_load_dim_date.sql",
    )

    # ---------------- Step 3: Load Fact ----------------
    load_fact_sales = SQLExecuteQueryOperator(
        task_id="load_fact_sales",
        conn_id=POSTGRES_CONN_ID,
        sql="06_load_fact_sales.sql",           # time-aware product lookup
    )

    validate_fact = PythonOperator(
        task_id="validate_fact_sales",
        python_callable=validate_fact_sales,
    )

    # ---------------- Dependencies ----------------
    extract_product >> load_dim_product
    extract_customer >> load_dim_customer
    extract_territory >> load_dim_territory
    extract_sales_fact >> load_dim_date

    [load_dim_product, load_dim_customer, load_dim_territory, load_dim_date] \
        >> load_fact_sales >> validate_fact
