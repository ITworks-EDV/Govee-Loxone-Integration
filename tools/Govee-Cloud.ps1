<#
  Govee Platform API (Cloud) - Szenen der H1630 testen und Loxone-Befehle erzeugen
  API-Key: Govee Home App -> Profil -> Einstellungen -> "Apply for API Key" (kommt per Mail)

  Beispiele:
    # 1) Geraete anzeigen (liefert die Device-ID / MAC fuer -Device)
    .\Govee-Cloud.ps1 -ApiKey xxxx -Geraete

    # 2) Alle Cloud-Szenen der Lampe holen -> CSV + TXT mit Loxone-POST-Bodies
    .\Govee-Cloud.ps1 -ApiKey xxxx -Device "AA:BB:CC:DD:EE:FF:11:22" -Liste

    # 3) Eine Szene testen (Name oder Teil davon)
    .\Govee-Cloud.ps1 -ApiKey xxxx -Device "AA:BB:CC:DD:EE:FF:11:22" -Szene "Aurora"
#>
param(
    [Parameter(Mandatory = $true)][string]$ApiKey,
    [string]$Sku = "H1630",
    [string]$Device,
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

if ($Geraete) {
    $r = Invoke-Govee "/user/devices"
    $r.data | Select-Object sku, device, deviceName | Format-Table -AutoSize
    return
}

if (-not $Device) { throw "Bitte -Device angeben (siehe -Geraete)." }

function Get-CloudScenes {
    $body = @{ requestId = [guid]::NewGuid().ToString(); payload = @{ sku = $Sku; device = $Device } }
    $r = Invoke-Govee "/device/scenes" $body
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($cap in $r.payload.capabilities) {
        foreach ($o in $cap.parameters.options) {
            $ctl = @{
                requestId = "lox"
                payload   = @{
                    sku = $Sku; device = $Device
                    capability = @{ type = $cap.type; instance = $cap.instance; value = $o.value }
                }
            } | ConvertTo-Json -Depth 10 -Compress
            $rows.Add([pscustomobject]@{
                Szene      = $o.name
                Instance   = $cap.instance
                Wert       = ($o.value | ConvertTo-Json -Compress)
                LoxoneBody = $ctl
            })
        }
    }
    return $rows
}

$rows = Get-CloudScenes
Write-Host "$($rows.Count) Cloud-Szenen gefunden."

if ($Liste) {
    $dir = Split-Path -Parent $MyInvocation.MyCommand.Path
    if (-not $dir) { $dir = (Get-Location).Path }
    $csv = Join-Path $dir "Govee-$Sku-Cloud-Szenen.csv"
    $txt = Join-Path $dir "Govee-$Sku-Cloud-Loxone-Bodies.txt"
    $rows | Export-Csv -Path $csv -Delimiter ";" -NoTypeInformation -Encoding UTF8
    $rows | ForEach-Object { "# $($_.Szene)`r`n$($_.LoxoneBody)`r`n" } | Set-Content -Path $txt -Encoding UTF8
    $rows | Format-Table Szene, Instance, Wert -AutoSize
    Write-Host "Gespeichert:`n  $csv`n  $txt"
}

if ($Szene) {
    $hit = $rows | Where-Object { $_.Szene -eq $Szene } | Select-Object -First 1
    if (-not $hit) { $hit = $rows | Where-Object { $_.Szene -like "*$Szene*" } | Select-Object -First 1 }
    if (-not $hit) { throw "Keine Szene gefunden, die '$Szene' enthaelt." }
    Write-Host "Sende: $($hit.Szene)  $($hit.Wert)"
    $body = $hit.LoxoneBody | ConvertFrom-Json
    $body.requestId = [guid]::NewGuid().ToString()
    $r = Invoke-Govee "/device/control" $body
    $r | ConvertTo-Json -Depth 10
}
