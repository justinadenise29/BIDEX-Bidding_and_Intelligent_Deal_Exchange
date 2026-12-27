# Creates a separate MySQL server for this project in .mysql-local (port 3307, this computer only).
# The installed MySQL80 service and its data are not touched. Passwords are random and saved to files.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$base = 'C:\Program Files\MySQL\MySQL Server 8.0'
$dir = Join-Path $PSScriptRoot '.mysql-local'
if (Test-Path $dir) { throw '.mysql-local already exists. Use start-db.ps1, or delete the folder to start over (erases data).' }
if (Get-NetTCPConnection -State Listen -LocalPort 3307 -ErrorAction SilentlyContinue) { throw 'Port 3307 is in use.' }

function New-Hex([int]$count) {
    $bytes = New-Object byte[] $count
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

New-Item -ItemType Directory $dir | Out-Null
$d = $dir.Replace('\', '/')
@"
[mysqld]
basedir="$($base.Replace('\', '/'))"
datadir="$d/data"
port=3307
bind-address=127.0.0.1
mysqlx=OFF
log-error="$d/error.log"
"@ | Set-Content -Encoding ascii "$dir\my.ini"

Write-Host 'Initialising the data folder...'
& "$base\bin\mysqld.exe" "--defaults-file=$dir\my.ini" --initialize-insecure
if ($LASTEXITCODE -ne 0) { throw 'Initialisation failed. See .mysql-local\error.log' }
& "$PSScriptRoot\start-db.ps1"

$mysql = "$base\bin\mysql.exe"
$common = '--protocol=TCP', '-h', '127.0.0.1', '-P', '3307', '-u', 'root'
function Invoke-Sql([string]$sql) {
    $sql | & $mysql @common
    if ($LASTEXITCODE -ne 0) { throw 'MySQL command failed.' }
}

$rootPass = 'Aa9!' + (New-Hex 16)
$appPass = 'Aa9!' + (New-Hex 16)
$rootPass | Set-Content -Encoding ascii "$dir\root-password.txt"
Invoke-Sql "ALTER USER 'root'@'localhost' IDENTIFIED BY '$rootPass';"

$env:MYSQL_PWD = $rootPass
try {
    foreach ($file in 'database/01_schema.sql', 'database/02_logic.sql') {
        & $mysql @common -e "source $file"
        if ($LASTEXITCODE -ne 0) { throw "Loading $file failed." }
    }
    Invoke-Sql @"
CREATE USER 'bidex_app'@'localhost' IDENTIFIED BY '$appPass';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON bidex.* TO 'bidex_app'@'localhost';
"@
} finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
}

@"
db.url=jdbc:mysql://127.0.0.1:3307/bidex?useSSL=false&allowPublicKeyRetrieval=true
db.user=bidex_app
db.password=$appPass
secret=$(New-Hex 32)
port=8080
"@ | Set-Content -Encoding ascii config.properties
Write-Host 'Database server ready. Settings are in config.properties.'
