// ================================================================== Share card: one banner's pulls, or a single one, as a picture
// Everything down to "This app's part" is shared: the Gacha Hub's trackers use a copy of it (its tools/make-css.js copies it), so it
// only uses what both have: $, esc, fmt, dropdown, modalOpen and modalClose. An app sets SHARE.get(who), which gives
// a banner's card, and SHARE.one(row), which gives a single pull's.
const SHARE = { get: null, one: null, row: null, say: () => { }, name: { get: () => "", set: () => { } }, C: null, pick: "", seq: 0, best: "" };
const SC_ST = "\u2605", SC_W = 1600, SC_H = 900, SC_SURE = "#6fb7ea";   // SC_SURE: a guaranteed one
// bg: the background from the top left to the bottom right. line: thin lines and labels. main: the 5-stars. deco: what's drawn behind it all
const SC_LOOK = {
  wuwa: { bg: ["#0b0e15", "#141722", "#241c12"], line: "#d3b577", main: "#f2cb6c", glow: "rgba(224,176,92,.30)", glow2: "rgba(70,110,150,.22)", r: 4, star: "\u2726", deco: scWaves },
  sp: { bg: ["#080a18", "#12142c", "#23213f"], line: "#ecd59c", main: "#f3cc62", glow: "rgba(236,213,156,.26)", glow2: "rgba(74,92,190,.30)", r: 5, star: SC_ST, deco: scNight },
  zzz: { bg: ["#0b0b0b", "#121212", "#1b1b1b"], line: "#dbff00", main: "#ffb02e", glow: "rgba(219,255,0,.14)", glow2: "rgba(255,255,255,.05)", r: 16, star: "S", deco: scStreet }
};
// the line for a banner whose luck can't be worked out: the pities, or how many there are
const scPity = (L, n, rank, pulls) => L.length > 1 ? { big: "Best pity " + Math.min(...L), small: "Worst pity " + Math.max(...L) } : L.length ? { big: "Pity " + L[0], small: "On your only " + rank + " here" } : n ? { big: `${n} ${rank} in ${fmt(pulls)} pulls`, small: "The history doesn't say at which pity" } : { big: "No " + rank + " yet", small: fmt(pulls) + (pulls === 1 ? " pull" : " pulls") + " so far" };
function scBox(x, X, Y, w, h, r) { x.beginPath(); x.moveTo(X + r, Y); x.arcTo(X + w, Y, X + w, Y + h, r); x.arcTo(X + w, Y + h, X, Y + h, r); x.arcTo(X, Y + h, X, Y, r); x.arcTo(X, Y, X + w, Y, r); x.closePath(); }
function scWaves(x, L) {   // sound waves, like the app's own background
  for (let k = 0; k < 26; k++) {
    x.beginPath(); for (let i = 0; i <= SC_W; i += 10) { const u = i / SC_W * Math.PI * 2, y = 170 + Math.sin(u + k * .06) * 110 + Math.sin(u * 2 + 1) * 26 + k * (11 + 7 * Math.sin(u + 2)); i ? x.lineTo(i, y) : x.moveTo(i, y); }
    x.strokeStyle = `rgba(211,190,150,${.03 + .09 * Math.sin(k / 26 * Math.PI)})`; x.lineWidth = 1; x.stroke();
  }
  for (let r = 0; r < 12; r++) for (let i = 0; i < 90; i++) { const u = i / 90; x.fillStyle = `rgba(226,204,158,${.05 + .20 * r / 12})`; x.beginPath(); x.arc(i * SC_W / 90 + (r % 2) * 9, 740 + r * 15 + Math.sin(u * 6.28 + r * .33) * 14, .8 + r * .09, 0, 7); x.fill(); }
}
function scNight(x, L) {   // stars and a dial of thin gold rings
  let s = 7; const rnd = () => (s = s * 16807 % 2147483647) / 2147483647;
  for (let i = 0; i < 150; i++) { x.fillStyle = `rgba(244,232,200,${.12 + rnd() * .5})`; x.beginPath(); x.arc(rnd() * SC_W, rnd() * SC_H * .8, .6 + rnd() * 1.5, 0, 7); x.fill(); }
  x.lineWidth = 1; [250, 262, 330, 420, 428, 520].forEach((r, i) => { x.strokeStyle = `rgba(236,213,156,${i % 2 ? .10 : .18})`; x.beginPath(); x.arc(1250, 430, r, 0, 7); x.stroke(); });
  for (let i = 0; i < 72; i++) { const a = i / 72 * Math.PI * 2, r = i % 6 ? 338 : 350; x.strokeStyle = "rgba(236,213,156,.2)"; x.beginPath(); x.moveTo(1250 + Math.cos(a) * 330, 430 + Math.sin(a) * 330); x.lineTo(1250 + Math.cos(a) * r, 430 + Math.sin(a) * r); x.stroke(); }
}
function scStreet(x, L) {   // a pin-striped wedge, a lime slash and a screen of dots
  x.save(); x.beginPath(); x.moveTo(1190, 0); x.lineTo(1600, 0); x.lineTo(1600, 900); x.lineTo(1010, 900); x.closePath(); x.clip(); x.fillStyle = "#191919"; x.fillRect(800, 0, 800, 900); x.strokeStyle = "#232323"; x.lineWidth = 3; for (let i = -900; i < 1700; i += 9) { x.beginPath(); x.moveTo(800 + i, 900); x.lineTo(800 + i + 520, 0); x.stroke(); }
  for (let r = 0; r < 26; r++) for (let c = 0; c < 44; c++) { x.fillStyle = "rgba(219,255,0,.16)"; x.beginPath(); x.arc(900 + c * 16 + (r % 2) * 8, 890 - r * 14, 5 * (1 - r / 26), 0, 7); x.fill(); } x.restore();
  x.fillStyle = L.line; x.beginPath(); x.moveTo(1184, 0); x.lineTo(1196, 0); x.lineTo(1016, 900); x.lineTo(1004, 900); x.closePath(); x.fill();
}
// which sides a picture was cut off at (left, right, top, bottom), so they can fade out instead of ending in a straight line
function scCut(im) {
  try {
    const n = 64, c = document.createElement("canvas"), q = c.getContext("2d"); c.width = c.height = n; q.drawImage(im, 0, 0, n, n); const d = q.getImageData(0, 0, n, n).data, on = f => { let k = 0; for (let i = 0; i < n; i++) if (d[f(i) * 4 + 3] > 120) k++; return k > n * .08; };
    const s = [on(i => i * n), on(i => i * n + n - 1), on(i => i), on(i => (n - 1) * n + i)]; return s.filter(Boolean).length > 2 ? [] : s;   // on nearly every side: a round picture that fills its square, not a cut one
  } catch (e) { return []; }
}
// what both cards start with: the background, who's on it and the game's name. It gives back the tools the rest is drawn with
function scStart(cv, C) {
  const x = cv.getContext("2d"), L = SC_LOOK[C.look], H = C.head, F = C.body, wh = a => `rgba(255,255,255,${a})`, P = 64, f = (w, s, fam) => { x.font = `${w} ${s}px ${fam || F}`; };
  const cut = (s, w) => { s = String(s); if (x.measureText(s).width <= w) return s; while (s.length > 1 && x.measureText(s + "\u2026").width > w) s = s.slice(0, -1); return s.trimEnd() + "\u2026"; };
  const fit = (s, w, max, min, wt, fam) => { let z = max; do f(wt, z, fam); while (x.measureText(s).width > w && (z -= 2) >= min); return cut(s, w); }, sp = v => { x.letterSpacing = v + "px"; };
  cv.width = SC_W; cv.height = SC_H; x.textBaseline = "alphabetic"; x.textAlign = "left";
  const g = x.createLinearGradient(0, 0, SC_W, SC_H); L.bg.forEach((c, i) => g.addColorStop(i / 2, c)); x.fillStyle = g; x.fillRect(0, 0, SC_W, SC_H);
  const glow = (X, Y, r, c) => { const q = x.createRadialGradient(X, Y, 0, X, Y, r); q.addColorStop(0, c); q.addColorStop(1, "rgba(0,0,0,0)"); x.fillStyle = q; x.fillRect(0, 0, SC_W, SC_H); };
  glow(1280, 380, 620, L.glow); glow(100, 860, 640, L.glow2); L.deco(x, L);
  // the picture on the right, faded into the background at its left and bottom. A single pull's fills the whole side
  const h = C.hero, one = !!C.one; if (h && h.img) {
    const a = document.createElement("canvas"), q = a.getContext("2d"), W = one ? 860 : 680, HH = one ? SC_H : 820, box = one ? 560 : 460, im = h.img;
    const k = h.item ? Math.min(box / im.width, box / im.height) : one ? Math.max((h.wide ? 0 : 720) / im.width, (h.wide ? 900 : 860) / im.height) : Math.max((h.wide ? 860 : h.solid ? 680 : 560) / im.width, (h.wide ? 0 : 800) / im.height), iw = im.width * k, ih = im.height * k;
    a.width = W; a.height = HH; q.imageSmoothingQuality = "high"; q.drawImage(im, (W - iw) / 2, h.item ? (one ? (HH - ih) / 2 : 140) : h.wide ? (one ? 0 : 300 - ih * h.face) : Math.min(0, (one ? 300 : 250) - ih * h.face), iw, ih); q.globalCompositeOperation = "destination-in";
    const fade = (x0, y0, x1, y1, o0, o1) => { const m = q.createLinearGradient(x0, y0, x1, y1); m.addColorStop(0, `rgba(0,0,0,${o0})`); m.addColorStop(1, `rgba(0,0,0,${o1})`); q.fillStyle = m; q.fillRect(0, 0, W, HH); };
    if (h.item) { const l = (W - iw) / 2, t = one ? (HH - ih) / 2 : 140, c = scCut(im), e = box * .2; if (c[0]) fade(l, 0, l + e, 0, 0, 1); if (c[1]) fade(l + iw, 0, l + iw - e, 0, 0, 1); if (c[2]) fade(0, t, 0, t + e, 0, 1); if (c[3]) fade(0, t + ih, 0, t + ih - e, 0, 1); }
    else { const l = Math.max(0, (W - iw) / 2), e = one && h.wide ? 420 : h.solid ? 190 : h.wide ? 230 : 60; fade(l, 0, l + e, 0, 0, 1); if (!one || l) fade(W - l, 0, W - l - e, 0, 0, 1); if (one && !h.wide) fade(20, 0, 190, 0, 0, 1); if (one) fade(0, HH - 260, 0, HH, 1, h.wide ? .35 : 0); else fade(0, HH - 330, 0, HH - 20, 1, 0); }
    x.drawImage(a, SC_W - W - (one ? 0 : 10), 0);
  }
  // the game
  let X = P; if (C.icon) { x.save(); scBox(x, P, 52, 44, 44, 10); x.clip(); x.drawImage(C.icon, P, 52, 44, 44); x.restore(); X += 60; }
  f(700, 21); sp(3); x.fillStyle = L.line; x.fillText(C.game.toUpperCase(), X, 82); sp(0);
  const tile = (X, Y, w, h) => { scBox(x, X, Y, w, h, L.r); x.fillStyle = "rgba(10,11,18,.5)"; x.fill(); x.fillStyle = wh(.045); x.fill(); x.strokeStyle = wh(.11); x.lineWidth = 1; x.stroke(); };
  return { x, L, H, P, wh, f, cut, fit, sp, tile };
}
// the frame, and the last line
function scEnd({ x, L, P, wh, f }, C) {
  x.strokeStyle = L.line; x.globalAlpha = .55; x.lineWidth = 2; const o = 22, z = 38; [[o, o, 1, 1], [SC_W - o, o, -1, 1], [o, SC_H - o, 1, -1], [SC_W - o, SC_H - o, -1, -1]].forEach(([X, Y, a, b]) => { x.beginPath(); x.moveTo(X, Y + z * b); x.lineTo(X, Y); x.lineTo(X + z * a, Y); x.stroke(); }); x.globalAlpha = 1;
  x.shadowColor = "rgba(6,6,14,.9)"; x.shadowBlur = C.one ? 12 : 0; f(700, 19); x.fillStyle = wh(C.one ? .85 : .7); x.textAlign = "right"; x.fillText(C.app, SC_W - P, SC_H - 52); const aw = x.measureText(C.app).width; if (C.date) { f(500, 19); x.fillStyle = wh(.5); x.fillText(C.date + "  \u00b7  ", SC_W - P - aw, SC_H - 52); } x.textAlign = "left"; x.shadowBlur = 0; x.shadowColor = "transparent";
}
// a banner. five: { n, img, crop: [x%, y%] | null, pity, tier: "good" | "mid" | "bad", st: "won" | "lost" | "guar" | "" }, newest first
function scDraw(cv, C) {
  if (C.one) return scDrawOne(cv, C);
  const K0 = scStart(cv, C), { x, L, H, P, wh, f, cut, fit, sp, tile } = K0, LW = 900, h = C.hero;
  // the banner and whose pulls they are
  x.fillStyle = "#fff"; x.fillText(fit(C.title, LW, 60, 38, 700, H), P - 2, 170);
  if (C.name) { f(500, 25); x.fillStyle = wh(.62); x.fillText("Pulls by ", P, 214); const w = x.measureText("Pulls by ").width; f(700, 25); x.fillStyle = "#fff"; x.fillText(cut(C.name, LW - w), P + w, 214); }
  // four numbers
  const top = C.name ? 250 : 220;
  C.stats.forEach(([v, l, c], i) => { const w = (LW - 48) / 4, X = P + i * (w + 16); tile(X, top, w, 122); x.fillStyle = c ? L.main : "#fff"; x.fillText(fit(v, w - 40, 50, 28, 700, H), X + 20, top + 64); f(600, 19); x.fillStyle = wh(.66); x.fillText(cut(l, w - 34), X + 20, top + 98); });
  // luck
  const ly = top + 138, K = C.luck; tile(P, ly, LW, 124);
  if (K && K.pct != null) {
    const v = Math.round(K.pct * 100), bx = P + 440, bw = LW - 470, by = ly + 50, b = x.createLinearGradient(bx, 0, bx + bw, 0); [["#c8503c", 0], ["#c79a1c", .5], ["#3fae6a", 1]].forEach(([c, o]) => b.addColorStop(o, c));
    x.fillStyle = "#fff"; x.fillText(fit(`Luckier than ${v}%`, 390, 38, 26, 700, H), P + 20, ly + 56); f(500, 19); x.fillStyle = wh(.66); x.fillText(cut(`of players after ${C.pulls}`, 400), P + 20, ly + 92);
    scBox(x, bx, by, bw, 12, 6); x.fillStyle = b; x.fill(); const mx = bx + 12 + (bw - 24) * K.pct; x.beginPath(); x.arc(mx, by + 6, 14, 0, 7); x.fillStyle = "#0c0d14"; x.fill(); x.beginPath(); x.arc(mx, by + 6, 10, 0, 7); x.fillStyle = "#fff"; x.fill();
    f(600, 17); x.fillStyle = wh(.6); x.fillText("Cursed", bx, by + 42); x.textAlign = "center"; x.fillText("Average", bx + bw / 2, by + 42); x.textAlign = "right"; x.fillText("Blessed", bx + bw, by + 42); x.textAlign = "left";
  } else { x.fillStyle = "#fff"; x.fillText(fit(K ? K.big : "", LW - 40, 38, 26, 700, H), P + 20, ly + 56); f(500, 19); x.fillStyle = wh(.66); x.fillText(cut(K ? K.small : "", LW - 40), P + 20, ly + 92); }
  // every 5-star, newest first: as big as they fit
  const N = C.five.length, S = [[148, 5, 1], [112, 7, 1], [78, 9, 2], [54, 13, 3]].find(s => N <= s[1] * s[2]) || [54, 13, 3], max = S[1] * S[2], A = C.five.slice(0, max), hy = ly + 172, gap = (LW - S[0]) / (S[1] - 1), rowH = S[0] + (S[2] === 3 ? 20 : 26), wonLost = A.some(r => r.st === "won") || A.some(r => r.st === "lost");
  f(700, 23, H); x.fillStyle = "#fff"; x.fillText(!N ? (C.luck && C.luck.pct != null ? `No ${C.rank} yet` : "") : N > max ? `Latest ${max} of ${N} ${C.rank}s` : `${C.rank} pulls`, P, hy);
  if (wonLost) { f(600, 17); let R = P + LW; [["Guaranteed", SC_SURE, "guar"], ["Lost " + C.half, wh(.38), "lost"], ["Won " + C.half, L.main, "won"]].filter(l => A.some(r => r.st === l[2])).forEach(([t, c]) => { const w = x.measureText(t).width; x.fillStyle = wh(.66); x.fillText(t, R - w, hy - 1); x.beginPath(); x.arc(R - w - 15, hy - 7, 6, 0, 7); x.lineWidth = 3; x.strokeStyle = c; x.stroke(); R -= w + 46; }); }
  A.forEach((r, i) => {
    const s = S[0], X = P + i % S[1] * gap, Y = hy + 20 + Math.floor(i / S[1]) * rowH, cx = X + s / 2, cy = Y + s / 2;
    x.save(); x.beginPath(); x.arc(cx, cy, s / 2, 0, 7); x.fillStyle = "#262838"; x.fill(); x.clip(); x.imageSmoothingQuality = "high";
    if (r.img && r.crop) { const d = r.img.width / 4; x.drawImage(r.img, r.img.width * r.crop[0] / 100 - d / 2, r.img.height * r.crop[1] / 100 - d / 2, d, d, X, Y, s, s); }
    else if (r.img) { const k = (r.item ? Math.min : Math.max)(s / r.img.width, s / r.img.height) * (r.item ? .86 : 1), w = r.img.width * k, h = r.img.height * k; x.drawImage(r.img, cx - w / 2, r.item ? cy - h / 2 : Y, w, h); }
    else { f(700, s * .36, H); x.fillStyle = wh(.75); x.textAlign = "center"; x.fillText(r.n.replace(/^The /, "").slice(0, 1), cx, cy + s * .13); x.textAlign = "left"; }
    x.restore(); if (s > 100) { f(600, 18); x.fillStyle = wh(.82); x.textAlign = "center"; x.fillText(cut(r.n, gap - 14), Math.max(cx, P + x.measureText(cut(r.n, gap - 14)).width / 2), Y + s + 34); x.textAlign = "left"; }
    x.lineWidth = s > 60 ? 4 : 3; x.strokeStyle = r.st === "lost" ? "#8b8d99" : r.st === "guar" ? SC_SURE : L.main; x.beginPath(); x.arc(cx, cy, s / 2 - 1, 0, 7); x.stroke();
    if (r.pity == null) return; const t = String(r.pity), z = s > 90 ? 21 : s > 60 ? 18 : 15; f(700, z); const w = x.measureText(t).width + z * .9, bh = z * 1.45, bx = X + s - w + 6, by = Y + s - bh + 7;
    scBox(x, bx, by, w, bh, bh / 2); x.fillStyle = r.tier === "good" ? "#2f8f56" : r.tier === "mid" ? "#96700c" : "#b8402f"; x.fill(); x.lineWidth = 2; x.strokeStyle = "#0c0d14"; x.stroke(); x.fillStyle = "#fff"; x.fillText(t, bx + z * .45, by + bh / 2 + z * .36);
  });
  // who is on it
  if (h) { x.textAlign = "right"; x.shadowColor = "rgba(6,6,14,.9)"; x.shadowBlur = 16; const R = SC_W - P; f(700, 18); sp(2); x.fillStyle = L.line; x.fillText(h.label.toUpperCase(), R, 690); sp(0); x.fillStyle = "#fff"; x.fillText(fit(h.n, 480, 48, 26, 700, H), R, 742); f(500, 22); x.fillStyle = wh(.78); x.fillText(h.sub, R, 778); x.shadowBlur = 0; x.shadowColor = "transparent"; x.textAlign = "left"; }
  // nobody yet: how far the next one is
  else if (C.wait) {
    const [a, m] = C.wait, X = 1310, Y = 410, r = 150, s = -Math.PI / 2; x.lineCap = "round"; x.lineWidth = 14; x.strokeStyle = wh(.1); x.beginPath(); x.arc(X, Y, r, 0, 7); x.stroke();
    if (a) { x.strokeStyle = L.main; x.beginPath(); x.arc(X, Y, r, s, s + Math.PI * 2 * Math.min(1, a / m)); x.stroke(); } x.lineCap = "butt"; x.textAlign = "center"; x.fillStyle = "#fff"; f(700, 84, H); x.fillText(String(a), X, Y + 22); f(600, 22); x.fillStyle = wh(.66); x.fillText("of " + m, X, Y + 60);
    f(700, 34, H); x.fillStyle = "#fff"; x.fillText("Next " + C.rank, X, Y + r + 74); f(500, 21); x.fillStyle = wh(.7); x.fillText(C.wait[2], X, Y + r + 108); x.textAlign = "left";
  }
  scEnd(K0, C);
}
// a single pull. one: { n, q: 5 | 4, rank: how its rank is written, tag: "Won 50/50" and so on, st, pity, cap, half: the pull by which half of them have come,
//   soon: the share of pulls of this kind that took longer (0 to 1), of: what those are called, big, side: [line, line] instead of the pity when there's none, facts: [[value, label]] }
function scDrawOne(cv, C) {
  const K0 = scStart(cv, C), { x, L, H, P, wh, f, fit, cut, tile } = K0, O = C.one, LW = 740, main = O.q === 5 ? L.main : "#c9a6ff";
  x.shadowColor = "rgba(6,6,14,.75)"; x.shadowBlur = 14; x.fillStyle = "#fff"; x.fillText(fit(O.n, LW, 92, 46, 700, H), P - 3, 194); x.shadowBlur = 0;
  f(700, 25); x.fillStyle = main; x.fillText(O.rank, P, 254); let X = P + x.measureText(O.rank).width + 22;
  if (O.tag) { f(700, 20); const w = x.measureText(O.tag).width + 34, won = O.st === "won"; scBox(x, X, 226, w, 38, Math.min(19, L.r * 2.4)); if (won) { x.fillStyle = main; x.fill(); } else { x.fillStyle = "rgba(10,11,18,.5)"; x.fill(); x.lineWidth = 2; x.strokeStyle = O.st === "guar" ? SC_SURE : wh(.4); x.stroke(); } x.fillStyle = won ? "#14110a" : O.st === "guar" ? "#a9d8f7" : wh(.85); x.fillText(O.tag, X + 17, 252); }
  // the number it's all about
  const num = O.pity != null, big = num ? String(O.pity) : O.big; x.fillStyle = main; x.fillText(fit(big, 430, 230, 110, 700, H), P - 6, 484); X = P + x.measureText(big).width + 24;
  const side = num ? [["Pity", 700, 44, "#fff", H], ["of " + O.cap, 500, 25, wh(.66)]] : [[O.side[0], 700, 44, "#fff", H], [O.side[1], 500, 25, wh(.66)]];
  if (num && O.soon != null) { const v = Math.round(O.soon * 100), up = v >= 50; side.push([`${up ? "Sooner" : "Later"} than ${Math.min(99, up ? v : 100 - v)}%`, 700, 27, v >= 60 ? "#86dba6" : v > 40 ? "#f0cd74" : "#f5a393"], ["of " + O.of, 500, 21, wh(.66)]); }
  let Y = side.length > 2 ? 352 : 420; side.forEach(([t, w, z, c, fam], i) => { f(w, z, fam); x.fillStyle = c; x.fillText(cut(t, P + LW - X), X, Y); Y += [38, 46, 30, 0][i]; });
  // where it is between the first pull and the guarantee
  let top = 552; if (num) {
    const at = n => P + 8 + (LW - 16) * (O.cap > 1 ? (n - 1) / (O.cap - 1) : 1), by = 544, px = at(Math.min(O.pity, O.cap));
    scBox(x, P, by, LW, 16, 8); x.fillStyle = wh(.13); x.fill(); const g = x.createLinearGradient(P, 0, P + LW, 0); g.addColorStop(0, main); g.addColorStop(1, main); x.fillStyle = g; scBox(x, P, by, Math.max(16, px - P + 8), 16, 8); x.fill();
    f(600, 19); x.fillStyle = wh(.6); x.fillText("1", P + 3, by + 48); x.textAlign = "right"; x.fillText(String(O.cap), P + LW - 3, by + 48); x.textAlign = "center";
    if (O.half) { const ax = at(O.half); x.fillStyle = "#fff"; scBox(x, ax - 2, by - 8, 4, 32, 2); x.fill(); x.fillStyle = wh(.8); x.fillText("Half come by " + O.half, Math.min(P + LW - 125, ax), by + 48); } x.textAlign = "left";
    x.beginPath(); x.arc(px, by + 8, 17, 0, 7); x.fillStyle = "#0c0d14"; x.fill(); x.beginPath(); x.arc(px, by + 8, 12, 0, 7); x.fillStyle = "#fff"; x.fill(); top = 634;
  }
  O.facts.forEach(([v, l], i) => { const n = O.facts.length, a = n > 3 ? 38 : 0, s = (LW - 16 * (n - 1) - a) / n, w = s + (i ? 0 : a), X = P + i * (s + 16) + (i ? a : 0); tile(X, top, w, 116); x.fillStyle = "#fff"; x.fillText(fit(v, w - 34, 40, 22, 700, H), X + 18, top + 58); f(600, 19); x.fillStyle = wh(.66); x.fillText(cut(l, w - 28), X + 18, top + 92); });
  // whose it is, and from which banner
  if (C.name) { f(500, 27); x.fillStyle = wh(.66); x.fillText("Pulled by ", P, 808); const w = x.measureText("Pulled by ").width; f(700, 27); x.fillStyle = "#fff"; x.fillText(cut(C.name, LW - w), P + w, 808); }
  f(500, 23); x.fillStyle = wh(.66); x.fillText(cut(C.title, LW), P, C.name ? 843 : 838); scEnd(K0, C);
}
// the share of 5-stars that took more pulls than k (the same number counts half). rate(k): the chance on the k-th pull since the last one
function scSoon(rate, cap, k) { let left = 1, at = 0; for (let i = 1; i <= Math.min(k, cap); i++) { at = left * (i >= cap ? 1 : Math.min(1, rate(i))); left -= at; } return left + at / 2; }
const scHalf = (rate, cap) => { let left = 1, k = 0; while (left > .5) { k++; left *= k >= cap ? 0 : 1 - Math.min(1, rate(k)); } return k; };
// how many of this one there were by then, over every banner: "1st", "2nd"...
const scNth = (rows, r) => { const n = rows.filter(y => y.n === r.n && String(y.k)[0] === String(r.k)[0] && (y.t < r.t || y.t === r.t && y.pool === r.pool && y.no <= r.no)).length || 1, e = n % 100 > 10 && n % 100 < 14 ? "th" : ["th", "st", "nd", "rd"][n % 10] || "th"; return n + e; };
const scDay = t => { const d = new Date(String(t).slice(0, 10) + "T12:00"); return isNaN(d) ? String(t) : d.getDate() + " " + d.toLocaleDateString("en-US", { month: "short" }) + " " + d.getFullYear(); };

