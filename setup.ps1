# One-time setup on Windows: database, app account, config, JDBC driver, build.
# Safe to run again: an existing 'bidex' database and its data are kept.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$java = (Get-Command java -ErrorAction SilentlyContinue).Source
if (-not $java) {
    $java = Get-ChildItem 'C:\Program Files\Eclipse Adoptium\*\bin\java.exe' -ErrorAction SilentlyContinue |
        Select-Object -Last 1 -ExpandProperty FullName
}
if (-not $java) { throw 'Java not found. Install a JDK 11 or newer.' }

$mysql = (Get-Command mysql -ErrorAction SilentlyContinue).Source
if (-not $mysql) { $mysql = 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe' }
if (-not (Test-Path $mysql)) { throw 'mysql.exe not found. Install MySQL 8.' }

function Invoke-Sql([string]$sql) {
    $result = $sql | & $mysql -h 127.0.0.1 -u root -N -B
    if ($LASTEXITCODE -ne 0) { throw 'MySQL command failed (see the message above).' }
    $result
}

do {
    $secure = Read-Host 'MySQL root password (typing is hidden; type it, then press Enter)' -AsSecureString
    if ($secure.Length -eq 0) { Write-Host 'No password was received. Try again, or press Ctrl+C to stop.' }
} until ($secure.Length -gt 0)
$env:MYSQL_PWD = (New-Object Net.NetworkCredential('', $secure)).Password
try {
    $tables = [int](Invoke-Sql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='bidex';")
    if ($tables -eq 0) {
        Write-Host "No 'bidex' database found. Creating it..."
        foreach ($file in 'database/01_schema.sql', 'database/02_logic.sql') {
            & $mysql -h 127.0.0.1 -u root -e "source $file"
            if ($LASTEXITCODE -ne 0) { throw "Loading $file failed." }
        }
    } else {
        # 7 tables plus 4 views
        if ($tables -ne 11) { throw "A 'bidex' database exists but has $tables tables/views instead of 11. Nothing was changed." }
        Write-Host "Existing 'bidex' database found. Keeping it and its data."
    }

    function New-Hex([int]$count) {
        $bytes = New-Object byte[] $count
        [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
        -join ($bytes | ForEach-Object { $_.ToString('x2') })
    }
    $pass = 'Aa9!' + (New-Hex 16)
    Invoke-Sql @"
CREATE USER IF NOT EXISTS 'bidex_app'@'localhost' IDENTIFIED BY '$pass';
ALTER USER 'bidex_app'@'localhost' IDENTIFIED BY '$pass';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON bidex.* TO 'bidex_app'@'localhost';
"@
} finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
}

# ASCII: a byte-order mark would break the first key when Java reads the file.
@"
db.url=jdbc:mysql://127.0.0.1:3306/bidex?useSSL=false&allowPublicKeyRetrieval=true
db.user=bidex_app
db.password=$pass
secret=$(New-Hex 32)
port=8080
"@ | Set-Content -Encoding ascii config.properties

New-Item -ItemType Directory -Force lib | Out-Null
$jar = 'lib/mysql-connector-j-8.4.0.jar'
if (-not (Test-Path $jar)) {
    Write-Host 'Downloading the MySQL JDBC driver...'
    [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
    Invoke-WebRequest -UseBasicParsing -OutFile $jar `
        -Uri 'https://repo1.maven.org/maven2/com/mysql/mysql-connector-j/8.4.0/mysql-connector-j-8.4.0.jar'
}

& $java Build.java
if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }
Write-Host 'Setup complete. Run .\run.ps1'
