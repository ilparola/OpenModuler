// =====================================================================
//  OpenModuler — contenitore stampabile in 3D (FDM)
//  Licenza: come il resto del progetto OpenModuler.
//
//  Parti (scegli con "parte", oppure da riga di comando con -D parte="..."):
//    "assemblato"      scocca + fondo + componenti fantasma (solo controllo)
//    "esploso"         come sopra, con il fondo staccato
//    "scocca"          parte superiore (pannello + pareti), orientata per la stampa
//    "fondo"           coperchio inferiore con i distanziali della PCB, orientato per la stampa
//    "cornice_display" anello che blocca il display tondo sotto il pannello
//    "sezione"         assemblato tagliato a metà (controllo delle altezze)
//
//  Sistema di riferimento (vista dall'alto, pedale davanti al musicista):
//    X = da sinistra a destra, Y = dal lato del musicista verso il retro,
//    Z = verso l'alto. Origine = angolo interno anteriore sinistro,
//    sulla faccia superiore del fondo (pavimento interno).
//
//  I valori marcati [DA VERIFICARE] sono stime: vanno misurati sui pezzi veri
//  (vedi enclosure/README.md, sezione "Misure da confermare").
// =====================================================================

/* [Parte da generare] */
parte = "assemblato"; // [assemblato, esploso, montaggio, scocca, scritte, fondo, cornice_display, sezione]
mostra_componenti = true;   // componenti fantasma nelle viste di controllo
scritte_modo = "intarsio";  // [intarsio, incise, nessuna] intarsio = scritte a filo in un secondo colore (parte "scritte")
scritte_prof = 0.6;         // spessore delle scritte (3 strati da 0,2 mm)
scritta_fs1  = "BYPASS";
scritta_fs2  = "NEXT / PREV";  // tap = NEXT, pressione lunga = PREV
scritta_nome = "";             // nome sul pannello ("" = nessuno), es. "OpenModuler"

/* [Scatola: dimensioni interne] */
int_l = 106;      // larghezza interna (X)
int_p = 128;      // profondità interna (Y)
int_h = 44;       // altezza interna, dal pavimento al sotto del pannello (Z)

/* [Spessori] */
parete      = 3.0;   // pareti laterali
pannello    = 4.0;   // pannello superiore (quello che si calpesta)
fondo_s     = 3.0;   // piastra del fondo
raggio_est  = 5.0;   // raggio degli spigoli verticali esterni
smusso_sup  = 1.2;   // smusso del bordo superiore

/* [Tolleranze FDM] */
gioco       = 0.25;  // gioco generico tra parti stampate
gioco_foro  = 0.3;   // maggiorazione dei fori per componenti (diametro)
gioco_fondo = 0.3;   // gioco tra labbro del fondo e pareti interne

/* [Viti del fondo] */
vite_d          = 3.0;   // M3
inserti_a_caldo = true;  // true = inserti filettati M3 a caldo; false = vite autofilettante nella plastica
inserto_d       = 4.0;   // foro per inserto M3 (tipo 4.0 x 5.7) [DA VERIFICARE con gli inserti che usi]
inserto_h       = 6.0;   // profondità del foro per l'inserto
autofil_d       = 2.6;   // foro per vite M3 autofilettante
torretta_d      = 9.0;   // diametro delle torrette agli angoli e dei pilastri
testa_svasata_d = 6.0;   // testa della vite M3 svasata (ISO 10642 ~ 6.0)
foro_passante_d = 3.4;   // foro passante nel fondo
vite_lung_max   = 10;    // vite più lunga usabile per il fondo (M3x8 o M3x10)

/* [PCB rev A (dal file KiCad)] */
pcb_l = 90;  pcb_p = 60;  pcb_s = 1.6;
// fori M3 della PCB, coordinate KiCad (origine in alto a sinistra, Y in giù)
pcb_fori = [[14.62, 30.0], [86.0, 30.0], [48.0, 48.0]];
distanziale_h  = 6.0;    // altezza dei distanziali della PCB (sotto la scheda)
distanziale_d  = 7.0;
distanziale_foro = 2.6;  // M3 autofilettante; 4.0 se usi inserti
pcb_gioco_retro = 0.3;   // gioco tra bordo PCB e parete posteriore (USB del Daisy)

