/*
 ******************************************************************
 Govee H60B3 / H60B0 Uplighter - Loxone PicoC (Programmbaustein)
 ******************************************************************
 Eingaenge (direkt mit den Ausgaengen der Lichtsteuerung verbinden):
   I1 = Licht unten     Lumitech 20BBBKKKK  (oder Dimmer 0..100 -> 3000 K)
   I2 = Seitenlicht     RGB BBBGGGRRR       (oder Lumitech fuer Weiss)
   I3 = Deckenfluter    RGB BBBGGGRRR       (oder Lumitech fuer Weiss)
   I4 = Seitenmuster    Dimmer: 0 % = aus, sonst in 10er-Schritten:
                         10 % Regenbogen      20 % Sonnenuntergang   30 % Eis
                         40 % Wald            50 % Feuer             60 % Ozean
                         70 % Polarlicht      80 % Pastell           90 % Romantik
                        100 % Weihnachten
                        (1-10 % -> 1, 11-20 % -> 2 ...)
   I5 = Musterhelligkeit 1..100 (0 = 70 %)
   I6 = Cloud-Szene     optional: denselben Lichtkreis wie fuer govee-cloud.php anschliessen.
                        > 0 = Cloud-Szene laeuft, das Skript sendet nichts.
                        Zurueck auf 0 = Zustand von I1..I5 wird wiederhergestellt.
 Ausgaenge (fuer die Fehlersuche, im Baustein per + hinzufuegen):
   Txt1 = zuletzt gesendeter Befehl
   Txt2 = Status (Start, letzte Eingangsaenderung, UDP-Fehler)
   Etxt = Fehlermeldung des Skripts

 Hinweis: Die Lampe laesst nur 2 der 3 Bereiche gleichzeitig leuchten.
 ******************************************************************
*/

char *IP_ADDRESS = "192.168.0.10";

/* Muster fuer das Seitenlicht: je 8 Segmente x R,G,B (0..255) */
#define LOOP_MS 200        /* Takt der Hauptschleife in ms (100..500), alle Zeiten passen sich an */
#define MUSTER_ANZAHL 10
int MUSTER[240];   /* 24 Werte pro Muster */

/* Segment s (1..8) von Muster m (1..n) setzen */
void M(int m, int s, int r, int g, int b) {
    int o;
    o = (m - 1) * 24 + (s - 1) * 3;
    MUSTER[o] = r; MUSTER[o + 1] = g; MUSTER[o + 2] = b;
}

void InitMuster() {
    /* 1 Regenbogen */
    M(1,1,255,0,0);   M(1,2,255,120,0); M(1,3,255,255,0);   M(1,4,0,255,0);
    M(1,5,0,255,255); M(1,6,0,0,255);   M(1,7,160,0,255);   M(1,8,255,0,160);
    /* 2 Sonnenuntergang */
    M(2,1,255,40,0);  M(2,2,255,80,0);  M(2,3,255,120,0);   M(2,4,255,60,40);
    M(2,5,200,0,80);  M(2,6,120,0,120); M(2,7,255,60,40);   M(2,8,255,120,0);
    /* 3 Eis */
    M(3,1,0,80,255);  M(3,2,0,160,255); M(3,3,120,220,255); M(3,4,255,255,255);
    M(3,5,120,220,255); M(3,6,0,160,255); M(3,7,0,80,255);  M(3,8,0,40,200);
    /* 4 Wald */
    M(4,1,0,120,0);   M(4,2,40,200,0);  M(4,3,0,255,60);    M(4,4,120,255,0);
    M(4,5,0,120,0);   M(4,6,40,200,0);  M(4,7,0,255,60);    M(4,8,120,255,0);
    /* 5 Feuer */
    M(5,1,255,30,0);  M(5,2,255,80,0);  M(5,3,255,140,0);   M(5,4,255,40,0);
    M(5,5,255,100,0); M(5,6,200,20,0);  M(5,7,255,160,20);  M(5,8,255,60,0);
    /* 6 Ozean */
    M(6,1,0,40,160);  M(6,2,0,90,200);  M(6,3,0,160,200);   M(6,4,0,200,180);
    M(6,5,0,120,220); M(6,6,0,60,180);  M(6,7,0,180,255);   M(6,8,0,220,200);
    /* 7 Polarlicht */
    M(7,1,0,255,120); M(7,2,0,200,180); M(7,3,60,120,255);  M(7,4,140,0,255);
    M(7,5,0,255,160); M(7,6,0,180,255); M(7,7,100,60,255);  M(7,8,200,0,200);
    /* 8 Pastell */
    M(8,1,255,150,170); M(8,2,255,200,140); M(8,3,255,240,150); M(8,4,170,255,170);
    M(8,5,150,230,255); M(8,6,170,170,255); M(8,7,220,160,255); M(8,8,255,170,220);
    /* 9 Romantik */
    M(9,1,255,0,60);  M(9,2,255,40,100); M(9,3,200,0,120);  M(9,4,255,80,40);
    M(9,5,255,0,60);  M(9,6,255,40,100); M(9,7,200,0,120);  M(9,8,255,80,40);
    /* 10 Weihnachten */
    M(10,1,255,0,0);  M(10,2,0,200,0);  M(10,3,255,160,40); M(10,4,255,0,0);
    M(10,5,0,200,0);  M(10,6,255,160,40); M(10,7,255,0,0);  M(10,8,0,200,0);
}

