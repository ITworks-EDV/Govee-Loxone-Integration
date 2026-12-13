# Govee-Loxone-Integration

Lokale Steuerung von Govee-Stehlampen direkt aus dem **Loxone Miniserver** – ohne Cloud, ohne LoxBerry.
Die Skripte laufen als **PicoC-Programmbaustein** im Miniserver und senden die Befehle per UDP (Port 4003) über die Govee-LAN-Schnittstelle an die Lampe.

| Lampe | Skript | Was geht |
|---|---|---|
| **H60B3** Uplighter-Stehlampe (Deckenfluter, Seitenlicht, Licht nach unten) | [`Govee-H60B3-PicoC.c`](Govee-H60B3-PicoC.c) | Alle drei Bereiche getrennt, Seitenlicht in RGB, Licht unten in Weiß (2700–6500 K), 10 bunte Segmentmuster für das Seitenlicht |
| **H1630** Lantern Floor Lamp (Laterne, 4 Bereiche) | [`Govee-H1630-PicoC.c`](Govee-H1630-PicoC.c) | Farbe und Weiß, 20 mehrfarbige Farbszenen, optionaler Farbwechsel (Farben wandern) |

---

## Voraussetzungen

- Govee-Lampe im WLAN, in der **Govee Home App** unter Einstellungen → **LAN-Steuerung aktiviert**
- Feste IP-Adresse für die Lampe (DHCP-Reservierung im Router empfohlen)
- Der Miniserver muss die Lampe per **UDP Port 4003** erreichen (bei VLANs ggf. Firewall-Regel)
- Loxone Config mit Programmbaustein (PicoC)

## Installation in Loxone

1. Programmbaustein einfügen, Skript komplett hineinkopieren.
2. Oben im Skript `IP_ADDRESS` auf die IP der Lampe setzen.
3. Eingänge mit einer **Lichtsteuerung** verbinden (siehe unten).
4. Zur Fehlersuche im Baustein die Ausgänge **Txt1** (letzter Befehl), **Txt2** (Status) und **Etxt** (Fehler) einblenden.
5. In den Miniserver speichern.

Beim Start schickt das Skript einmal den aktuellen Zustand, danach nur noch Änderungen.
Mit `#define LOOP_MS 200` lässt sich der Takt der Hauptschleife einstellen (100–500 ms).

---

## H60B3 – Uplighter

| Eingang | Lichtkreis (Typ) | Funktion |
|---|---|---|
| I1 | Lumitech DMX | Licht nach unten – nur Weiß, Helligkeit + Kelvin |
| I2 | Lumitech DMX | Seitenlicht, eine Farbe (RGB) oder Weiß |
| I3 | Lumitech DMX | Deckenfluter, RGB oder Weiß |
| I4 | Dimmer | Seitenmuster in 10er-Schritten (0 % = aus) |
| I5 | Dimmer | Helligkeit des Musters |

**Muster (I4):** 10 % Regenbogen · 20 % Sonnenuntergang · 30 % Eis · 40 % Wald · 50 % Feuer · 60 % Ozean · 70 % Polarlicht · 80 % Pastell · 90 % Romantik · 100 % Weihnachten

Eigene Muster: in `InitMuster()` je Segment `M(Muster, Segment 1..8, R, G, B)`.

> **Hinweis:** Die Lampe lässt nur **zwei der drei Bereiche gleichzeitig** leuchten. Stimmungen entsprechend planen. In Stimmungen mit Muster das Seitenlicht (I2) auf aus lassen.

## H1630 – Lantern

| Eingang | Lichtkreis (Typ) | Funktion |
|---|---|---|
| I1 | Lumitech DMX | Laterne einfarbig oder Weiß |
| I2 | Dimmer | Farbszene in 5er-Schritten (0 % = aus, zurück zu I1) |
| I3 | Dimmer | Helligkeit der Szene (0 % = dunkel; ist beim Einschalten nichts eingestellt, gilt 100 %) |
| I4 | Dimmer | Farbwechsel: 0 % = Farben stehen, 1–100 % = Farben wandern (100 = schnell) |

**Farbszenen (I2):**

| | | | |
|---|---|---|---|
| 5 % Abendrot | 10 % Sonnenaufgang | 15 % Sonnig | 20 % Lotusteich |
| 25 % Strand | 30 % Wüste | 35 % Party | 40 % Kaminfeuer |
| 45 % Polarlicht | 50 % Unterwasser | 55 % Kirschblüte | 60 % Lavendel |
| 65 % Waldlichtung | 70 % Herbst | 75 % Eis | 80 % Candy |
| 85 % Tropen | 90 % Neon | 95 % Gemütlich | 100 % Weihnachten |

Eigene Szenen: in `InitSzenen()` je Farbe `P(Szene, Farbe 1..4, R, G, B)`.