/* [Daisy Seed3 (datasheet Electro-Smith)] */
daisy_l = 18; daisy_p = 51; daisy_s = 1.6;
daisy_cx = 14.62; daisy_cy = 30.13;   // centro, coordinate KiCad (tra J9 e J8)
strip_h  = 8.5;     // altezza delle strip femmina [DA VERIFICARE: 8.5 mm è lo standard]
usb_l = 8.94; usb_h = 3.25;           // USB-C del Daisy
usb_sporge = 1.55;                     // quanto la USB-C sporge oltre la scheda del Daisy
usb_foro_l = 13.0;  usb_foro_h = 8.0;  // apertura nella parete: deve passare la plastica della spina
usb_sopra  = true;  // USB-C sul lato superiore del Daisy [DA VERIFICARE sul pezzo]

/* [Footswitch (momentanei SPST soft-touch, filetto 12 mm)] */
fs_x       = [23, 83];   // FS1 (BYPASS) a sinistra, FS2 (BRANI) a destra
fs_y       = 26;
fs_foro_d  = 12.0;       // filetto M12 [DA VERIFICARE]
fs_corpo_d = 18;         // ingombro del corpo sotto il pannello [DA VERIFICARE]
fs_corpo_h = 28;         // corpo + linguette sotto il pannello [DA VERIFICARE]
fs_anello_di = 25;       // diametro interno dell'anello di rinforzo (spazio per dado e chiave)
fs_anello_s  = 3.0;      // spessore dell'anello
nervatura_h  = 7.0;      // altezza delle nervature sotto il pannello
nervatura_s  = 2.4;      // spessore delle nervature

/* [Pilastri anti-schiacciamento (dal pannello al fondo)] */
pilastri = [[23, 45], [53, 45], [83, 45]];
pilastro_gioco = 0.2;    // luce tra pilastro e fondo: si chiude quando avviti
pilastro_d     = 12;     // diametro dei pilastri (più grosso delle torrette d'angolo)
pilastro_raccordo = 3;   // raccordo conico tra pilastro e pannello (allarga l'attacco)
pilastro_base  = 2;      // allargamento conico anche al piede del pilastro

/* [LED di stato] */
led_x = 53; led_y = 26;
led_d = 3.0;             // LED 3 mm (5 mm se preferisci)

/* [Display tondo GC9A01 1.28"] */
disp_x = 38; disp_y = 70;
disp_finestra_d = 33.0;   // area attiva 32.4 mm (GC9A01 240x240)
disp_mod_d   = 38.0;      // diametro della scheda del modulo [DA VERIFICARE]
disp_mod_s   = 4.0;       // vetro + PCB del modulo [DA VERIFICARE]
disp_cornice_s = 1.2;     // spessore del pannello davanti al vetro
disp_linguetta = true;    // il modulo ha una linguetta con i pin? [DA VERIFICARE]
disp_ling_l  = 20;        // larghezza linguetta
disp_ling_p  = 8;         // sporgenza linguetta oltre il cerchio
disp_ling_ang = 180;      // direzione della linguetta (180 = verso sinistra)
disp_vite_d  = 2.6;       // viti M3 svasate x 8 mm, autofilettanti nella plastica
disp_orecchie_s = 4.0;    // spessore delle orecchie della cornice (vite M3x8 svasata a filo, ~3.7 mm di presa)
disp_viti_ang = [40, 90, 330];   // posizione delle 3 viti (gradi, 0 = verso destra): lontane da linguetta, pilastri e jack
disp_anello_s = 2.0;      // spessore dell'anello di bloccaggio
disp_anello_bordo = 2.5;  // quanto l'anello copre il bordo del modulo

/* [Encoder EC11] */
enc_x = 82; enc_y = 70;
enc_foro_d = 7.0;          // boccola M7 [DA VERIFICARE]
enc_pannello = 2.0;        // spessore locale del pannello (la boccola è corta, ~5 mm)
enc_scasso_d = 16;         // diametro dell'alleggerimento sotto il pannello
enc_dentino = false;       // foro per il dentino antirotazione
enc_dentino_x = 7.0;       // distanza del dentino dal centro [DA VERIFICARE]
enc_dentino_d = 2.5;

