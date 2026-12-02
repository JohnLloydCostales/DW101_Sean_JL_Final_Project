param([int]$n = 1)

$pw  = "YourStrong!Passw0rd"
$bak = "/var/opt/mssql/backups/AW_Source_$n.bak"
$sqlcmd = "/opt/mssql-tools18/bin/sqlcmd"

Write-Host "Reading backup file AW_Source_$n.bak ..."
$out = docker exec sqlserver $sqlcmd -S localhost -U sa -P $pw -C -h -1 -W -s "|" -Q "RESTORE FILELISTONLY FROM DISK='$bak'"

$rows = @($out | Where-Object { $_ -match '\|' } | ForEach-Object { ,($_.Split('|')) })
$data = ($rows | Where-Object { $_[2] -eq 'D' } | Select-Object -First 1)[0]
$log  = ($rows | Where-Object { $_[2] -eq 'L' } | Select-Object -First 1)[0]

if (-not $data -or -not $log) {
    Write-Host "Could not read the file names. Output was:"
    $out
    exit 1
}

Write-Host "Data file name: $data"
Write-Host "Log file name : $log"
Write-Host "Restoring into database AW_Source (this can take a minute) ..."

$restore = "IF DB_ID('AW_Source') IS NOT NULL ALTER DATABASE AW_Source SET SINGLE_USER WITH ROLLBACK IMMEDIATE; " +
           "RESTORE DATABASE AW_Source FROM DISK='$bak' " +
           "WITH MOVE '$data' TO '/var/opt/mssql/data/AW_Source.mdf', " +
           "MOVE '$log' TO '/var/opt/mssql/data/AW_Source_log.ldf', REPLACE; " +
           "ALTER DATABASE AW_Source SET MULTI_USER;"

docker exec sqlserver $sqlcmd -S localhost -U sa -P $pw -C -Q $restore

Write-Host ""
Write-Host "Check: number of products in the restored database:"
docker exec sqlserver $sqlcmd -S localhost -U sa -P $pw -C -d AW_Source -Q "SELECT COUNT(*) AS ProductCount FROM Production.Product"
