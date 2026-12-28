
// ================================================================== The game's own themes (Resonance, Homebound)
// Their moving background: sound waves flowing across the page and a field of dots at the bottom. Each is drawn once, twice as
// wide as the page and repeating, and then only slid sideways, so it costs next to nothing. (The Gacha Hub copies this part.)
var WW_TH = ["resonance", "homebound"];   // var: the theme picker reads it
var wwOn = () => document.documentElement.classList.contains("ww");
function wwBg() {
  const L = $("wwBg"), root = document.documentElement; if (!L) return;
  const dk = !root.classList.contains("light"), key = wwOn() ? [innerWidth, innerHeight, dk].join() : "";
  if (L._k === key) return; L._k = key; L.textContent = ""; if (!key) return;
  const W = Math.max(innerWidth, 1200), H = innerHeight, T = Math.PI * 2;
  const layer = (cls, h, draw) => { const c = document.createElement("canvas"); c.className = cls; c.width = W * 2; c.height = h; draw(c.getContext("2d"), W * 2, h); L.append(c); };
  layer("ln", H, (x, w, h) => {
    x.lineWidth = 1;
    for (let k = 0; k < 30; k++) {
      x.beginPath();
      for (let i = 0; i <= w; i += 8) { const u = i / W, y = h * .34 + Math.sin(u * T + k * .05) * h * .13 + Math.sin(u * T * 2 + 1) * h * .03 + k * (9 + 6 * Math.sin(u * T + 2)); i ? x.lineTo(i, y) : x.moveTo(i, y); }
      const a = Math.sin(k / 30 * Math.PI); x.strokeStyle = dk ? `rgba(211,190,150,${.04 + .1 * a})` : `rgba(60,80,88,${.03 + .06 * a})`; x.stroke();
    }
  });
  layer("dt", Math.round(H * .3), (x, w, h) => {
    for (let r = 0; r < 26; r++) {
      const d = r / 26, n = Math.max(8, Math.round(W / (11 + d * 6))), gap = W / n;
      x.fillStyle = dk ? `rgba(226,204,158,${.14 + .46 * d})` : `rgba(120,86,30,${.08 + .3 * d})`;
      for (let i = 0; i < n * 2; i++) { const u = i / n, y = h * (.18 + d * .84) + Math.sin(u * T + r * .33) * 16 * (1 + d) + Math.sin(u * T * 3 - r * .5) * 6; x.beginPath(); x.arc(i * gap + (r % 2) * gap / 2, y, .9 + d * 1.1, 0, 7); x.fill(); }
    }
  });
}
addEventListener("resize", () => { clearTimeout(wwBg.t); wwBg.t = setTimeout(wwBg, 200); });
// The pictures aren't there yet on the very first run: the app's name shows instead of the game's logo until they are,
// and once the new data is in, they're asked for again
function wwPics(again) {
  const im = new Image(), root = document.documentElement;
  im.onload = () => { root.classList.add("ww-l"); wwPics.ok = true; if (again) { const cs = getComputedStyle(root); ["bg", "land", "line", "logo"].map(k => "--ww-" + k).concat(Array.from({ length: 11 }, (_, i) => "--c" + (i + 1))).forEach(k => { const m = cs.getPropertyValue(k).match(/official[^)"']+/); if (m) root.style.setProperty(k, `url(${m[0]}?2)`); }); } };
  im.src = "official/theme/logo.png" + (again ? "?2" : "");
}
wwBg(); wwPics();