Die Farbszenen nutzen den Stream-Modus der Lampe (4 Bereiche). Die animierten Szenen der Govee-App lassen sich bei der H1630 über LAN nicht abrufen – die Farbszenen hier sind statische bzw. selbst animierte Nachbildungen.

**Blenden und Übergänge**

- Kleine Helligkeitsänderungen folgen direkt der Lichtsteuerung (z. B. wenn sie selbst dimmt).
- Große Sprünge (Ein/Aus, Stimmungswechsel mit deutlich anderer Helligkeit) blendet das Skript selbst weich über.
- Eine Farbszene wird erst übernommen, wenn der Szenen-Dimmer eine halbe Sekunde stillsteht – blendet die Lichtsteuerung ihn hoch oder herunter, werden keine Zwischenszenen gezeigt.
- Beim Einschalten geht die Laterne sehr dunkel in der Mischfarbe der Szene an, wechselt in den Stream-Modus und blendet dann hoch. Ein kurzes Schwarz beim Wechsel in den Stream-Modus kommt von der Lampe selbst.

Einstellbar oben im Skript:

| Parameter | Standard | Bedeutung |
|---|---|---|
| `FADE_MS` | 1000 | Dauer des Blendens in ms |
| `FADE_STEPS` | 15 | Zwischenschritte beim Blenden einer Farbszene |
| `FADE_STEPS_W` | 10 | Zwischenschritte beim Blenden von Farbe/Weiß |
| `SPRUNG` | 10 | ab dieser Änderung (Prozent) blendet das Skript selbst |
| `FAST_MS` | 50 | Takt, solange sich Werte der Lichtsteuerung ändern |

---

## Testen am PC

[`tools/Govee-Szenen.ps1`](tools/Govee-Szenen.ps1) sendet dieselben Befehle von einem Windows-PC aus – praktisch, um eine Lampe zu prüfen, bevor man in Loxone baut:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\Govee-Szenen.ps1 -Ip <IP> -PtRealEin                         # Grundtest
.\Govee-Szenen.ps1 -Ip <IP> -StreamTest -Slots 4               # Bereiche nacheinander rot
.\Govee-Szenen.ps1 -Ip <IP> -Zone Unten -Kelvin 3000 -Prozent 60   # H60B3: Licht unten
.\Govee-Szenen.ps1 -Ip <IP> -SeiteBunt "255,0,0;0,255,0;0,0,255;255,255,0;255,0,255;0,255,255;255,255,255;255,120,0"
.\Govee-Szenen.ps1 -Sku H60B3 -Ip <IP> -Liste                  # Szenenliste von Govee holen
```

### Govee-Cloud (optional)

[`tools/Govee-Cloud.ps1`](tools/Govee-Cloud.ps1) nutzt die offizielle Govee Platform API, um auch die animierten Szenen der Govee-App auszulösen (noch nicht an allen Lampen getestet). Dafür wird ein persönlicher API-Key benötigt (Govee Home App → Profil → Einstellungen → „Apply for API Key“).

```powershell
.\Govee-Cloud.ps1 -ApiKey <KEY> -Geraete                       # Geräte und Device-IDs anzeigen
.\Govee-Cloud.ps1 -ApiKey <KEY> -Device "<Device-ID>" -Liste           # Modell wird automatisch erkannt
.\Govee-Cloud.ps1 -ApiKey <KEY> -Device "<Device-ID>" -Szene "Abendrot"
```

> Den API-Key niemals ins Repository oder in Skripte einchecken.

## Alternativer Weg: Cloud-Szenen direkt aus Loxone (Miniserver Gen 2)

Ein **zweiter, eigenständiger Weg** neben den LAN-Skripten: Er nutzt die offizielle Govee-Cloud und kann damit die animierten Szenen der Govee-App auslösen. Der **Miniserver Gen 2** sendet die HTTPS-Anfrage selbst – ohne LoxBerry. Die PicoC-Skripte oben bleiben davon unberührt.

**1. Befehle erzeugen** – mit dem PowerShell-Skript (API-Key siehe oben):

```powershell
.\Govee-Cloud.ps1 -ApiKey <KEY> -Geraete                           # Device-ID ermitteln
.\Govee-Cloud.ps1 -ApiKey <KEY> -Device "<Device-ID>" -Liste       # erzeugt Govee-<SKU>-Cloud-Loxone-Bodies.txt
```

Die TXT-Datei enthält pro Szene eine fertige JSON-Zeile (den HTTP-Body).

**2. Virtueller Ausgang** „Govee Cloud“

| Feld | Wert |
|---|---|
| Adresse | `https://openapi.api.govee.com` |

**3. Pro Szene ein „Virtueller Ausgang Befehl“**, z. B. „Govee Abendrot“