/* [Jack e alimentazione] */
jack_z     = 32;     // altezza degli assi dal pavimento interno
jack_foro_d = 9.5;   // jack 6.35 mm, boccola 3/8" [DA VERIFICARE]
dc_foro_d   = 12.0;  // presa DC 2.1 mm da pannello [DA VERIFICARE]
jack_corpo_p = 28;   // profondità del jack dentro la scatola [DA VERIFICARE]
// [parete ("sx", "dx", "retro"), posizione lungo la parete, diametro foro, etichetta, profondità del corpo]
// sx/dx: posizione = Y dal davanti; retro: posizione = X da sinistra (vista del musicista).
// Come nei pedali classici: ingresso a destra, uscite a sinistra, alimentazione dietro.
// Tra due jack sulla stessa parete servono almeno ~25 mm per le spine.
fori_jack = [["sx", 88, jack_foro_d, "OUT L", jack_corpo_p],
             ["sx", 113, jack_foro_d, "OUT R", jack_corpo_p],
             ["dx", 110, jack_foro_d, "IN",    jack_corpo_p],
             ["retro", 40, dc_foro_d, "9V",   20]];
goccia = true;       // fori "a goccia" per stampare senza supporti

/* [Piedini] */
piedino_d = 10.5;    // piedini adesivi in gomma da 10 mm
piedino_inc = 0.8;   // incavo nel fondo

$fn = 72;
eps = 0.01;

// ---------------------------------------------------------------------
// Derivate
// ---------------------------------------------------------------------
est_l = int_l + 2*parete;
est_p = int_p + 2*parete;
alt_scocca = int_h + pannello;              // la scocca va da z=0 a z=alt_scocca
pcb_x0 = (int_l - pcb_l) / 2;               // PCB centrata in X
pcb_y0 = int_p - pcb_gioco_retro - pcb_p;   // PCB contro la parete posteriore
pcb_z0 = distanziale_h;                     // faccia inferiore della PCB
pcb_top = pcb_z0 + pcb_s;
daisy_z0 = pcb_top + strip_h;               // faccia inferiore del Daisy
usb_z = usb_sopra ? daisy_z0 + daisy_s + usb_h/2 : daisy_z0 - usb_h/2;

// La PCB è ruotata di 180° rispetto alla vista di KiCad: il bordo con la USB
// del Daisy (Y KiCad = 60) va contro la parete posteriore.
function pcb2box(p) = [pcb_x0 + (pcb_l - p[0]), pcb_y0 + p[1]];

usb_xy = pcb2box([daisy_cx, daisy_cy + daisy_p/2 + usb_sporge]);
torrette = [[parete/2 + 1, parete/2 + 1], [int_l - parete/2 - 1, parete/2 + 1],
            [parete/2 + 1, int_p - parete/2 - 1], [int_l - parete/2 - 1, int_p - parete/2 - 1]];
viti_fondo = concat(torrette, pilastri);

// ---------------------------------------------------------------------
// Utilità
// ---------------------------------------------------------------------
module rettangolo_arrotondato(l, p, r) {
    translate([r, r]) offset(r = r) square([l - 2*r, p - 2*r]);
}
// pianta esterna della scatola (origine sull'angolo interno)
module pianta_esterna(extra = 0) {
    translate([-parete - extra, -parete - extra])
        rettangolo_arrotondato(est_l + 2*extra, est_p + 2*extra, raggio_est + extra);
}
module pianta_interna(extra = 0) {
    r = max(0.5, raggio_est - parete);
    translate([-extra, -extra]) rettangolo_arrotondato(int_l + 2*extra, int_p + 2*extra, r + extra);
}
// foro orizzontale lungo Y; la punta della goccia va verso -Z
// (la scocca si stampa capovolta, quindi in stampa la punta è in alto)
module foro_y(d, lungh) {
    rotate([-90, 0, 0]) linear_extrude(lungh) {
        circle(d = d);
        if (goccia) intersection() {
            rotate(45) square(d/2);     // punta a 45°
            translate([-d/2, 0]) square([d, d * 0.62]); // troncata
        }
    }
}
// sistema locale sulla faccia interna di una parete: X lungo la parete, +Y verso l'esterno
module su_parete(lato, pos, z) {
    if (lato == "sx") translate([0, pos, z]) rotate(90) children();
    else if (lato == "dx") translate([int_l, pos, z]) rotate(-90) children();
    else translate([pos, int_p, z]) children();
}
function pos_etichetta(f) = f[0] == "sx" ? [8, f[1]] : f[0] == "dx" ? [int_l - 8, f[1]] : [f[1], int_p - 6];
module testo(t, dim = 4) {
    text(t, size = dim, font = "Liberation Sans:style=Bold", halign = "center", valign = "center");
}

