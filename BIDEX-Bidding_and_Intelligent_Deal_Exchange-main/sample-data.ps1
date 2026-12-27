# Fills the local app with demo data through its own API. The app must be running. Run it once.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$base = 'http://127.0.0.1:8080'

$bytes = New-Object byte[] 6
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$password = 'Demo-' + (-join ($bytes | ForEach-Object { $_.ToString('x2') }))

function Send($method, $path, $token, $body) {
    $p = @{ Method = $method; Uri = "$base$path" }
    if ($token) { $p.Headers = @{ Authorization = "Bearer $token" } }
    if ($body) { $p.Body = $body | ConvertTo-Json; $p.ContentType = 'application/json' }
    Invoke-RestMethod @p
}

function New-Account($name, $email, $role, $company, $categories) {
    Send POST '/auth/register' $null @{ name = $name; email = $email; password = $password; role = $role; company = $company } | Out-Null
    $token = (Invoke-RestMethod -Method Post "$base/auth/login" -Body @{ username = $email; password = $password }).access_token
    if ($categories) { Send PUT '/auth/me/categories' $token @{ categories = $categories } | Out-Null }
    $token
}

$all = 'Electronics', 'Furniture', 'Office Supplies', 'Industrial Equipment', 'Tools & Hardware'
$customer = New-Account 'Demo Buyer' 'buyer@example.test' 'CUSTOMER' 'Sample College' $null
$suppliers = @(
    New-Account 'Supplier One'   'supplier1@example.test' 'DISTRIBUTOR' 'Alpha Traders (sample)'  $all
    New-Account 'Supplier Two'   'supplier2@example.test' 'DISTRIBUTOR' 'Beta Supplies (sample)'  $all
    New-Account 'Supplier Three' 'supplier3@example.test' 'DISTRIBUTOR' 'Gamma Exports (sample)'  $all
)
@"
Sample accounts for local testing only. Password for all of them: $password
Customer:  buyer@example.test
Suppliers: supplier1@example.test, supplier2@example.test, supplier3@example.test
"@ | Set-Content -Encoding ascii sample-accounts.txt

# product, category, quantity, unit price, months ago, outcome
$items = @(
    @('Laptops',               'Electronics',          25, 48000, 5, 'Delivered'),
    @('Office chairs',         'Furniture',            60,  3200, 4, 'Delivered'),
    @('Printer paper reams',   'Office Supplies',     500,   240, 3, 'Delivered'),
    @('Projectors',            'Electronics',           8, 36000, 2, 'In Progress'),
    @('Lab workbenches',       'Furniture',            15,  9500, 2, 'Pending'),
    @('Drill machines',        'Tools & Hardware',     12,  4200, 1, 'Closed'),
    @('Air compressor',        'Industrial Equipment',  2, 72000, 0, 'Open'),
    @('Network switches',      'Electronics',          10,  6800, 0, 'Open')
)

$dates = @{}
foreach ($item in $items) {
    $name, $category, $quantity, $price, $monthsAgo, $outcome = $item
    $req = Send POST '/requirements' $customer @{
        product_name = $name; category = $category; quantity = $quantity; location = 'Chennai'
        budget = [int]($price * $quantity * 1.15); deadline_days = 30; description = "Sample request for $($name.ToLower())."
    }
    $dates[$req.id] = $monthsAgo
    $quotes = @()
    $i = 0
    foreach ($supplier in $suppliers) {
        $factor = (1.00, 0.95, 1.06)[$i]
        $quotes += Send POST "/requirements/$($req.id)/quotations" $supplier @{
            unit_price = [math]::Round($price * $factor); brand = ('Orion', 'Vertex', 'Nimbus')[$i]
            warranty_years = (2, 1, 3)[$i]; delivery_days = (10, 14, 7)[$i]; spec_match = 'Full'; notes = 'Sample quotation.'
        }
        $i++
    }
    if ($outcome -eq 'Open') { continue }
    if ($outcome -eq 'Closed') { Send POST "/requirements/$($req.id)/close" $customer $null | Out-Null; continue }

    # Accept a different supplier each time, so ratings vary.
    $pick = $req.id % 3
    Send POST "/quotations/$($quotes[$pick].id)/accept" $customer $null | Out-Null
    $order = Send POST '/orders' $customer @{ quotation_id = $quotes[$pick].id; delivery_address = 'Sample College, Chennai' }
    if ($outcome -eq 'Pending') { continue }
    Send PATCH "/orders/$($order.id)/status" $suppliers[$pick] @{ status = 'In Progress' } | Out-Null
    if ($outcome -eq 'Delivered') {
        Send PATCH "/orders/$($order.id)/status" $suppliers[$pick] @{ status = 'Delivered' } | Out-Null
        Send POST "/orders/$($order.id)/review" $customer @{ stars = (5, 4, 3)[$pick] } | Out-Null
    }
}

# The API dates everything today. Backdate the sample requirements so the monthly chart has history.
$settings = @{}
Get-Content config.properties | ForEach-Object { $k, $v = $_ -split '=', 2; $settings[$k] = $v }
$sql = ($dates.GetEnumerator() | Where-Object { $_.Value -gt 0 } | ForEach-Object {
        "UPDATE requirements SET created_at = created_at - INTERVAL $($_.Value) MONTH WHERE id = $($_.Key);" }) -join "`n"
$env:MYSQL_PWD = $settings['db.password']
try {
    $sql | & 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe' --protocol=TCP -h 127.0.0.1 -P 3307 -u bidex_app bidex
    if ($LASTEXITCODE -ne 0) { throw 'Backdating failed.' }
} finally {
    Remove-Item Env:MYSQL_PWD
}
Write-Host "Sample data created: $($items.Count) requirements. Login details are in sample-accounts.txt"
