/*
 ******************************************************************
 Govee H1630 Lantern Floor Lamp - Loxone PicoC (Programmbaustein)
 ******************************************************************
 Eingaenge (direkt mit den Ausgaengen der Lichtsteuerung verbinden):
   I1 = Laterne         Lumitech: Farbe BBBGGGRRR oder Weiss 20BBBKKKK
                        (oder Dimmer 0..100 -> Weiss 3000 K)
   I2 = Farbszene       Dimmer: 0 % = aus (zurueck zu I1), sonst in 5er-Schritten:
                          5 % Abendrot         10 % Sonnenaufgang
                         15 % Sonnig           20 % Lotusteich
                         25 % Strand           30 % Wueste
                         35 % Party            40 % Kaminfeuer
                         45 % Polarlicht       50 % Unterwasser
                         55 % Kirschbluete     60 % Lavendel
                         65 % Waldlichtung     70 % Herbst
                         75 % Eis              80 % Candy
                         85 % Tropen           90 % Neon
                         95 % Gemuetlich      100 % Weihnachten
                        (1-5 % -> 1, 6-10 % -> 2 ...)
   I3 = Szenenhelligkeit 1..100 (0 = 100 %)
   I4 = Farbwechsel     0 = stehende Farben, 1..100 = Farben wandern (100 = schnell)
 Ausgaenge (im Baustein per + hinzufuegen):
   Txt1 = zuletzt gesendeter Befehl
   Txt2 = Status
   Etxt = Fehlermeldung des Skripts

 Farbszenen laufen im Stream-Modus ("razer") der Lampe: SLOTS Bereiche,
 jeder bekommt eine der 4 Farben der Szene.
 ******************************************************************
*/

char *IP_ADDRESS = "192.168.0.10";

#define SLOTS 4            /* Anzahl Bereiche im Stream-Modus (Lantern: 4) */
#define SZENEN 20
#define LOOP_MS 200        /* Takt der Hauptschleife in ms (100..500), alle Zeiten passen sich an */
int PAL[240];              /* 20 Szenen x 4 Farben x R,G,B */

/* Farbe f (1..4) von Szene s (1..SZENEN) */
void P(int s, int f, int r, int g, int b) {
    int o;
    o = (s - 1) * 12 + (f - 1) * 3;
    PAL[o] = r; PAL[o + 1] = g; PAL[o + 2] = b;
}

void InitSzenen() {
    /* 1 Abendrot (5 %) */
    P(1,1,0,40,255);  P(1,2,255,0,220);  P(1,3,255,130,0);  P(1,4,150,255,0);
    /* 2 Sonnenaufgang (10 %) */
    P(2,1,235,50,35);  P(2,2,240,165,80);  P(2,3,100,220,250);  P(2,4,0,0,255);
    /* 3 Sonnig (15 %) */
    P(3,1,0,0,255);  P(3,2,155,225,140);  P(3,3,180,255,70);  P(3,4,155,225,140);
    /* 4 Lotusteich (20 %) */
    P(4,1,170,250,190);  P(4,2,135,250,150);  P(4,3,215,65,120);  P(4,4,235,50,50);
    /* 5 Strand (25 %) */
    P(5,1,55,120,255);  P(5,2,115,250,255);  P(5,3,215,165,90);  P(5,4,245,195,125);
    /* 6 Wueste (30 %) */
    P(6,1,245,210,80);  P(6,2,255,255,70);  P(6,3,240,135,50);  P(6,4,235,50,35);
    /* 7 Party (35 %) */
    P(7,1,0,170,255);  P(7,2,170,0,255);  P(7,3,255,0,0);  P(7,4,255,230,0);
    /* 8 Kaminfeuer (40 %) */
    P(8,1,255,40,0);  P(8,2,255,110,0);  P(8,3,255,170,30);  P(8,4,200,20,0);
    /* 9 Polarlicht (45 %) */
    P(9,1,0,255,120);  P(9,2,0,200,200);  P(9,3,120,0,255);  P(9,4,0,90,255);
    /* 10 Unterwasser (50 %) */
    P(10,1,0,30,160);  P(10,2,0,140,200);  P(10,3,0,220,220);  P(10,4,0,70,120);
    /* 11 Kirschbluete (55 %) */
    P(11,1,255,120,180);  P(11,2,255,200,220);  P(11,3,230,60,140);  P(11,4,200,150,255);
    /* 12 Lavendel (60 %) */
    P(12,1,150,90,255);  P(12,2,200,160,255);  P(12,3,110,60,200);  P(12,4,230,190,255);
    /* 13 Waldlichtung (65 %) */
    P(13,1,30,150,30);  P(13,2,120,220,40);  P(13,3,255,200,80);  P(13,4,60,180,90);
    /* 14 Herbst (70 %) */
    P(14,1,200,60,0);  P(14,2,255,140,0);  P(14,3,180,30,30);  P(14,4,255,200,40);
    /* 15 Eis (75 %) */
    P(15,1,180,230,255);  P(15,2,80,160,255);  P(15,3,255,255,255);  P(15,4,0,100,220);
    /* 16 Candy (80 %) */
    P(16,1,255,80,160);  P(16,2,120,230,255);  P(16,3,255,240,120);  P(16,4,190,120,255);
    /* 17 Tropen (85 %) */
    P(17,1,0,220,150);  P(17,2,255,200,0);  P(17,3,255,80,80);  P(17,4,0,160,255);
    /* 18 Neon (90 %) */
    P(18,1,255,0,200);  P(18,2,0,255,255);  P(18,3,140,0,255);  P(18,4,0,255,80);
    /* 19 Gemuetlich (95 %) */
    P(19,1,255,120,40);  P(19,2,255,90,20);  P(19,3,255,150,70);  P(19,4,230,70,30);
    /* 20 Weihnachten (100 %) */
    P(20,1,255,0,0);  P(20,2,0,200,0);  P(20,3,255,160,40);  P(20,4,0,200,0);
}