/* ---------------------------------------------------------------- */

char ip[40];
char status[120];
char *b64tab = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
int pk[20];
char frame[40];
char json[1200];
int nframes;
int zoneOn[4];
int dr; int dg; int db; int dk; int dpct;

char streamname[80];
char txBuffer[1300];

void SendJson(char *s) {
    STREAM* pUdpStream;
    strcpy(txBuffer, s);
    sprintf(streamname, "/dev/udp/%s/4003", ip);
    pUdpStream = stream_create(streamname, 0, 0);
    if (pUdpStream != NULL) {
        stream_write(pUdpStream, txBuffer, strlen(txBuffer));
        stream_flush(pUdpStream);
        stream_close(pUdpStream);
        setoutputtext(0, txBuffer);
    } else {
        sprintf(status, "UDP-Fehler: %s", streamname);
        setoutputtext(1, status);
    }
}

void PkClear() {
    int i;
    for (i = 0; i < 20; i++) pk[i] = 0;
}

/* XOR-Pruefsumme setzen und 20 Byte als Base64 nach frame schreiben */
void PkToFrame() {
    int i; int j; int n; int x;
    x = 0;
    for (i = 0; i < 19; i++) x = x ^ (pk[i] & 255);
    pk[19] = x;
    j = 0;
    for (i = 0; i < 18; i = i + 3) {
        n = ((pk[i] & 255) << 16) | ((pk[i + 1] & 255) << 8) | (pk[i + 2] & 255);
        frame[j] = b64tab[(n >> 18) & 63]; j++;
        frame[j] = b64tab[(n >> 12) & 63]; j++;
        frame[j] = b64tab[(n >> 6) & 63];  j++;
        frame[j] = b64tab[n & 63];         j++;
    }
    n = ((pk[18] & 255) << 16) | ((pk[19] & 255) << 8);
    frame[j] = b64tab[(n >> 18) & 63]; j++;
    frame[j] = b64tab[(n >> 12) & 63]; j++;
    frame[j] = b64tab[(n >> 6) & 63];  j++;
    frame[j] = '=';                    j++;
    frame[j] = 0;
}

void JsonStart() {
    strcpy(json, "{\"msg\":{\"cmd\":\"ptReal\",\"data\":{\"command\":[");
    nframes = 0;
}

void JsonAdd() {
    PkToFrame();
    if (nframes > 0) strcat(json, ",");
    strcat(json, "\"");
    strcat(json, frame);
    strcat(json, "\"");
    nframes++;
}

void JsonSend() {
    strcat(json, "]}}}");
    SendJson(json);
}

char turnBuf[80];
void LampOn()  { sprintf(turnBuf, "{\"msg\":{\"cmd\":\"turn\",\"data\":{\"value\":%d}}}", 1); SendJson(turnBuf); sleep(150); }
void LampOff() { sprintf(turnBuf, "{\"msg\":{\"cmd\":\"turn\",\"data\":{\"value\":%d}}}", 0); SendJson(turnBuf); }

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

void ZoneOff(int nr) {
    JsonStart();
    PkClear(); pk[0] = 0x33; pk[1] = 0x30; pk[2] = nr; pk[3] = 0; JsonAdd();
    JsonSend();
    zoneOn[nr] = 0;
    if (zoneOn[1] == 0 && zoneOn[2] == 0 && zoneOn[3] == 0) { sleep(150); LampOff(); }
}

/* nr: 1 = oben, 2 = seite, 3 = unten */
void SetZone(int nr, int v) {
    int t;
    t = Decode(v);
    if (t == 0) { ZoneOff(nr); return; }
    LampOn();
    JsonStart();
    PkClear(); pk[0] = 0x33; pk[1] = 0x30; pk[2] = nr; pk[3] = 1; JsonAdd();

    PkClear(); pk[0] = 0x33; pk[1] = 0x05; pk[2] = 0x2C; pk[3] = nr; pk[4] = 1;
    if (nr == 3) {
        if (t != 1) dk = 3000;                      /* unten kann nur Weiss */
        pk[5] = (dk >> 8) & 255; pk[6] = dk & 255;
    } else {
        if (t == 1) { pk[8] = (dk >> 8) & 255; pk[9] = dk & 255; }
        else        { pk[5] = dr; pk[6] = dg; pk[7] = db; }
        if (nr == 2) pk[10] = 255;                  /* Segmentmaske: alle */
    }
    JsonAdd();

    PkClear(); pk[0] = 0x33; pk[1] = 0x05; pk[2] = 0x2C; pk[3] = nr; pk[4] = 2;
    if (dpct < 1) dpct = 1;
    pk[5] = dpct;
    if (nr == 2) pk[6] = 255;
    JsonAdd();
    JsonSend();
    zoneOn[nr] = 1;
}