// ---------------------------------------------------------------------
// SCOCCA (pannello superiore + pareti)
// ---------------------------------------------------------------------
module guscio_pieno() {
    hull() {
        linear_extrude(alt_scocca - smusso_sup) pianta_esterna();
        linear_extrude(alt_scocca) offset(delta = -smusso_sup) pianta_esterna();
    }
}

module rinforzi() {
    // anelli attorno ai footswitch
    for (x = fs_x) translate([x, fs_y, int_h - nervatura_h])
        difference() {
            cylinder(d = fs_anello_di + 2*fs_anello_s, h = nervatura_h + eps);
            translate([0, 0, -eps]) cylinder(d = fs_anello_di, h = nervatura_h + 1);
        }
    // nervature: anello -> parete anteriore, parete laterale, pilastro dietro
    ra = fs_anello_di/2 + fs_anello_s/2;
    for (i = [0 : len(fs_x) - 1]) {
        x = fs_x[i];
        lato = (x < int_l/2) ? 0 : int_l;
        nerv([x, fs_y - ra], [x, 0]);                          // verso il davanti
        nerv([x + (lato == 0 ? -ra : ra), fs_y], [lato, fs_y]); // verso il fianco
        nerv([x, fs_y + ra], [x, pilastri[i == 0 ? 0 : len(pilastri) - 1][1]]); // verso il pilastro
        nerv([x + (lato == 0 ? ra : -ra), fs_y], [led_x + (lato == 0 ? -4 : 4), fs_y]); // verso il LED
    }
    // trave trasversale tra i pilastri
    nerv(pilastri[0], pilastri[len(pilastri) - 1]);
}
module nerv(a, b) {
    hull() for (p = [a, b]) translate([p[0], p[1], int_h - nervatura_h])
        cylinder(d = nervatura_s, h = nervatura_h + eps, $fn = 16);
}

module torretta(xy, h_top) {
    translate([xy[0], xy[1], 0]) cylinder(d = torretta_d, h = h_top);
}

module colonne() {
    // torrette agli angoli (a tutta altezza) e pilastri sotto i footswitch
    for (t = torrette) torretta(t, int_h + eps);
    for (p = pilastri) translate([p[0], p[1], pilastro_gioco]) {
        h = int_h - pilastro_gioco;
        cylinder(d = pilastro_d, h = h + eps);
        // raccordo verso il pannello: l'attacco è il punto più sollecitato
        translate([0, 0, h - pilastro_raccordo])
            cylinder(d1 = pilastro_d, d2 = pilastro_d + 2*pilastro_raccordo, h = pilastro_raccordo + eps);
        // piede più largo: più appoggio sul fondo
        cylinder(d1 = pilastro_d + 2*pilastro_base, d2 = pilastro_d, h = pilastro_base * 2);
    }
}

module fori_viti_scocca() {
    for (v = viti_fondo) translate([v[0], v[1], -eps])
        cylinder(d = inserti_a_caldo ? inserto_d : autofil_d,
                 h = (inserti_a_caldo ? inserto_h : 12) + pilastro_gioco + 1);
    // oltre l'inserto: spazio per la punta di viti più lunghe (M3x10)
    for (v = viti_fondo) translate([v[0], v[1], -eps])
        cylinder(d = vite_d, h = vite_lung_max - fondo_s + pilastro_gioco + 1, $fn = 20);
}

module supporti_display() {
    // torrette per le viti della cornice (a 0°, 120°... saltando la linguetta)
    r = disp_mod_d/2 + disp_vite_d/2 + 2.2;
    sporg = disp_mod_s - (pannello - disp_cornice_s) - 0.3;   // quanto il modulo sporge sotto il pannello, meno il precarico
    for (a = angoli_viti_display()) translate([disp_x + r*cos(a), disp_y + r*sin(a), int_h - max(sporg, 0)])
        cylinder(d = disp_vite_d + 4, h = max(sporg, 0) + eps, $fn = 24);
}
function angoli_viti_display() = disp_viti_ang;

