<#
  Govee Platform API (Cloud) - Szenen abrufen, testen und Loxone-Befehle erzeugen
  API-Key: Govee Home App -> Profil -> Einstellungen -> "Apply for API Key" (kommt per Mail)

  Beispiele:
    # 1) Geraete anzeigen (liefert SKU und Device-ID)
    .\Govee-Cloud.ps1 -ApiKey <KEY> -Geraete

    # 2) Alle Cloud-Szenen einer Lampe holen -> CSV + TXT (das Modell wird automatisch ermittelt)
    .\Govee-Cloud.ps1 -ApiKey <KEY> -Device "<Device-ID>" -Liste

    # 3) Eine Szene testen (exakter Name oder Teil davon)
    .\Govee-Cloud.ps1 -ApiKey <KEY> -Device "<Device-ID>" -Szene "Aurora"

  Den API-Key niemals in Skripte oder Repositories eintragen.
#>
param(
    [Parameter(Mandatory = $true)][string]$ApiKey,
    [string]$Device,
    [string]$Sku,                 # optional, wird sonst aus der Geraeteliste ermittelt
    [switch]$Geraete,
    [switch]$Liste,
    [string]$Szene
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$base = "https://openapi.api.govee.com/router/api/v1"
$headers = @{ "Govee-API-Key" = $ApiKey; "Content-Type" = "application/json" }

function Invoke-Govee([string]$Path, $Body) {
    if ($Body) {
        $json = $Body | ConvertTo-Json -Depth 10 -Compress
        return Invoke-RestMethod -Uri "$base$Path" -Method Post -Headers $headers -Body $json
    }
    return Invoke-RestMethod -Uri "$base$Path" -Method Get -Headers $headers
}

function Get-Devices {
    $r = Invoke-Govee "/user/devices"
    return $r.data
}

if ($Geraete) {
    Get-Devices | Select-Object sku, device, deviceName | Format-Table -AutoSize
    return
}

if (-not $Device) { throw "Bitte -Device angeben (siehe -Geraete)." }

# Modell (SKU) zur Device-ID automatisch ermitteln
if (-not $Sku) {
    $dev = Get-Devices | Where-Object { $_.device -eq $Device } | Select-Object -First 1
    if (-not $dev) { throw "Device-ID '$Device' nicht in der Geraeteliste gefunden (siehe -Geraete)." }
    $Sku = $dev.sku
    Write-Host "Geraet: $($dev.deviceName) ($Sku)"
}

function Get-SceneRows([string]$Path, [string]$Art) {
    $body = @{ requestId = [guid]::NewGuid().ToString(); payload = @{ sku = $Sku; device = $Device } }
    try {
        $r = Invoke-Govee $Path $body
    } catch {
        Write-Host "$Art-Szenen: Anfrage fehlgeschlagen - $($_.Exception.Message)" -ForegroundColor Yellow
        return @()
    }
    if ($r.code -and $r.code -ne 200) {
        Write-Host "$Art-Szenen: Govee meldet Code $($r.code): $($r.msg)" -ForegroundColor Yellow
        return @()
    }
    $rows = @()
    foreach ($cap in $r.payload.capabilities) {
        foreach ($o in $cap.parameters.options) {
            $ctl = @{
                requestId = "lox"
                payload   = @{
                    sku = $Sku; device = $Device
                    capability = @{ type = $cap.type; instance = $cap.instance; value = $o.value }
                }
            } | ConvertTo-Json -Depth 10 -Compress
            $rows += [pscustomobject]@{
                Art        = $Art
                Szene      = $o.name
                Instance   = $cap.instance
                Wert       = ($o.value | ConvertTo-Json -Compress)
                LoxoneBody = $ctl
            }
        }
    }
    Write-Host "$Art-Szenen: $($rows.Count) gefunden"
    return $rows
}

$rows = @()
$rows += Get-SceneRows "/device/scenes" "App"
$rows += Get-SceneRows "/device/diy-scenes" "DIY"

if ($rows.Count -eq 0) {
    Write-Host "Keine Szenen gefunden - es wurden keine Dateien geschrieben." -ForegroundColor Yellow
    return
}

if ($Liste) {
    $dir = Split-Path -Parent $MyInvocation.MyCommand.Path
    if (-not $dir) { $dir = (Get-Location).Path }
    $csv = Join-Path $dir "Govee-$Sku-Cloud-Szenen.csv"
    $txt = Join-Path $dir "Govee-$Sku-Cloud-Loxone-Bodies.txt"
    $rows | Select-Object Art, Szene, Instance, Wert, LoxoneBody |
        Export-Csv -Path $csv -Delimiter ";" -NoTypeInformation -Encoding UTF8
    ($rows | ForEach-Object { "# $($_.Art): $($_.Szene)`r`n$($_.LoxoneBody)`r`n" }) -join "`r`n" |
        Set-Content -Path $txt -Encoding UTF8
    $rows | Format-Table Art, Szene, Wert -AutoSize
    Write-Host "Gespeichert:`n  $csv`n  $txt"
}

if ($Szene) {
    $hit = $rows | Where-Object { $_.Szene -eq $Szene } | Select-Object -First 1
    if (-not $hit) { $hit = $rows | Where-Object { $_.Szene -like "*$Szene*" } | Select-Object -First 1 }
    if (-not $hit) { throw "Keine Szene gefunden, die '$Szene' enthaelt." }
    Write-Host "Sende: $($hit.Art) / $($hit.Szene)  $($hit.Wert)"
    $body = $hit.LoxoneBody | ConvertFrom-Json
    $body.requestId = [guid]::NewGuid().ToString()
    $r = Invoke-Govee "/device/control" $body
    $r | ConvertTo-Json -Depth 10
}
