# Starts this project's own MySQL server (127.0.0.1:3307). Does nothing if it is already running.
$ErrorActionPreference = 'Stop'
if (Get-NetTCPConnection -State Listen -LocalPort 3307 -ErrorAction SilentlyContinue) {
    Write-Host 'MySQL is already listening on port 3307.'
    return
}
$ini = Join-Path $PSScriptRoot '.mysql-local\my.ini'
if (-not (Test-Path $ini)) { throw 'No local server yet. Run new-db-server.ps1 first.' }
Start-Process -WindowStyle Hidden -FilePath 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqld.exe' `
    -ArgumentList "--defaults-file=`"$ini`""
foreach ($i in 1..60) {
    Start-Sleep -Seconds 1
    if (Get-NetTCPConnection -State Listen -LocalPort 3307 -ErrorAction SilentlyContinue) {
        Write-Host 'MySQL started on port 3307.'
        return
    }
}
throw 'MySQL did not start. See .mysql-local\error.log'