| Feld | Wert |
|---|---|
| Befehl bei EIN | `/router/api/v1/device/control` |
| HTTP-Methode bei EIN | `POST` |
| HTTP-Header bei EIN | `Govee-API-Key: <KEY>\r\nContent-Type: application/json` |
| HTTP-Body bei EIN | die Zeile der Szene aus der TXT-Datei, z. B. `{"requestId":"lox","payload":{"sku":"H1630","device":"<Device-ID>","capability":{"type":"devices.capabilities.dynamic_scene","instance":"lightScene","value":{…}}}}` |
| Als Digitalausgang verwenden | ✔ |

**4. Auswählen**
- In der **Lichtsteuerung** pro Szene einen Lichtkreis vom Typ **Schalter** anlegen und mit dem Szenenbefehl verbinden; in der Stimmung den passenden Lichtkreis einschalten.
- Alternativ ein **Radiotasten**-Baustein: jeder Ausgang auf einen Szenenbefehl.

Optional ein zusätzlicher Befehl zum Einschalten (gleiche Felder, anderer Body):
`{"requestId":"lox","payload":{"sku":"<SKU>","device":"<Device-ID>","capability":{"type":"devices.capabilities.on_off","instance":"powerSwitch","value":1}}}`

> Der API-Key steht bei diesem Weg in der Loxone-Konfiguration. Govee begrenzt die Anfragen pro Tag – für Szenenwechsel per Stimmung ist das unkritisch.

## Alternativer Weg: Cloud-Szenen über LoxBerry (Gen 1 und Gen 2)


Gleiche Idee wie oben, aber der LoxBerry sendet die HTTPS-Anfrage – nötig beim **Miniserver Gen 1**, und praktisch, wenn man alle Szenen über **einen** Dimmer-Lichtkreis wählen möchte. Der API-Key steht dann nur auf dem LoxBerry: [`loxberry/govee-cloud.php`](loxberry/govee-cloud.php). Die PicoC-Skripte oben bleiben davon unberührt.

1. `govee-cloud.php` nach `/opt/loxberry/webfrontend/html/govee/govee-cloud.php` kopieren und oben den **API-Key** eintragen.
2. Szenenliste im Browser ansehen: `http://<loxberry>/govee/govee-cloud.php?device=<Device-ID>&liste=1`
3. Optional in `$SZENEN` die Wunschszenen in der gewünschten Reihenfolge eintragen (sonst gilt die Reihenfolge der Liste).
4. In Loxone einen **Virtuellen Ausgang** `http://<loxberry>` mit einem **Virtueller Ausgang Befehl** anlegen (kein Digitalausgang):
   `/govee/govee-cloud.php?device=<Device-ID>&v=<v>`
5. Den Befehl mit einem Dimmer-Lichtkreis der Lichtsteuerung verbinden.

Werte: 0 % = nichts senden, sonst 5er-Schritte (5 % = Szene 1, 10 % = Szene 2, …).

> Pro Lampe am besten **einen** der beiden Wege verwenden. Laufen LAN-Skript und Cloud-Szene gleichzeitig für dieselbe Lampe, überschreiben sie sich gegenseitig.

## Screenshots

Beispielaufbau in der Loxone Config: Lichtsteuerung mit den passenden Lichtkreis-Typen, direkt mit dem Programmbaustein verbunden.

### H60B3 – Uplighter

![Loxone Config: Lichtsteuerung und Programmbaustein für die H60B3](docs/screenshots/loxone-h60b3.png)

Lc1 Licht unten, Lc2 Seitenlicht und Lc3 Deckenfluter als **Lumitech DMX**, Lc4 Seitenmuster und Lc5 Musterhelligkeit als **Dimmer 0-100%** → I1 bis I5.

### H1630 – Lantern

![Loxone Config: Lichtsteuerung und Programmbaustein für die H1630](docs/screenshots/loxone-h1630.png)

Lc1 Farbe als **Lumitech DMX**, Lc2 Farbszene, Lc3 Szenenhelligkeit und Lc4 Farbwechsel als **Dimmer 0-100%** → I1 bis I4.

## Technischer Hintergrund

- Befehle gehen als JSON per UDP an Port 4003; spezielle Funktionen über `ptReal` (20-Byte-Pakete, Base64, XOR-Prüfsumme) bzw. den Stream-Modus `razer`.
- H60B3-Bereiche: `33 30 <Bereich> 01/00` (an/aus), Farben/Helligkeit über `33 05 2c …`, Seitenlicht-Segmente über eine Bitmaske.
- Die Protokolldetails stammen aus Community-Projekten, u. a. [govee-lan-bridge](https://github.com/SamWiIIiams/govee-lan-bridge), [LumenDesk](https://github.com/SeanPVera/LumenDesk), [govee-lan](https://github.com/tanka8/govee-lan) und [govee2mqtt](https://github.com/wez/govee2mqtt).

## Lizenz

Freie Nutzung unter der [MIT-Lizenz](LICENSE) – verwenden, anpassen und weitergeben ausdrücklich erwünscht.

Inoffizielles Projekt, nicht von Govee oder Loxone. Nutzung auf eigene Verantwortung.
