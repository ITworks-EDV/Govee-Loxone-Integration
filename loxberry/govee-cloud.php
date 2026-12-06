<?php
/*
  Govee Cloud-Szenen fuer Loxone (LoxBerry)
  ------------------------------------------
  Ablage:   /opt/loxberry/webfrontend/html/govee/govee-cloud.php
  Aufrufe:
    Liste:  http://<loxberry>/govee/govee-cloud.php?device=<Device-ID>&liste=1
    Szene:  http://<loxberry>/govee/govee-cloud.php?device=<Device-ID>&v=<v>

  v = Wert eines Dimmer-Lichtkreises der Loxone-Lichtsteuerung:
      0 % = nichts tun (die PicoC-Skripte uebernehmen wieder),
      sonst in 5er-Schritten: 1-5 % = Szene 1, 6-10 % = Szene 2, ...
  Welche Szene welche Nummer hat, steht unten in $SZENEN (Namen wie in der Liste).
  Ist fuer ein Modell nichts eingetragen, gilt die Reihenfolge der Liste.
*/

$API_KEY = 'HIER-DEN-GOVEE-API-KEY-EINTRAGEN';

$SZENEN = [
    // Modell => [Szene 1, Szene 2, ...]  (Namen exakt wie in der Liste, ?liste=1)
    'H1630' => [],
    'H60B3' => [],
];

$SCHRITT = 5;          // Prozent je Szene
$CACHE_STUNDEN = 24;   // Szenenliste so lange zwischenspeichern

// ---------------------------------------------------------------------------

const BASE = 'https://openapi.api.govee.com/router/api/v1';

function govee(string $method, string $path, ?array $body = null): array {
    global $API_KEY;
    $opts = ['http' => [
        'method'        => $method,
        'header'        => "Govee-API-Key: $API_KEY\r\nContent-Type: application/json\r\n",
        'timeout'       => 10,
        'ignore_errors' => true,
    ]];
    if ($body !== null) $opts['http']['content'] = json_encode($body);
    $res = @file_get_contents(BASE . $path, false, stream_context_create($opts));
    if ($res === false) return ['code' => 0, 'msg' => 'Govee nicht erreichbar'];
    return json_decode($res, true) ?: ['code' => 0, 'msg' => 'ungueltige Antwort'];
}

function find_sku(string $device): string {
    $r = govee('GET', '/user/devices');
    foreach (($r['data'] ?? []) as $d) {
        if (($d['device'] ?? '') === $device) return $d['sku'];
    }
    return '';
}

// Alle App- und DIY-Szenen: Liste von ['name', 'type', 'instance', 'value']
function load_scenes(string $sku, string $device): array {
    global $CACHE_STUNDEN;
    $cache = sys_get_temp_dir() . '/govee_cloud_' . preg_replace('/[^A-Za-z0-9]/', '', $device) . '.json';
    if (is_file($cache) && filemtime($cache) > time() - $CACHE_STUNDEN * 3600) {
        $c = json_decode(file_get_contents($cache), true);
        if (!empty($c)) return $c;
    }
    $list = [];
    foreach (['/device/scenes', '/device/diy-scenes'] as $path) {
        $r = govee('POST', $path, ['requestId' => uniqid(), 'payload' => ['sku' => $sku, 'device' => $device]]);
        foreach (($r['payload']['capabilities'] ?? []) as $cap) {
            foreach (($cap['parameters']['options'] ?? []) as $o) {
                $list[] = ['name' => $o['name'], 'type' => $cap['type'], 'instance' => $cap['instance'], 'value' => $o['value']];
            }
        }
    }
    if ($list) file_put_contents($cache, json_encode($list));
    return $list;
}

function pick_scene(array $scenes, array $names, int $nr): ?array {
    if ($nr < 1) return null;
    if ($names) {
        if (!isset($names[$nr - 1])) return null;
        foreach ($scenes as $s) if (strcasecmp($s['name'], $names[$nr - 1]) === 0) return $s;
        return null;
    }
    return $scenes[$nr - 1] ?? null;
}

function control(string $sku, string $device, array $capability): array {
    return govee('POST', '/device/control', ['requestId' => uniqid(), 'payload' => [
        'sku' => $sku, 'device' => $device, 'capability' => $capability]]);
}

// ---------------------------------------------------------------------------

header('Content-Type: text/plain; charset=utf-8');
$device = $_GET['device'] ?? '';
if ($device === '') { http_response_code(400); exit("device fehlt\n"); }
if ($API_KEY === '' || strpos($API_KEY, 'HIER-') === 0) { http_response_code(500); exit("API-Key in govee-cloud.php eintragen\n"); }

$sku = $_GET['sku'] ?? find_sku($device);
if ($sku === '') { http_response_code(404); exit("Geraet nicht gefunden\n"); }
$scenes = load_scenes($sku, $device);
$names  = $SZENEN[$sku] ?? [];

if (isset($_GET['liste'])) {
    if (isset($_GET['neu'])) { @unlink(sys_get_temp_dir() . '/govee_cloud_' . preg_replace('/[^A-Za-z0-9]/', '', $device) . '.json'); $scenes = load_scenes($sku, $device); }
    echo "Modell $sku, " . count($scenes) . " Szenen\n\n";
    if ($names) {
        echo "Zuordnung aus \$SZENEN:\n";
        foreach ($names as $i => $n) {
            $ok = pick_scene($scenes, $names, $i + 1) ? '' : '   <-- Name nicht gefunden!';
            printf("  %3d %%  %s%s\n", ($i + 1) * $SCHRITT, $n, $ok);
        }
        echo "\n";
    }
    echo "Alle verfuegbaren Szenen" . ($names ? '' : ' (so auch zugeordnet)') . ":\n";
    foreach ($scenes as $i => $s) {
        printf("  %s%s  [%s]\n", $names ? '' : sprintf('%3d %%  ', ($i + 1) * $SCHRITT), $s['name'], $s['instance']);
    }
    exit;
}

$v  = (int)round((float)($_GET['v'] ?? 0));
$nr = $v <= 0 ? 0 : intdiv($v + $SCHRITT - 1, $SCHRITT);
if ($nr === 0) exit("0 - keine Cloud-Szene\n");

$s = pick_scene($scenes, $names, $nr);
if (!$s) { http_response_code(404); exit("Keine Szene fuer $v % (Nr. $nr)\n"); }

control($sku, $device, ['type' => 'devices.capabilities.on_off', 'instance' => 'powerSwitch', 'value' => 1]);
$r = control($sku, $device, ['type' => $s['type'], 'instance' => $s['instance'], 'value' => $s['value']]);
echo "Szene $nr: {$s['name']} -> Govee: " . ($r['code'] ?? '?') . ' ' . ($r['msg'] ?? '') . "\n";