/* ---------------------------------------------------------------- */

char ip[40];
char status[120];
char *b64tab = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
int bytes[64];
char b64[100];
char streamname[80];
char txBuffer[400];
char cmdBuf[200];
int dr; int dg; int db; int dk; int dpct;

void SendJson(char *s, int show) {
    STREAM* pUdpStream;
    strcpy(txBuffer, s);
    sprintf(streamname, "/dev/udp/%s/4003", ip);
    pUdpStream = stream_create(streamname, 0, 0);
    if (pUdpStream != NULL) {
        stream_write(pUdpStream, txBuffer, strlen(txBuffer));
        stream_flush(pUdpStream);
        stream_close(pUdpStream);
        if (show) setoutputtext(0, txBuffer);
    } else {
        sprintf(status, "UDP-Fehler: %s", streamname);
        setoutputtext(1, status);
    }
}

/* bytes[0..n-1] als Base64 nach b64 */
void ToB64(int n) {
    int i; int j; int v; int rest;
    j = 0;
    for (i = 0; i + 2 < n; i = i + 3) {
        v = ((bytes[i] & 255) << 16) | ((bytes[i + 1] & 255) << 8) | (bytes[i + 2] & 255);
        b64[j] = b64tab[(v >> 18) & 63]; j++;
        b64[j] = b64tab[(v >> 12) & 63]; j++;
        b64[j] = b64tab[(v >> 6) & 63];  j++;
        b64[j] = b64tab[v & 63];         j++;
    }
    rest = n - i;
    if (rest == 1) {
        v = (bytes[i] & 255) << 16;
        b64[j] = b64tab[(v >> 18) & 63]; j++;
        b64[j] = b64tab[(v >> 12) & 63]; j++;
        b64[j] = '='; j++;
        b64[j] = '='; j++;
    }
    if (rest == 2) {
        v = ((bytes[i] & 255) << 16) | ((bytes[i + 1] & 255) << 8);
        b64[j] = b64tab[(v >> 18) & 63]; j++;
        b64[j] = b64tab[(v >> 12) & 63]; j++;
        b64[j] = b64tab[(v >> 6) & 63];  j++;
        b64[j] = '='; j++;
    }
    b64[j] = 0;
}