// who can be on it: everyone from this banner, the luckiest first (a lost one only when there's nothing else). five: newest first
function scOrder(five) { const by = {}; five.forEach(r => { const o = by[r.n]; if (!o || scRank(r) < scRank(o)) by[r.n] = r; }); return Object.values(by).sort((a, b) => scRank(a) - scRank(b)); }
const scRank = r => (r.item === 2 ? 5000 : 0) + (r.st === "lost" ? 1000 : 0) + (r.pity == null ? 500 : r.pity);
const scPeople = five => scOrder(five).map(r => ({ v: r.n, l: r.n }));
function scHero(five, pick, rank, tags) {   // which row, and the words under the picture
  const r = scOrder(five).find(x => x.n === pick); if (!r) return null; const P = five.filter(x => x.pity != null && x.st !== "lost").map(x => x.pity);
  return { r, n: r.n, label: r.pity != null && r.st !== "lost" && five.length > 1 && r.pity === Math.min(...P) ? "Luckiest pull" : rank + " pull", sub: [r.pity != null && "Pity " + r.pity, tags[r.st]].filter(Boolean).join("  \u00b7  ") };
}

// ---------- its window
async function scPaint() {
  const n = ++SHARE.seq, C = await (SHARE.row ? SHARE.one(SHARE.row) : SHARE.get(SHARE.pick)); if (n !== SHARE.seq || !C) return; await Promise.all([700, 500].flatMap(w => [C.head, C.body].map(fm => document.fonts.load(`${w} 30px ${fm}`).catch(() => { })))); if (n !== SHARE.seq) return;
  C.name = $("scName").value.trim(); SHARE.C = C; scDraw($("scCv"), C); $("scCv").setAttribute("aria-label", C.one ? [C.one.n, C.one.pity != null && "pity " + C.one.pity, C.one.tag, ...C.one.facts.map(s => s[1] + " " + s[0])].filter(Boolean).join(", ") : `${C.title}: ${C.stats.map(s => s[1] + " " + s[0]).join(", ")}`);
  $("scNote").textContent = C.note || ""; $("scBox").classList.add("ready");
}
const scBlob = () => new Promise((ok, no) => { try { $("scCv").toBlob(b => b ? ok(b) : no(new Error("empty")), "image/png"); } catch (e) { no(e); } });
const scIcon = d => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const SC_SHARE = scIcon('<circle cx="18" cy="5" r="2.6"/><circle cx="6" cy="12" r="2.6"/><circle cx="18" cy="19" r="2.6"/><path d="m8.4 10.7 7.2-4.3M8.4 13.3l7.2 4.3"/>');
// people: [{ v, l }] for "Who's on it"; the first one is chosen. row: a single pull, instead of the whole banner
function shareOpen(sub, people, row) {
  SHARE.row = row || null; $("scHead").textContent = row ? "Share this pull" : "Share your pulls"; $("scBox").classList.toggle("one", !!row);
  $("scSub").textContent = sub; $("scName").value = SHARE.name.get(); SHARE.pick = people.length ? people[0].v : ""; $("scWhoF").hidden = people.length < 2; $("scBox").classList.remove("ready"); $("scNote").textContent = "";
  $("scWho").className = "dd"; if (people.length > 1) dropdown($("scWho"), people, SHARE.pick, v => { SHARE.pick = v; scPaint(); }, { label: "Who's on it" });
  modalOpen("scModal"); $("scCopy").focus({ preventScroll: true }); return scPaint();
}
function shareInit() {
  $("scModal").innerHTML = `<div class="modal-box sc-win" id="scBox" role="dialog" aria-modal="true" aria-labelledby="scHead"><div class="modal-head"><div class="sc-t"><h2 id="scHead">Share your pulls</h2><small id="scSub"></small></div><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
    <div class="modal-body"><div class="sc-f"><label class="field"><span>Name on the card</span><input class="inp" id="scName" type="text" maxlength="28" autocomplete="off" spellcheck="false" placeholder="No name"></label><div class="field" id="scWhoF"><span>Who's on it</span><div class="dd" id="scWho"></div></div></div>
    <div class="sc-pic"><canvas id="scCv" width="${SC_W}" height="${SC_H}" role="img"></canvas></div>
    <div class="sc-b"><span class="sc-n" id="scNote" role="status"></span><button class="btn-sm" type="button" id="scCopy">${scIcon('<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1"/>')}Copy picture</button><button class="btn-pri" type="button" id="scSave">${scIcon('<path d="M12 3v12"/><path d="m7 10 5 5 5-5"/><path d="M5 21h14"/>')}Save picture</button></div></div></div>`;
  let t = 0; $("scName").oninput = () => { SHARE.name.set($("scName").value.trim()); clearTimeout(t); t = setTimeout(() => { if (SHARE.C) { SHARE.C.name = $("scName").value.trim(); scDraw($("scCv"), SHARE.C); } }, 60); };
  $("scCopy").onclick = async () => { try { await navigator.clipboard.write([new ClipboardItem({ "image/png": scBlob() })]); SHARE.say("Picture copied. Paste it anywhere.", true); } catch (e) { SHARE.say("Your browser didn't allow copying. Save the picture instead.", false); } };
  $("scSave").onclick = async () => { try { const b = await scBlob(), a = document.createElement("a"), C = SHARE.C; a.href = URL.createObjectURL(b); a.download = `${C.game} - ${C.one ? C.one.n : C.title}.png`.replace(/[^\w .&'-]+/g, ""); document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 5000); SHARE.say("Picture saved to your downloads", true); } catch (e) { SHARE.say("Your browser didn't allow saving the picture.", false); } };
}

// ================================================================== This app's part
SHARE.say = (msg, ok) => { const s = $("status"); clearTimeout(toastTimer); s.className = "status " + (ok ? "ok" : "err"); $("statusMsg").textContent = msg; stTimed(s, lastStatus, 5000); };
SHARE.name = { get: () => { const v = store.get("wuwa.shareName"); return v != null ? v : (profCur() || {}).name || ""; }, set: v => store.set("wuwa.shareName", v) };
const scFive = p => [...p.fives].reverse().map(r => ({ n: r.n, item: r.w || !resPic(r.n) || [2, 4].includes(p.type) ? 1 : 0, pity: p.type === 7 ? null : r.pity, tier: r.pity == null ? "" : { good: "good", mid: "mid", bad: "bad" }[tier(r.pity, 5)], st: r.status || "" }));
const SC_MISS = "Some pictures aren't ready yet. Run the app once more to get them.", scPic = async s => { const r = await cardImage(s); return r.safe ? r.img : null; };
// the big picture: splash art for 5-star resonators, else their portrait or the weapon
const scArt = async (n, item) => { const sp = !item && artsOf(n).sp, img = sp ? await scPic(sp) : null; return img ? { img, item: 0, wide: img.width > img.height, face: (SP_FACE[nameKey(n)] || 38) / 100 } : { img: await scPic(ART[n]) || await scPic(ICONS[n] || resPic(n)), item, face: .16 }; };
SHARE.get = async pick => {
  const p = cur(); if (!p) return null; const five = scFive(p), lp = poolLuck(p), free = FREE_POOLS.includes(p.type), pity = pk(p.fives).map(f => f.pity), f50 = p.type === FEATURED_RES, R5 = "5\u2726", h = scHero(five, pick, R5, { won: "Won 50/50", lost: "Lost 50/50", guar: "Guaranteed" });
  const pic = scPic; let off = false;
  await Promise.all(five.slice(0, 39).map(async r => { const s = r.item ? ICONS[r.n] || ART[r.n] : ICONS[r.n] || resPic(r.n); r.img = await pic(s); if (s && !r.img) off = true; }));
  if (h) { Object.assign(h, await scArt(h.n, h.r.item)); if (ART[h.n] && !h.img) off = true; }
  return { look: "wuwa", game: "Wuthering Waves", app: "WuWa Companion", icon: await loadImage(WW_LOGO), title: p.name, rank: R5, head: getComputedStyle($("ovTitle")).fontFamily, body: CARD_FONT, half: "50/50", five, hero: h, pulls: fmt(p.total) + (p.total === 1 ? " pull" : " pulls"),
    stats: [[fmt(p.total), p.total === 1 ? "Pull" : "Pulls"], [String(p.fives.length), R5 + " pulled", 1], free ? ["Free", "Your pick"] : [p.avg == null ? "-" : p.avg.toFixed(1), f50 ? "Avg featured pity" : "Avg " + R5 + " pity"], f50 ? [p.won + p.lost ? `${p.won} of ${p.won + p.lost}` : "-", "50/50s won"] : [fmt(p.fours.length), "4\u2726 pulled"]],
    luck: lp != null ? { pct: lp } : free ? { big: "A 5\u2726 of your choice", small: "Given back by the game" } : scPity(pity, five.length, R5, p.total),
    wait: poolDone(p) || free ? null : [p.p5, PITY_CAP[p.type] || 80, `Within ${fmt((PITY_CAP[p.type] || 80) - p.p5)} pulls`],
    date: new Date().toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" }), note: off ? SC_MISS : "" };
};
// a click on someone in Recent Convenes
SHARE.one = async r => {
  const five = r.q === 5, free = FREE_POOLS.includes(r.type), pity = free ? null : r.pity, cap = five ? PITY_CAP[r.type] || HARD5 : 10, item = /^Weapon/.test(r.k || "") || !resPic(r.n) ? 1 : 0, known = five && LUCK_POOLS.includes(r.type), h = { n: r.n, ...await scArt(r.n, item) }, no = "#" + fmt(r.no);
  return { look: "wuwa", game: "Wuthering Waves", app: "WuWa Companion", icon: await loadImage(WW_LOGO), title: r.pool, head: getComputedStyle($("ovTitle")).fontFamily, body: CARD_FONT, hero: h,
    one: { n: r.n, q: r.q, rank: "\u2726".repeat(r.q), tag: TAG[r.status] || "", st: r.status, pity, cap, half: known ? scHalf(rate5, cap) : 0, soon: known && pity != null ? scSoon(rate5, cap, pity) : null, of: "5\u2726 pulls",
      big: free ? "Free" : no, side: free ? ["Your pick", "Given back by the game"] : ["Pull", "Pity not known"],
      facts: [[scDay(r.t), "Pulled on"], pity != null && [no, "Banner pull"], [scNth(allRows, r), "Copy pulled"]].filter(Boolean) },
    note: h.img ? "" : SC_MISS };
};
shareInit();
$("scModal").addEventListener("click", e => { if (e.target === $("scModal") || e.target.closest("[data-close]")) modalClose("scModal"); });
$("ovShare").innerHTML = SC_SHARE + "Share"; $("ovShare").onclick = () => { const p = cur(); if (p) shareOpen(p.name, scPeople(scFive(p))); };
$("recent").addEventListener("click", e => { const c = e.target.closest(".cell"), p = cur(), r = c && p && p.rows[c.dataset.i]; if (r) shareOpen(r.n + " \u00b7 " + r.pool, [], r); });