module sagoma_modulo_display(extra = 0) {
    circle(d = disp_mod_d + extra);
    if (disp_linguetta) rotate(disp_ling_ang)
        translate([0, -(disp_ling_l + extra)/2]) square([disp_mod_d/2 + disp_ling_p + extra/2, disp_ling_l + extra]);
}

module tagli_pannello() {
    zt = alt_scocca;
    // footswitch
    for (x = fs_x) translate([x, fs_y, int_h - nervatura_h - 1]) cylinder(d = fs_foro_d + gioco_foro, h = 50);
    // LED
    translate([led_x, led_y, int_h - 1]) cylinder(d = led_d + gioco_foro, h = 20, $fn = 32);
    // display: finestra con svasatura e sede del modulo
    translate([disp_x, disp_y, 0]) {
        translate([0, 0, int_h - 1]) cylinder(d = disp_finestra_d, h = 20);
        translate([0, 0, zt - 1.2]) cylinder(d1 = disp_finestra_d, d2 = disp_finestra_d + 2*1.2 + 0.4, h = 1.2 + eps);
        translate([0, 0, int_h - eps]) linear_extrude(pannello - disp_cornice_s + eps)
            sagoma_modulo_display(gioco_foro * 2);
    }
    // fori per le viti della cornice
    r = disp_mod_d/2 + disp_vite_d/2 + 2.2;
    for (a = angoli_viti_display()) translate([disp_x + r*cos(a), disp_y + r*sin(a), int_h - 10])
        cylinder(d = disp_vite_d, h = 10 + pannello - 1.2, $fn = 16);
    // encoder
    translate([enc_x, enc_y, 0]) {
        translate([0, 0, int_h - 1]) cylinder(d = enc_foro_d + gioco_foro, h = 20, $fn = 40);
        translate([0, 0, int_h - eps]) cylinder(d = enc_scasso_d, h = pannello - enc_pannello + eps);
        if (enc_dentino) translate([enc_dentino_x, 0, int_h - 1]) cylinder(d = enc_dentino_d, h = 1 + pannello - 0.8, $fn = 16);
    }
    // sedi delle scritte (riempite dalla parte "scritte" in intarsio, vuote se incise)
    if (scritte_modo != "nessuna") translate([0, 0, zt - scritte_prof]) linear_extrude(scritte_prof + 1) scritte_2d();
}

module tagli_pareti() {
    // jack e alimentazione
    for (f = fori_jack) su_parete(f[0], f[1], jack_z) translate([0, -1, 0]) foro_y(f[2] + gioco_foro, parete + 2);
    // USB-C del Daisy
    translate([usb_xy[0] - usb_foro_l/2, int_p - 1, usb_z - usb_foro_h/2])
        cube([usb_foro_l, parete + 2, usb_foro_h]);
}

module scritte_2d() {
    translate([fs_x[0], fs_y - 16]) testo(scritta_fs1, 4.5);
    translate([fs_x[1], fs_y - 16]) testo(scritta_fs2, 4.5);
    for (f = fori_jack) translate(pos_etichetta(f)) testo(f[3], 3.6);
    translate([usb_xy[0], int_p - 6]) testo("USB", 3.6);
    if (scritta_nome != "") translate([int_l/2 + 7, disp_y + disp_mod_d/2 + 10]) testo(scritta_nome, 6);
}
// le scritte a colori: riempiono esattamente le sedi nel pannello, a filo
module scritte() {
    translate([0, 0, alt_scocca - scritte_prof]) linear_extrude(scritte_prof) scritte_2d();
}

module scocca() {
    difference() {
        union() {
            difference() {
                guscio_pieno();
                translate([0, 0, -eps]) linear_extrude(int_h + eps) pianta_interna();
            }
            intersection() {
                union() { rinforzi(); colonne(); supporti_display(); }
                translate([0, 0, -1]) linear_extrude(alt_scocca + 2) pianta_interna(eps);
            }
        }
        tagli_pannello();
        tagli_pareti();
        fori_viti_scocca();
    }
}

// ---------------------------------------------------------------------
// FONDO
// ---------------------------------------------------------------------
labbro_h = 2.5;   // labbro che entra nella scocca e la centra
labbro_s = 1.6;