/* Razer-Paket: bytes[0..n-1] + XOR, senden */
void SendRazer(int n, int show) {
    int i; int x;
    x = 0;
    for (i = 0; i < n; i++) x = x ^ (bytes[i] & 255);
    bytes[n] = x;
    ToB64(n + 1);
    sprintf(cmdBuf, "{\"msg\":{\"cmd\":\"razer\",\"data\":{\"pt\":\"%s\"}}}", b64);
    SendJson(cmdBuf, show);
}

void StreamOn()  { bytes[0] = 0xBB; bytes[1] = 0; bytes[2] = 1; bytes[3] = 0xB1; bytes[4] = 1; SendRazer(5, 1); }
void StreamOff() { bytes[0] = 0xBB; bytes[1] = 0; bytes[2] = 1; bytes[3] = 0xB1; bytes[4] = 0; SendRazer(5, 1); }

void Turn(int on) {
    sprintf(cmdBuf, "{\"msg\":{\"cmd\":\"turn\",\"data\":{\"value\":%d}}}", on);
    SendJson(cmdBuf, 1);
}

void Brightness(int pct) {
    sprintf(cmdBuf, "{\"msg\":{\"cmd\":\"brightness\",\"data\":{\"value\":%d}}}", pct);
    SendJson(cmdBuf, 1);
}

void ColorWC(int r, int g, int b, int k) {
    sprintf(cmdBuf, "{\"msg\":{\"cmd\":\"colorwc\",\"data\":{\"color\":{\"r\":%d,\"g\":%d,\"b\":%d},\"colorTemInKelvin\":%d}}}", r, g, b, k);
    SendJson(cmdBuf, 1);
}

/* Loxone-Wert zerlegen: 0 = aus, 1 = weiss (dk, dpct), 2 = rgb (dr, dg, db, dpct) */
int Decode(int v) {
    int r; int g; int b; int mx;
    if (v <= 0) return 0;
    if (v >= 200000000) {
        dpct = (v - 200000000) / 10000;
        dk = v % 10000;
        if (dk < 2700) dk = 2700;
        if (dk > 6500) dk = 6500;
        if (dpct <= 0) return 0;
        if (dpct > 100) dpct = 100;
        return 1;
    }
    if (v <= 100) { dpct = v; dk = 3000; return 1; }
    r = v % 1000; g = (v / 1000) % 1000; b = v / 1000000;
    mx = r; if (g > mx) mx = g; if (b > mx) mx = b;
    if (mx <= 0) return 0;
    if (mx > 100) mx = 100;
    dr = r * 255 / mx; dg = g * 255 / mx; db = b * 255 / mx;
    if (dr > 255) dr = 255;
    if (dg > 255) dg = 255;
    if (db > 255) db = 255;
    dpct = mx;
    return 2;
}

/* Laterne einfarbig / weiss nach I1.
   Reihenfolge Farbe -> Ein -> Helligkeit: so geht die Lampe direkt in die Farbe,
   statt kurz ihr zuletzt gespeichertes Licht zu zeigen. */
void ApplyMain(int v) {
    int t;
    t = Decode(v);
    if (t == 0) { Turn(0); return; }
    if (t == 1) ColorWC(255, 255, 255, dk);
    else        ColorWC(dr, dg, db, 0);
    sleep(100);
    Turn(1);
    sleep(100);
    Brightness(dpct);
}

/* Stream-Modus betreten, ohne vorher weiss aufzublitzen:
   erst die erste Szenenfarbe setzen, dann Ein, Helligkeit 100, Stream an */
void EnterStream(int sz, int hell) {
    int o;
    if (hell < 1) hell = 100;
    if (hell > 100) hell = 100;
    o = (sz - 1) * 12;
    ColorWC(PAL[o] * hell / 100, PAL[o + 1] * hell / 100, PAL[o + 2] * hell / 100, 0);
    sleep(100);
    Turn(1);
    sleep(100);
    Brightness(100);
    sleep(150);
    StreamOn();
    sleep(250);
}

