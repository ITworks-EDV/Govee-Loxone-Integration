<#
  Govee LAN-Steuerung (UDP 4003) - Szenen fuer Loxone vorbereiten und testen
  Getestet gedacht fuer: Windows PowerShell 5.1 / PowerShell 7

  Beispiele:
    # 1) Alle Szenen der H1630 holen und Loxone-Befehle erzeugen (CSV + TXT neben dem Skript)
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -Liste

    # 2) Eine Szene direkt an die Lampe schicken (Name wie in der CSV, Teilstring reicht)
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -Szene "Sunrise"

    # Andere Lampe:  -Sku H60B3 -Ip <IP der H60B3>
    # 2b) Dieselbe Szene in anderer Paket-Variante probieren (Auto | Standard | Ohne02 | Ohne51 | Roh | NurCode)
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -Szene "Sunrise" -Variante Ohne02

    # 4) Segmente: herausfinden, welches das untere Licht ist, dann gezielt setzen
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -SegmentTest
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -Segment 4 -Farbe 255,180,80 -SegHell 60

    # 5) Stream-Modus (andere Segment-Methode, z.B. Lantern = 4 Slots, Uplighter = 8 Slots)
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -StreamTest -Slots 4
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -Stream "255,180,80;0,0,0;0,0,0;0,0,0"
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -StreamAus

    # 6) Uplighter-Bereiche (H60B0/H60B3): Oben, Seite, Unten getrennt schalten
    .\Govee-Szenen.ps1 -Ip <IP> -Zone Unten -Kelvin 3000 -Prozent 60
    .\Govee-Szenen.ps1 -Ip <IP> -Zone Seite -Farbe 255,0,80 -Prozent 40
    .\Govee-Szenen.ps1 -Ip <IP> -Zone Oben -Aus

    # 7) Seitenlicht bunt, Segment 1..8 einzeln (wie in der Govee-App)
    .\Govee-Szenen.ps1 -Ip <IP> -SeiteBunt "255,0,0;255,120,0;255,255,0;0,255,0;0,255,255;0,0,255;160,0,255;255,0,160" -Prozent 70

    # 3) Ein/Aus ueber ptReal testen (prueft, ob ptReal auf der Lampe grundsaetzlich geht)
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -PtRealEin
    .\Govee-Szenen.ps1 -Ip 192.168.0.10 -PtRealAus

  Falls Skripte blockiert sind:  Set-ExecutionPolicy -Scope Process Bypass
