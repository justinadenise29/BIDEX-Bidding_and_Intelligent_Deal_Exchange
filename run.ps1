# Starts the website and API together on Windows.
Set-Location $PSScriptRoot
if (Test-Path '.mysql-local') { & .\start-db.ps1 }
$java = (Get-Command java -ErrorAction SilentlyContinue).Source
if (-not $java) {
    $java = Get-ChildItem 'C:\Program Files\Eclipse Adoptium\*\bin\java.exe' -ErrorAction SilentlyContinue |
        Select-Object -Last 1 -ExpandProperty FullName
}
if (-not $java) { throw 'Java not found. Install a JDK 11 or newer.' }
& $java -cp 'out;lib/mysql-connector-j-8.4.0.jar' bidex.Main