module fondo() {
    difference() {
        union() {
            // piastra
            translate([0, 0, -fondo_s]) linear_extrude(fondo_s) pianta_esterna();
            // labbro di centraggio (interrotto attorno alle torrette)
            difference() {
                linear_extrude(labbro_h) difference() {
                    pianta_interna(-gioco_fondo);
                    pianta_interna(-gioco_fondo - labbro_s);
                }
                for (t = torrette) translate([t[0], t[1], -1]) cylinder(d = torretta_d + 2*gioco + 2, h = labbro_h + 2);
                // spazio per l'apertura USB e per i fili vicino alla parete posteriore
            }
            // distanziali della PCB
            for (f = pcb_fori) let(p = pcb2box(f)) translate([p[0], p[1], -eps])
                cylinder(d = distanziale_d, h = distanziale_h + eps);
        }
        // fori dei distanziali
        // (ciechi: restano 1.2 mm di fondo sotto)
        for (f = pcb_fori) let(p = pcb2box(f)) translate([p[0], p[1], -fondo_s + 1.2])
            cylinder(d = distanziale_foro, h = distanziale_h + fondo_s, $fn = 24);
        // viti svasate verso la scocca
        for (v = viti_fondo) translate([v[0], v[1], 0]) {
            translate([0, 0, -fondo_s - 1]) cylinder(d = foro_passante_d, h = fondo_s + 2, $fn = 24);
            translate([0, 0, -fondo_s - eps]) cylinder(d1 = testa_svasata_d + 0.4, d2 = foro_passante_d, h = (testa_svasata_d + 0.4 - foro_passante_d)/2, $fn = 32);
        }
        // incavi per i piedini: agli angoli e sotto il pilastro centrale
        for (p = concat([for (t = torrette) [t[0] + (t[0] < int_l/2 ? 8 : -8), t[1] + (t[1] < int_p/2 ? 8 : -8)]],
                        [[pilastri[1][0], pilastri[1][1] + 10]]))
            translate([p[0], p[1], -fondo_s - eps]) cylinder(d = piedino_d, h = piedino_inc);
        // scritta sotto
        if (scritte_modo != "nessuna") translate([int_l/2, int_p/2 + 20, -fondo_s - eps]) linear_extrude(0.6)
            mirror([1, 0]) testo("OpenModuler rev A", 5);
    }
}

// ---------------------------------------------------------------------
// CORNICE DEL DISPLAY (anello che preme il modulo contro il pannello)
// ---------------------------------------------------------------------
module cornice_display() {
    r = disp_mod_d/2 + disp_vite_d/2 + 2.2;
    difference() {
        linear_extrude(disp_anello_s) difference() {
            hull() for (a = angoli_viti_display()) translate([r*cos(a), r*sin(a)]) circle(d = disp_vite_d + 5);
            circle(d = disp_mod_d - 2*disp_anello_bordo);
            // passaggio per linguetta e pin
            if (disp_linguetta) rotate(disp_ling_ang)
                translate([0, -(disp_ling_l + 4)/2]) square([disp_mod_d, disp_ling_l + 4]);
        }
        for (a = angoli_viti_display()) translate([r*cos(a), r*sin(a), -1])
            cylinder(d = vite_d + 0.4, h = disp_anello_s + 2, $fn = 20);
    }
    // orecchie più spesse verso il basso, con la sede svasata per la testa
    for (a = angoli_viti_display()) translate([r*cos(a), r*sin(a), disp_anello_s - disp_orecchie_s])
        difference() {
            cylinder(d = disp_vite_d + 5, h = disp_orecchie_s - eps, $fn = 32);
            translate([0, 0, -1]) cylinder(d = vite_d + 0.4, h = disp_orecchie_s + 2, $fn = 20);
            translate([0, 0, -eps]) cylinder(d1 = testa_svasata_d + 0.4, d2 = vite_d + 0.4, h = (testa_svasata_d + 0.4 - vite_d - 0.4)/2, $fn = 32);
        }
}