/* Dimmerwert -> Musternummer: 1-10 % = 1, 11-20 % = 2, ... (ueber der Anzahl -> letztes Muster) */
int MusterNr(int v) {
    int m;
    if (v <= 0) return 0;
    m = (v + 9) / 10;
    if (m > MUSTER_ANZAHL) m = MUSTER_ANZAHL;
    return m;
}

void SetMuster(int m, int pct) {
    int s; int o;
    if (m < 1 || m > MUSTER_ANZAHL) return;
    if (pct < 1) pct = 70;
    if (pct > 100) pct = 100;
    LampOn();
    JsonStart();
    PkClear(); pk[0] = 0x33; pk[1] = 0x30; pk[2] = 2; pk[3] = 1; JsonAdd();
    for (s = 0; s < 8; s++) {
        o = (m - 1) * 24 + s * 3;
        PkClear();
        pk[0] = 0x33; pk[1] = 0x05; pk[2] = 0x2C; pk[3] = 2; pk[4] = 1;
        pk[5] = MUSTER[o]; pk[6] = MUSTER[o + 1]; pk[7] = MUSTER[o + 2];
        pk[10] = 1 << s;                            /* Segment s+1 */
        JsonAdd();
    }
    JsonSend();
    sleep(150);
    JsonStart();
    PkClear(); pk[0] = 0x33; pk[1] = 0x05; pk[2] = 0x2C; pk[3] = 2; pk[4] = 2; pk[5] = pct; pk[6] = 255;
    JsonAdd();
    JsonSend();
    zoneOn[2] = 1;
}

int ReadIn(int i) {
    float f;
    f = getinput(i);
    if (f < 0) return 0;
    return (int)(f + 0.5);
}

/* ===== HAUPTSCHLEIFE ============================================ */

int last[5];
int cur;
int candM;
int candCount;
int cloud;
int i;

setoutputtext(1, "Start 1");
InitMuster();
strcpy(ip, IP_ADDRESS);

sprintf(status, "Skript gestartet, IP %s", ip);
setoutputtext(1, status);

for (i = 0; i < 4; i++) zoneOn[i] = 1;
for (i = 0; i < 5; i++) last[i] = -1;          /* beim Start aktuellen Zustand einmal senden */
candM = -1; candCount = 0; cloud = 0;

while (1) {
    cur = ReadIn(5);                                /* I6 Cloud-Szene */
    if (cur > 0 && cloud == 0) { cloud = 1; setoutputtext(1, "Cloud-Szene aktiv"); }
    if (cur <= 0 && cloud == 1) {
        cloud = 0;
        setoutputtext(1, "Cloud-Szene beendet");
        for (i = 0; i < 4; i++) zoneOn[i] = 1;
        for (i = 0; i < 5; i++) last[i] = -1;      /* alles neu senden */
        candM = -1; candCount = 0;
    }
    if (cloud == 1) { sleep(LOOP_MS); continue; }

    cur = ReadIn(0);                                /* I1 unten */
    if (cur != last[0]) {
        last[0] = cur;
        sprintf(status, "I1 unten = %d", cur); setoutputtext(1, status);
        SetZone(3, cur);
    }

    cur = ReadIn(1);                                /* I2 seite */
    if (cur != last[1]) {
        last[1] = cur;
        sprintf(status, "I2 seite = %d", cur); setoutputtext(1, status);
        if (cur > 0 || last[3] == 0) SetZone(2, cur);
    }

    cur = ReadIn(2);                                /* I3 oben */
    if (cur != last[2]) {
        last[2] = cur;
        sprintf(status, "I3 oben = %d", cur); setoutputtext(1, status);
        SetZone(1, cur);
    }

    cur = MusterNr(ReadIn(3));                      /* I4 Muster (erst nach 0,5 s Ruhe) */
    if (cur != candM) { candM = cur; candCount = 0; }
    else if (candCount < 500 / LOOP_MS) candCount++;
    if (candCount >= 500 / LOOP_MS && cur != last[3]) {
        if (last[3] < 0 && cur == 0) { last[3] = 0; }
        else {
        last[3] = cur;
        sprintf(status, "I4 muster = %d", cur); setoutputtext(1, status);
        if (cur > 0) SetMuster(cur, last[4]);
        else SetZone(2, last[1]);                   /* zurueck zur RGB-Farbe oder aus */
        }
    }

    cur = ReadIn(4);                                /* I5 Musterhelligkeit */
    if (cur > 100) cur = 100;
    if (cur != last[4]) {
        last[4] = cur;
        if (last[3] > 0) SetMuster(last[3], cur);
    }

    sleep(LOOP_MS);
}