#>
param(
    [Parameter(Mandatory = $true)][string]$Ip,
    [string]$Sku = "H1630",
    [switch]$Liste,
    [string]$Szene,
    [switch]$PtRealEin,
    [switch]$PtRealAus,
    [int[]]$Segment,                 # z.B. -Segment 4  oder  -Segment 1,2
    [int[]]$Farbe = @(255, 255, 255), # R,G,B
    [int]$SegHell = -1,              # 0..100 Helligkeit nur fuer diese Segmente
    [switch]$SegmentTest,            # Segmente 1..15 nacheinander rot aufleuchten lassen (ptReal 33 05 15)
    [switch]$StreamTest,             # Stream-Modus ("razer"): Slots nacheinander rot (fuer H1630 Lantern / Uplighter)
    [int]$Slots = 8,                 # Anzahl Slots im Stream-Modus (Lantern 4, Uplighter 8)
    [string]$Stream,                 # z.B. -Stream "255,0,0;0,0,0;0,0,255;0,0,0"  (eine Farbe pro Slot)
    [switch]$StreamAus,              # Stream-Modus beenden
    [ValidateSet("Oben", "Seite", "Unten")][string]$Zone,  # Uplighter-Bereich (H60B0/H60B3)
    [int]$Kelvin = 0,                # Weisston 2700..6500 (Unten nur Weiss!)
    [int]$Prozent = -1,              # Helligkeit des Bereichs 1..100
    [switch]$Aus,                    # Bereich ausschalten
    [string]$SeiteBunt,              # Seitenlicht pro Segment: "R,G,B;R,G,B;..." (bis 8 Farben, Segment 1..8)
    [ValidateSet("Auto", "Standard", "Ohne02", "Ohne51", "NurCode", "Roh")][string]$Variante = "Auto"
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ---------- Paket-Helfer ----------

# 20-Byte-Paket: bis 19 Bytes Nutzdaten mit Nullen auffuellen, Byte 20 = XOR ueber die ersten 19
function New-GoveePacket([int[]]$Bytes) {
    $p = New-Object byte[] 20
    for ($i = 0; $i -lt $Bytes.Count -and $i -lt 19; $i++) { $p[$i] = [byte]$Bytes[$i] }
    $x = 0
    for ($i = 0; $i -lt 19; $i++) { $x = $x -bxor $p[$i] }
    $p[19] = [byte]$x
    return ,$p
}

function ConvertTo-B64([byte[]]$p) { [Convert]::ToBase64String($p) }

# Szene -> Liste von Base64-Paketen fuer ptReal
#   mit scenceParam:  a3 00 01 NN 02 <param...> | a3 01 ... | a3 ff ...  und danach 33 05 04 <code LE>
#   ohne scenceParam: nur 33 05 04 <code LE>
#   Variante: Standard = 01 NN 02 + Param | Ohne02 = 01 NN + Param | Ohne51 = 3 Byte "51 LL LL" weg, dann wie Ohne02
#             Roh = Param ohne Kopf | NurCode = nur 33 05 04
#             Auto = nach sceneType/erstem Byte: Typ 2/4 -> Standard, Start 0a -> Ohne02, Start 51 -> Ohne51

function Resolve-Variante([string]$ParamB64, [string]$Var) {
    if ($Var -ne "Auto") { return $Var }
    if (-not $ParamB64) { return "NurCode" }
    $first = [Convert]::FromBase64String($ParamB64)[0]
    if ($first -eq 0x0A) { return "Ohne02" }
    if ($first -eq 0x51) { return "Ohne51" }
    return "Standard"
}

function Get-SceneCommands([string]$ParamB64, [int]$Code, [string]$Var = "Standard") {
    $out = New-Object System.Collections.Generic.List[string]
    if ($ParamB64 -and $Var -ne "NurCode") {
        $param = [Convert]::FromBase64String($ParamB64)
        if ($Var -eq "Ohne51" -and $param.Length -gt 3 -and $param[0] -eq 0x51) {
            $param = $param[3..($param.Length - 1)]
        }
        $stream = New-Object System.Collections.Generic.List[int]
        if ($Var -ne "Roh") { $stream.Add(1); $stream.Add(0) }
        if ($Var -eq "Standard") { $stream.Add(2) }
        foreach ($b in $param) { $stream.Add([int]$b) }

        $chunks = New-Object System.Collections.Generic.List[object]
        for ($i = 0; $i -lt $stream.Count; $i += 17) {
            $len = [Math]::Min(17, $stream.Count - $i)
            $chunks.Add([int[]]$stream.GetRange($i, $len).ToArray())
        }
        if ($chunks.Count -eq 1) { $chunks.Add([int[]]@()) }   # immer mindestens ein a3-ff-Abschluss
        if ($Var -ne "Roh") { $chunks[0][1] = $chunks.Count }  # Anzahl Pakete

        for ($i = 0; $i -lt $chunks.Count; $i++) {
            if ($i -eq $chunks.Count - 1) { $idx = 0xFF } else { $idx = $i }
            $out.Add((ConvertTo-B64 (New-GoveePacket (@(0xA3, $idx) + $chunks[$i]))))
        }
    }
    $out.Add((ConvertTo-B64 (New-GoveePacket @(0x33, 0x05, 0x04, ($Code -band 0xFF), (($Code -shr 8) -band 0xFF)))))
    return ,$out.ToArray()
}

function Get-PtRealJson([string[]]$Commands) {
    $list = ($Commands | ForEach-Object { '"' + $_ + '"' }) -join ","
    return '{"msg":{"cmd":"ptReal","data":{"command":[' + $list + ']}}}'
}

function Send-Govee([string]$Json) {
    $udp = New-Object System.Net.Sockets.UdpClient
    try {
        $bytes = [Text.Encoding]::ASCII.GetBytes($Json)
        [void]$udp.Send($bytes, $bytes.Length, $Ip, 4003)
    } finally { $udp.Close() }
    Write-Host "Gesendet ($($Json.Length) Zeichen): $Json"
}

# ---------- Szenenliste von Govee holen ----------

function Get-SceneLibrary {
    $url = "https://app2.govee.com/appsku/v1/light-effect-libraries?sku=$Sku"
    $headers = @{ "AppVersion" = "6.3.11"; "Content-Type" = "application/json" }
    $r = Invoke-RestMethod -Uri $url -Headers $headers -Method Get
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($cat in $r.data.categories) {
        foreach ($sc in $cat.scenes) {
            foreach ($le in $sc.lightEffects) {
                $code = $le.sceneCode
                if (-not $code) { $code = $sc.sceneCode }
                if (-not $code) { continue }
                $name = $sc.sceneName
                if ($le.scenceName -and $le.scenceName -ne $sc.sceneName) { $name = "$name - $($le.scenceName)" }
                $var = Resolve-Variante $le.scenceParam $Variante
                $cmds = Get-SceneCommands $le.scenceParam ([int]$code) $var
                $json = Get-PtRealJson $cmds
                $start = ""
                if ($le.scenceParam) {
                    $raw = [Convert]::FromBase64String($le.scenceParam)
                    $start = (($raw | Select-Object -First 6) | ForEach-Object { $_.ToString("x2") }) -join " "
                }
                $rows.Add([pscustomobject]@{
                    Kategorie   = $cat.categoryName
                    Szene       = $name
                    SceneCode   = [int]$code
                    SceneType   = $le.sceneType
                    ParamBytes  = $(if ($le.scenceParam) { [Convert]::FromBase64String($le.scenceParam).Length } else { 0 })
                    ParamStart  = $start
                    Variante    = $var
                    Pakete      = $cmds.Count
                    Zeichen     = $json.Length
                    LoxoneBefehl = $json
                })
            }
        }
    }
    return $rows
}

# ---------- Segmente ----------
#   Farbe:      33 05 15 01 R G B 00 00 00 00 00 M1 M2 ...  (M1/M2 = Bitmaske, Segment 1 = Bit 0)
#   Helligkeit: 33 05 15 02 H M1 M2 ...                       (H = 0..100)

function Get-SegMask([int[]]$Segs) {
    $m = 0
    foreach ($s in $Segs) { $m = $m -bor (1 -shl ($s - 1)) }
    return $m
}

function Get-SegColorJson([int[]]$Segs, [int[]]$Rgb) {
    $m = Get-SegMask $Segs
    $p = New-GoveePacket @(0x33, 0x05, 0x15, 0x01, $Rgb[0], $Rgb[1], $Rgb[2], 0, 0, 0, 0, 0, ($m -band 0xFF), (($m -shr 8) -band 0xFF))
    return Get-PtRealJson @(ConvertTo-B64 $p)
}

function Get-SegBrightJson([int[]]$Segs, [int]$Hell) {
    $m = Get-SegMask $Segs
    $p = New-GoveePacket @(0x33, 0x05, 0x15, 0x02, $Hell, ($m -band 0xFF), (($m -shr 8) -band 0xFF))
    return Get-PtRealJson @(ConvertTo-B64 $p)
}

# ---------- Uplighter-Bereiche (H60B0, vermutlich auch H60B3) ----------
#   Bereich an/aus:  33 30 <B> 01|00            B: 1 = Oben (Ripple/Nebula), 2 = Seite, 3 = Unten
#   Oben  Farbe:     33 05 2c 01 01 R G B KK KK   Helligkeit: 33 05 2c 01 02 <1..100>
#   Seite Farbe:     33 05 2c 02 01 R G B KK KK FF  Helligkeit: 33 05 2c 02 02 <1..100> FF
#   Unten Weiss:     33 05 2c 03 01 KK KK        Helligkeit: 33 05 2c 03 02 <1..100>
#   Alle Pakete gehen zusammen in EINEM ptReal-Befehl raus -> ein Loxone-Befehl reicht.

function Get-ZoneJson([string]$Z, [switch]$Off, [int[]]$Rgb, [int]$K, [int]$Pct) {
    $nr = @{ "Oben" = 1; "Seite" = 2; "Unten" = 3 }[$Z]
    $frames = New-Object System.Collections.Generic.List[string]
    if ($Off) {
        $frames.Add((ConvertTo-B64 (New-GoveePacket @(0x33, 0x30, $nr, 0x00))))
        return Get-PtRealJson $frames.ToArray()
    }
    $frames.Add((ConvertTo-B64 (New-GoveePacket @(0x33, 0x30, $nr, 0x01))))
    $kh = ($K -shr 8) -band 0xFF; $kl = $K -band 0xFF
    if ($Z -eq "Unten") {
        if ($K -gt 0) { $frames.Add((ConvertTo-B64 (New-GoveePacket @(0x33, 0x05, 0x2C, 0x03, 0x01, $kh, $kl)))) }
    } else {
        $farbe = @(0x33, 0x05, 0x2C, $nr, 0x01)
        if ($K -gt 0) { $farbe += @(0, 0, 0, $kh, $kl) } else { $farbe += @($Rgb[0], $Rgb[1], $Rgb[2], 0, 0) }
        if ($Z -eq "Seite") { $farbe += @(0xFF) }
        $frames.Add((ConvertTo-B64 (New-GoveePacket $farbe)))
    }
    if ($Pct -ge 1) {
        $hell = @(0x33, 0x05, 0x2C, $nr, 0x02, [Math]::Min(100, $Pct))
        if ($Z -eq "Seite") { $hell += @(0xFF) }
        $frames.Add((ConvertTo-B64 (New-GoveePacket $hell)))
    }
    return Get-PtRealJson $frames.ToArray()
}

# Seitenlicht bunt: 33 05 2c 02 01 R G B 00 00 <Maske>   (Bit 0 = Segment 1 ... Bit 7 = Segment 8, FF = alle)
# Gleiche Farben werden zu einer Maske zusammengefasst -> max. 1 + 8 Pakete in einem ptReal-Befehl
function Get-SideColorsJson([string]$Spec) {
    $cols = $Spec.Split(";") | Where-Object { $_.Trim() -ne "" }
    if ($cols.Count -gt 8) { throw "Maximal 8 Segmente." }
    $groups = [ordered]@{}
    for ($i = 0; $i -lt $cols.Count; $i++) {
        $key = ($cols[$i].Split(",") | ForEach-Object { [int]$_.Trim() }) -join ","
        if (-not $groups.Contains($key)) { $groups[$key] = 0 }
        $groups[$key] = $groups[$key] -bor (1 -shl $i)
    }
    $frames = New-Object System.Collections.Generic.List[string]
    $frames.Add((ConvertTo-B64 (New-GoveePacket @(0x33, 0x30, 0x02, 0x01))))
    foreach ($k in $groups.Keys) {
        $rgb = [int[]]$k.Split(",")
        $frames.Add((ConvertTo-B64 (New-GoveePacket @(0x33, 0x05, 0x2C, 0x02, 0x01, $rgb[0], $rgb[1], $rgb[2], 0, 0, $groups[$k]))))
    }
    return Get-PtRealJson $frames.ToArray()
}

if ($SeiteBunt) {
    Send-Govee '{"msg":{"cmd":"razer","data":{"pt":"uwABsQAL"}}}'
    Start-Sleep -Milliseconds 200
    Send-Govee (Get-SideColorsJson $SeiteBunt)
    if ($Prozent -ge 1) {
        Start-Sleep -Milliseconds 200
        Send-Govee (Get-PtRealJson @(ConvertTo-B64 (New-GoveePacket @(0x33, 0x05, 0x2C, 0x02, 0x02, [Math]::Min(100, $Prozent), 0xFF))))
    }
    return
}

if ($Zone) {
    $farbeGesetzt = $PSBoundParameters.ContainsKey("Farbe")
    if ($Zone -eq "Unten" -and $Kelvin -eq 0 -and -not $Aus) { $Kelvin = 3000 }
    if ($Zone -ne "Unten" -and -not $farbeGesetzt -and $Kelvin -eq 0) { $Kelvin = 3000 }
    if ($Kelvin -gt 0) { $Kelvin = [Math]::Max(2700, [Math]::Min(6500, $Kelvin)) }
    # Falls die Lampe noch im Stream-Modus haengt, zuerst freigeben
    Send-Govee '{"msg":{"cmd":"razer","data":{"pt":"uwABsQAL"}}}'
    Start-Sleep -Milliseconds 200
    Send-Govee (Get-ZoneJson $Zone -Off:$Aus -Rgb $Farbe -K $Kelvin -Pct $Prozent)
    return
}

# ---------- Stream-Modus ("razer") ----------
#   Einschalten: BB 00 01 B1 01 0A   Ausschalten: BB 00 01 B1 00 0B
#   Farbbild:    BB 00 LL B0 01 N  R G B ...  XOR     (LL = 2 + 3*N)

function Get-RazerJson([int[]]$Bytes) {
    $x = 0
    foreach ($b in $Bytes) { $x = $x -bxor $b }
    $all = [byte[]]($Bytes + @($x))
    return '{"msg":{"cmd":"razer","data":{"pt":"' + [Convert]::ToBase64String($all) + '"}}}'
}

function Get-RazerFrameJson([object[]]$Colors) {
    $n = $Colors.Count
    $b = @(0xBB, 0x00, (2 + 3 * $n), 0xB0, 0x01, $n)
    foreach ($c in $Colors) { $b += @([int]$c[0], [int]$c[1], [int]$c[2]) }
    return Get-RazerJson $b
}

$RazerEin = Get-RazerJson @(0xBB, 0x00, 0x01, 0xB1, 0x01)
$RazerAus = Get-RazerJson @(0xBB, 0x00, 0x01, 0xB1, 0x00)

if ($StreamAus) { Send-Govee $RazerAus; return }

if ($StreamTest) {
    Send-Govee '{"msg":{"cmd":"turn","data":{"value":1}}}'
    Start-Sleep -Milliseconds 300
    Send-Govee $RazerEin
    Start-Sleep -Milliseconds 250
    for ($i = 0; $i -lt $Slots; $i++) {
        $cols = @()
        for ($k = 0; $k -lt $Slots; $k++) { if ($k -eq $i) { $cols += ,@(255, 0, 0) } else { $cols += ,@(0, 0, 30) } }
        Write-Host "`n>>> Slot $($i + 1) von $Slots ist jetzt ROT (Rest schwach blau)" -ForegroundColor Yellow
        Send-Govee (Get-RazerFrameJson $cols)
        Start-Sleep -Seconds 3
    }
    Send-Govee $RazerAus
    return
}

if ($Stream) {
    $cols = @()
    foreach ($t in $Stream.Split(";")) { $cols += ,([int[]]$t.Split(",")) }
    Send-Govee $RazerEin
    Start-Sleep -Milliseconds 250
    Send-Govee (Get-RazerFrameJson $cols)
    return
}

if ($SegmentTest) {
    Send-Govee '{"msg":{"cmd":"turn","data":{"value":1}}}'
    Start-Sleep -Milliseconds 300
    Send-Govee (Get-SegColorJson (1..15) @(0, 0, 0))   # alles aus
    for ($i = 1; $i -le 15; $i++) {
        Write-Host "`n>>> Segment $i leuchtet jetzt ROT" -ForegroundColor Yellow
        Send-Govee (Get-SegColorJson @($i) @(255, 0, 0))
        Start-Sleep -Seconds 3
        Send-Govee (Get-SegColorJson @($i) @(0, 0, 0))
    }
    return
}

if ($Segment) {
    Send-Govee (Get-SegColorJson $Segment $Farbe)
    if ($SegHell -ge 0) { Start-Sleep -Milliseconds 200; Send-Govee (Get-SegBrightJson $Segment $SegHell) }
    return
}

# ---------- Ablauf ----------

if ($PtRealEin) { Send-Govee (Get-PtRealJson @(ConvertTo-B64 (New-GoveePacket @(0x33, 0x01, 0x01)))); return }
if ($PtRealAus) { Send-Govee (Get-PtRealJson @(ConvertTo-B64 (New-GoveePacket @(0x33, 0x01, 0x00)))); return }

if ($Liste -or $Szene) {
    Write-Host "Hole Szenenliste fuer $Sku ..."
    $rows = Get-SceneLibrary
    Write-Host "$($rows.Count) Szenen gefunden."

    if ($Liste) {
        $dir = Split-Path -Parent $MyInvocation.MyCommand.Path
        if (-not $dir) { $dir = (Get-Location).Path }
        $csv = Join-Path $dir "Govee-$Sku-Szenen-$Variante.csv"
        $txt = Join-Path $dir "Govee-$Sku-Loxone-Befehle-$Variante.txt"
        $rows | Export-Csv -Path $csv -Delimiter ";" -NoTypeInformation -Encoding UTF8
        $rows | ForEach-Object { "# $($_.Kategorie) / $($_.Szene)  (Code $($_.SceneCode), $($_.Zeichen) Zeichen)`r`n$($_.LoxoneBefehl)`r`n" } |
            Set-Content -Path $txt -Encoding UTF8
        $rows | Format-Table Kategorie, Szene, SceneCode, SceneType, ParamBytes, ParamStart, Variante, Pakete -AutoSize
        Write-Host "Gespeichert:`n  $csv`n  $txt"
    }

    if ($Szene) {
        $hit = $rows | Where-Object { $_.Szene -like "*$Szene*" } | Select-Object -First 1
        if (-not $hit) { throw "Keine Szene gefunden, die '$Szene' enthaelt." }
        Write-Host "Sende Szene: $($hit.Szene) (Code $($hit.SceneCode), Typ $($hit.SceneType), Start $($hit.ParamStart), Variante $($hit.Variante))"
        Send-Govee '{"msg":{"cmd":"turn","data":{"value":1}}}'
        Start-Sleep -Milliseconds 300
        Send-Govee $hit.LoxoneBefehl
    }
}