// ---------------------------------------------------------------------
// COMPONENTI FANTASMA (solo per controllare gli ingombri)
// ---------------------------------------------------------------------
module fantasmi() {
    // PCB
    color("green", 0.8) translate([pcb_x0, pcb_y0, pcb_z0]) difference() {
        cube([pcb_l, pcb_p, pcb_s]);
        for (f = pcb_fori) translate([pcb_l - f[0], f[1], -1]) cylinder(d = 3.2, h = 4);
    }
    // Daisy + strip + USB
    let(c = pcb2box([daisy_cx, daisy_cy])) {
        color("dimgray") translate([c[0] - daisy_l/2, c[1] - daisy_p/2, daisy_z0]) cube([daisy_l, daisy_p, daisy_s]);
        color("black") for (dx = [-7.62, 7.62]) translate([c[0] + dx - 1.27, c[1] - 24.13 - 1.27, pcb_top]) cube([2.54, 50.8, strip_h]);
    }
    color("silver") translate([usb_xy[0] - usb_l/2, usb_xy[1] - 7.35, usb_z - usb_h/2]) cube([usb_l, 7.35, usb_h]);
    // connettori Dupont sugli header (ingombro indicativo, 14 mm sopra la PCB)
    color("orange", 0.6) for (h = [[26, 55, 8], [49, 55, 6], [65.5, 55, 2], [71.6, 55, 2], [77.7, 55, 2]])
        let(p = pcb2box([h[0], h[1]])) translate([p[0] - 2.54*(h[2]-0.5), p[1] - 1.27, pcb_top]) cube([2.54*h[2], 2.54, 14]);
    // footswitch
    for (x = fs_x) translate([x, fs_y, 0]) {
        color("silver") translate([0, 0, int_h - fs_corpo_h]) cylinder(d = fs_corpo_d, h = fs_corpo_h);
        color("silver") translate([0, 0, alt_scocca]) cylinder(d = 12, h = 6);
        color("dimgray") translate([0, 0, alt_scocca + 6]) cylinder(d = 15, h = 6);
    }
    // LED
    color("red") translate([led_x, led_y, int_h - 4]) cylinder(d = led_d, h = 4 + pannello);
    // display
    color("royalblue", 0.9) translate([disp_x, disp_y, alt_scocca - disp_cornice_s - disp_mod_s])
        linear_extrude(disp_mod_s) sagoma_modulo_display();
    color("royalblue", 0.6) translate([disp_x, disp_y, alt_scocca - disp_cornice_s - disp_mod_s - 9]) rotate(disp_ling_ang)
        translate([disp_mod_d/2 + 2, -10, 0]) cube([2.54, 20, 9]);   // pin del modulo
    // cornice del display montata
    color("gold") translate([disp_x, disp_y, int_h - (disp_mod_s - (pannello - disp_cornice_s) - 0.3) - disp_anello_s]) cornice_display();
    // encoder
    translate([enc_x, enc_y, 0]) {
        color("silver") translate([-6.25, -6, alt_scocca - enc_pannello - 7]) cube([12.5, 12, 7]);
        color("silver") translate([0, 0, alt_scocca - enc_pannello]) cylinder(d = 7, h = 7);
        color("dimgray") translate([0, 0, alt_scocca + 3]) cylinder(d = 20, h = 15);
    }
    // jack e presa DC
    for (f = fori_jack) su_parete(f[0], f[1], jack_z) {
        color("silver") rotate([90, 0, 0]) cylinder(d = f[2] + 3, h = f[4]);
        color("silver") rotate([-90, 0, 0]) translate([0, 0, parete]) cylinder(d = f[2] * 1.6, h = 3, $fn = 6);
        // spina (ingombro di un connettore dritto Ø 14 x 40)
        color("black", 0.5) rotate([-90, 0, 0]) translate([0, 0, parete + 3]) cylinder(d = 14, h = 40);
    }
}

// ---------------------------------------------------------------------
// Selezione della parte
// ---------------------------------------------------------------------
module assemblato(distacco = 0) {
    color("#d8d8d8") scocca();
    if (scritte_modo == "intarsio") color("#202020") scritte();
    color("#a0a0a0") translate([0, 0, -distacco]) fondo();
    if (mostra_componenti) translate([0, 0, -distacco/2]) fantasmi();
}

