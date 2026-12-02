Write-Host "Creating Airflow connections ..."

# remove old versions if they exist (errors here are fine)
docker compose exec airflow airflow connections delete mssql_aw 2>$null | Out-Null
docker compose exec airflow airflow connections delete postgres_dw 2>$null | Out-Null

docker compose exec airflow airflow connections add mssql_aw --conn-type mssql --conn-host sqlserver --conn-port 1433 --conn-login sa --conn-password "YourStrong!Passw0rd" --conn-schema AW_Source

docker compose exec airflow airflow connections add postgres_dw --conn-type postgres --conn-host postgres-dw --conn-port 5432 --conn-login dw_user --conn-password dw_pass --conn-schema adventureworks_dw

Write-Host ""
Write-Host "Testing both connections (this can take up to a minute) ..."

$py = @'
from airflow.providers.microsoft.mssql.hooks.mssql import MsSqlHook
from airflow.providers.postgres.hooks.postgres import PostgresHook
print("SQL Server product count:", MsSqlHook("mssql_aw").get_first("SELECT COUNT(*) FROM Production.Product"))
print("Postgres test:", PostgresHook("postgres_dw").get_first("SELECT 1"))
'@

$py | docker compose exec -T airflow python -