/* Szenen-Bild senden: Farben um k weitergedreht, t = 0..255 Ueberblendung zur naechsten Stellung */
void SendFrame(int sz, int k, int t, int hell, int show) {
    int i; int c; int a; int b; int o1; int o2; int n;
    if (hell < 1) hell = 100;
    if (hell > 100) hell = 100;
    bytes[0] = 0xBB; bytes[1] = 0; bytes[2] = 2 + 3 * SLOTS; bytes[3] = 0xB0; bytes[4] = 1; bytes[5] = SLOTS;
    n = 6;
    for (i = 0; i < SLOTS; i++) {
        o1 = (sz - 1) * 12 + ((i + k) % 4) * 3;
        o2 = (sz - 1) * 12 + ((i + k + 1) % 4) * 3;
        for (c = 0; c < 3; c++) {
            a = PAL[o1 + c]; b = PAL[o2 + c];
            bytes[n] = ((a * (256 - t) + b * t) / 256) * hell / 100;
            n++;
        }
    }
    SendRazer(n, show);
}

int ReadIn(int i) {
    float f;
    f = getinput(i);
    if (f < 0) return 0;
    return (int)(f + 0.5);
}

/* Dimmerwert -> Szenennummer: 1-5 % = 1, 6-10 % = 2, ... */
int SzeneNr(int v) {
    int s;
    if (v <= 0) return 0;
    s = (v + 4) / 5;
    if (s > SZENEN) s = SZENEN;
    return s;
}

/* ===== HAUPTSCHLEIFE ============================================ */

int last1; int lastHell; int lastSpeed;
int szene; int candS; int candCount;
int k; int phase; int stepMs; int tick; int cur; int dirty;

setoutputtext(1, "Start");
InitSzenen();
strcpy(ip, IP_ADDRESS);
sprintf(status, "Skript gestartet, IP %s", ip);
setoutputtext(1, status);

last1 = -1; szene = 0; candS = -1; candCount = 0;
lastHell = ReadIn(2); lastSpeed = ReadIn(3);
k = 0; phase = 0; tick = 0; dirty = 0;

while (1) {
    /* I2 Farbszene (erst nach 0,5 s Ruhe) - vor I1, damit eine gewaehlte Szene Vorrang hat */
    cur = SzeneNr(ReadIn(1));
    if (cur != candS) { candS = cur; candCount = 0; }
    else if (candCount < 500 / LOOP_MS) candCount++;
    if (candCount >= 500 / LOOP_MS && cur != szene) {
        sprintf(status, "I2 szene = %d", cur); setoutputtext(1, status);
        if (cur > 0) {
            if (szene == 0) EnterStream(cur, lastHell);   /* Stream-Modus betreten */
            szene = cur; k = 0; phase = 0; dirty = 1;
        } else {
            szene = 0;
            if (last1 <= 0) {
                Turn(0);                            /* direkt aus, ohne Umweg ueber Normallicht */
            } else {
                StreamOff();
                ApplyMain(last1);                   /* direkt in die Farbe von I1 */
            }
        }
    }

    /* I1 Laterne - nur wenn keine Szene laeuft oder gerade gewaehlt wird */
    cur = ReadIn(0);
    if (cur != last1) {
        last1 = cur;
        sprintf(status, "I1 laterne = %d", cur); setoutputtext(1, status);
        if (szene == 0 && candS == 0) ApplyMain(cur);
    }

    /* I3 Helligkeit, I4 Farbwechsel */
    cur = ReadIn(2);
    if (cur > 100) cur = 100;
    if (cur != lastHell) { lastHell = cur; dirty = 1; }
    cur = ReadIn(3);
    if (cur > 100) cur = 100;
    if (cur != lastSpeed) { lastSpeed = cur; dirty = 1; }

    if (szene > 0) {
        if (lastSpeed > 0) {
            stepMs = 10500 - lastSpeed * 100;       /* 1 -> 10,4 s, 100 -> 0,5 s je Schritt */
            if (stepMs < 500) stepMs = 500;
            phase = phase + LOOP_MS;
            if (phase >= stepMs) { phase = 0; k = (k + 1) % 4; }
            if (dirty || tick % (300 / LOOP_MS + 1) == 0)   /* hoechstens ca. 3 Bilder pro Sekunde */
                SendFrame(szene, k, phase * 256 / stepMs, lastHell, dirty);
        } else if (dirty || tick % (5000 / LOOP_MS) == 0) {   /* stehend: alle 5 s auffrischen */
            SendFrame(szene, k, 0, lastHell, dirty);
        }
        tick++;
        if (tick > 30000) tick = 0;
    }
    dirty = 0;
    sleep(LOOP_MS);
}