// ---------------------------------------------------------------------
// SCHEMA DI MONTAGGIO: esploso con inserti e viti colorati
//   ottone = inserti a caldo, blu = viti del fondo, verde = viti della PCB,
//   rosso = viti della cornice del display
// ---------------------------------------------------------------------
module vite_svasata(l, col) {   // testa in basso (z=0), gambo verso +Z
    color(col) {
        cylinder(d1 = testa_svasata_d, d2 = vite_d, h = (testa_svasata_d - vite_d)/2, $fn = 24);
        cylinder(d = vite_d, h = l, $fn = 16);
    }
}
module inserto() { color("#c8a040") difference() {
    cylinder(d = inserto_d + 0.4, h = 5.7, $fn = 24);
    translate([0, 0, -1]) cylinder(d = vite_d, h = 8, $fn = 16);
} }
module montaggio() {
    d_fondo = 70;     // distacco del fondo
    d_pcb   = 35;     // distacco della PCB
    color("#d8d8d8", 0.35) scocca();
    if (scritte_modo == "intarsio") color("#202020") scritte();
    // inserti: sotto le torrette e i pilastri, pronti da infilare con il saldatore
    for (v = viti_fondo) translate([v[0], v[1], -12]) inserto();
    // fondo e viti svasate da sotto
    translate([0, 0, -d_fondo]) {
        color("#a0a0a0") fondo();
        for (v = viti_fondo) translate([v[0], v[1], -fondo_s - 14]) vite_svasata(8, "royalblue");
        // piedini
        for (p = concat([for (t = torrette) [t[0] + (t[0] < int_l/2 ? 8 : -8), t[1] + (t[1] < int_p/2 ? 8 : -8)]],
                        [[pilastri[1][0], pilastri[1][1] + 10]]))
            color("#303030") translate([p[0], p[1], -fondo_s - 6]) cylinder(d = 10, h = 2.5);
    }
    // PCB a metà strada, con le sue 3 viti dall'alto
    translate([0, 0, -d_pcb]) {
        color("green", 0.9) translate([pcb_x0, pcb_y0, pcb_z0]) difference() {
            cube([pcb_l, pcb_p, pcb_s]);
            for (f = pcb_fori) translate([pcb_l - f[0], f[1], -1]) cylinder(d = 3.2, h = 4);
        }
        let(c = pcb2box([daisy_cx, daisy_cy])) color("dimgray", 0.8)
            translate([c[0] - daisy_l/2, c[1] - daisy_p/2, daisy_z0 + 12]) cube([daisy_l, daisy_p, daisy_s]);
        for (f = pcb_fori) let(p = pcb2box(f)) translate([p[0], p[1], pcb_top + 4]) mirror([0, 0, 1]) mirror([0, 0, 1])
            color("limegreen") { translate([0, 0, 8]) cylinder(d = 5.5, h = 2, $fn = 24); cylinder(d = vite_d, h = 8, $fn = 16); }
    }
    // cornice del display staccata sotto la sua sede, con le 3 viti da sotto
    translate([0, 0, -14]) {
        color("gold") translate([disp_x, disp_y, int_h - (disp_mod_s - (pannello - disp_cornice_s) - 0.3) - disp_anello_s]) cornice_display();
        color("royalblue", 0.9) translate([disp_x, disp_y, alt_scocca - disp_cornice_s - disp_mod_s + 7]) linear_extrude(disp_mod_s) sagoma_modulo_display();
        r = disp_mod_d/2 + disp_vite_d/2 + 2.2;
        for (a = angoli_viti_display()) translate([disp_x + r*cos(a), disp_y + r*sin(a), int_h - 22]) vite_svasata(8, "red");
    }
}

if (parte == "assemblato") assemblato();
else if (parte == "montaggio") montaggio();
else if (parte == "esploso") assemblato(40);
else if (parte == "sezione") difference() {
    assemblato();
    translate([disp_x, -50, -50]) cube([300, 300, 200]);
}
else if (parte == "scocca") translate([0, 0, alt_scocca]) rotate([180, 0, 0]) scocca();   // pannello sul piatto
else if (parte == "scritte") translate([0, 0, alt_scocca]) rotate([180, 0, 0]) scritte(); // stessa posizione della scocca
else if (parte == "fondo") translate([0, 0, fondo_s]) fondo();
else if (parte == "cornice_display") translate([0, 0, disp_anello_s]) rotate([180, 0, 0]) cornice_display();   // faccia piana sul piatto
