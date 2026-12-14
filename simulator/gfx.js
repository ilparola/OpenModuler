/* OpenModuler — primitive grafiche del display (240x240, tondo, GC9A01).
 *
 * REGOLA: ui.js disegna SOLO tramite queste funzioni. Ognuna ha un equivalente diretto
 * sul firmware (LVGL o renderer custom), così la UI si rifà identica sul display:
 *   clear      → lv_obj_set_style_bg_color(scr) / fillScreen
 *   circle     → lv_obj (radius LV_RADIUS_CIRCLE) / fillCircle
 *   ring       → lv_obj con border / drawCircle spessa
 *   arc        → lv_arc (rounded) / arco antialiasing
 *   rrect      → lv_obj con radius / fillRoundRect
 *   tri        → lv_canvas / fillTriangle
 *   text       → lv_label con font Inter convertito (lv_font_conv, stesse dimensioni in px)
 * Angoli in gradi: 0 = alto (ore 12), crescono in senso ORARIO.
 * Coordinate intere in pixel del display, origine in alto a sinistra, centro (120,120).
 */
(function (root) {
  const FONTS = {
    // nome: dimensione in px e peso (Inter). Sul firmware: un font LVGL per riga di questa tabella.
    xs:   { px: 10, w: 700 },
    s:    { px: 12, w: 600 },
    m:    { px: 14, w: 700 },
    l:    { px: 18, w: 800 },
    xl:   { px: 24, w: 800 },
    xxl:  { px: 40, w: 800 },
    huge: { px: 64, w: 800 },
  };
  const FAMILY = "Inter, system-ui, sans-serif";

  function rad(a) { return (a - 90) * Math.PI / 180; }

  function createGfx(ctx) {
    const setFont = (f) => { const F = FONTS[f]; ctx.font = `${F.w} ${F.px}px ${FAMILY}`; };
    return {
      W: 240, H: 240, CX: 120, CY: 120, FONTS,
      clear(c) { ctx.fillStyle = c; ctx.fillRect(0, 0, 240, 240); },
      circle(x, y, r, c) { ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fillStyle = c; ctx.fill(); },
      ring(x, y, r, w, c) { ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.lineWidth = w; ctx.strokeStyle = c; ctx.stroke(); },
      arc(x, y, r, w, a0, a1, c, round = true) {
        if (a1 <= a0) return;
        ctx.beginPath(); ctx.arc(x, y, r, rad(a0), rad(a1));
        ctx.lineWidth = w; ctx.strokeStyle = c; ctx.lineCap = round ? "round" : "butt"; ctx.stroke();
        ctx.lineCap = "butt";
      },
      rrect(x, y, w, h, r, c, fill = true, lw = 1) {
        ctx.beginPath(); ctx.roundRect(x, y, w, h, r);
        if (fill) { ctx.fillStyle = c; ctx.fill(); } else { ctx.lineWidth = lw; ctx.strokeStyle = c; ctx.stroke(); }
      },
      tri(x1, y1, x2, y2, x3, y3, c) {
        ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.lineTo(x3, y3); ctx.closePath();
        ctx.fillStyle = c; ctx.fill();
      },
      text(s, x, y, f, c, align = "center") {
        setFont(f); ctx.fillStyle = c; ctx.textAlign = align; ctx.textBaseline = "middle";
        ctx.fillText(s, x, y);
      },
      textWidth(s, f) { setFont(f); return ctx.measureText(s).width; },
      // punto su un cerchio (angolo 0 = alto, orario)
      polar(r, a, cx = 120, cy = 120) {
        const t = a * Math.PI / 180;
        return [cx + r * Math.sin(t), cy - r * Math.cos(t)];
      },
    };
  }

  root.OMGfx = { createGfx, FONTS };
})(window);
