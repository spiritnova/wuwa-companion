// ================================================================== Echoes from screenshots: paste (Ctrl+V), drop or pick them, check what was read, save
// The picture never leaves this PC: the text reader (Tesseract.js, downloaded once and kept by the browser) runs on the page itself.
const EI_CAM = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 8.5h3l1.6-2.5h6.8L17 8.5h3a1 1 0 0 1 1 1V18a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9.5a1 1 0 0 1 1-1Z"/><circle cx="12" cy="13.2" r="3.4"/></svg>';
// list: the pictures waiting, each with where it goes (dest, key, slot). dest / key / slot: where the next picture goes.
const ei = { list: [], i: 0, dest: "bag", key: "", slot: 0, prog: 0, msg: "", big: false, auto: store.get("wuwa.eiAuto") === "1" };
function eiLoadOcr() {
  if (eiLoadOcr.p) return eiLoadOcr.p;
  eiLoadOcr.p = new Promise((res, rej) => {
    if (window.Tesseract) return res(window.Tesseract);
    const s = document.createElement("script");
    s.src = "https://cdn.jsdelivr.net/npm/tesseract.js@5/dist/tesseract.min.js"; s.async = true;
    s.onload = () => window.Tesseract ? res(window.Tesseract) : rej(new Error("reader missing"));
    s.onerror = () => rej(new Error("offline"));
    document.head.appendChild(s);
  }).then(T => T.createWorker("eng", 1, { logger: m => {
    if (!m || typeof m.progress !== "number") return;
    ei.prog = m.progress; ei.msg = /recogniz/i.test(m.status || "") ? "Reading the screenshot" : "Getting the text reader ready (only the first time)";
    const b = $("eiProg"); if (b) { b.style.width = Math.round(ei.prog * 100) + "%"; const t = $("eiProgT"); if (t) t.textContent = ei.msg; }
  } }));
  eiLoadOcr.p.catch(() => { eiLoadOcr.p = null; });
  return eiLoadOcr.p;
}
// bigger, grey, dark text on light: what the reader is best at
function eiPrep(url) {
  return new Promise((res, rej) => {
    const im = new Image();
    im.onload = () => {
      const sc = Math.max(1, Math.min(3, 1800 / im.naturalWidth)), w = Math.round(im.naturalWidth * sc), h = Math.round(im.naturalHeight * sc);
      const cv = document.createElement("canvas"); cv.width = w; cv.height = h;
      const cx = cv.getContext("2d"); cx.imageSmoothingQuality = "high"; cx.drawImage(im, 0, 0, w, h);
      const d = cx.getImageData(0, 0, w, h), p = d.data; let sum = 0;
      for (let i = 0; i < p.length; i += 4) { const l = .299 * p[i] + .587 * p[i + 1] + .114 * p[i + 2]; p[i] = l; sum += l; }
      const inv = sum / (p.length / 4) < 128;
      for (let i = 0; i < p.length; i += 4) { let l = p[i]; if (inv) l = 255 - l; l = Math.max(0, Math.min(255, (l - 128) * 1.5 + 128)); p[i] = p[i + 1] = p[i + 2] = l; }
      cx.putImageData(d, 0, 0); res(cv);
    };
    im.onerror = () => rej(new Error("not a picture"));
    im.src = url;
  });
}
// ---- turning the text into an echo
const eiNorm = s => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
function eiSim(a, b) {   // 0..1, how alike two names are (edit distance)
  if (!a || !b) return 0; if (a === b) return 1;
  const m = a.length, n = b.length, d = Array.from({ length: n + 1 }, (_, j) => j);
  for (let i = 1; i <= m; i++) { let pr = d[0]; d[0] = i; for (let j = 1; j <= n; j++) { const t = d[j]; d[j] = Math.min(d[j] + 1, d[j - 1] + 1, pr + (a[i - 1] === b[j - 1] ? 0 : 1)); pr = t; } }
  return 1 - d[n] / Math.max(m, n);
}
function eiBest(lines, names) {
  let best = null, sc = 0;
  names.forEach(n => {
    const k = eiNorm(n); if (k.length < 4) return;
    lines.forEach(l => {
      const t = eiNorm(l); if (t.length < 3) return;
      const s = t.includes(k) ? 1 : eiSim(t, k);
      if (s > sc || (s === sc && best && k.length > eiNorm(best).length)) { sc = s; best = n; }   // a tie goes to the longer name (Nightmare: X over X)
    });
  });
  return sc >= .72 ? { n: best, sure: sc >= .86 } : null;
}
function eiStatKey(label, pct) {
  const t = " " + String(label).toLowerCase().replace(/[^a-z]+/g, " ") + " ";
  if (/cr[il1]t/.test(t)) return /dm|dam/.test(t) ? "cd" : "cr";
  if (/energy|regen/.test(t)) return "er";
  if (/heal/.test(t)) return "heal";
  const el = ELEMENTS.find(e => t.includes(" " + e.toLowerCase())); if (el) return "el:" + el;
  if (/basic/.test(t)) return "basic";
  if (/heavy/.test(t)) return "heavy";
  if (/libera/.test(t)) return "lib";
  if (/skill/.test(t)) return "skill";
  if (/ atk |attack| at k /.test(t)) return pct ? "atkP" : "atkF";
  if (/ hp | h p /.test(t)) return pct ? "hpP" : "hpF";
  if (/ def /.test(t)) return pct ? "defP" : "defF";
  return "";
}
function eiParse(text) {
  const lines = String(text || "").split(/\n+/).map(l => l.trim().replace(/(^|[\s+])[lI|](?=\d)/g, "$11").replace(/(\d)[oO](?=[\d.%])/g, "$10").replace(/(\d)[,.](\d{3})(?!\d)/g, "$1$2").replace(/(\d),(?=\d%\s*$)/, "$1.")).filter(Boolean);
  const warn = new Set(), stats = [];
  let cost = 0, lv = 25;
  lines.forEach(l => {
    const c = /c[o0]st\D{0,3}([134])\b/i.exec(l); if (c && !cost) cost = +c[1];
    const v = /(?:^|\s)\+\s?(\d{1,2})\b/.exec(l); if (v && +v[1] <= 25 && !/%/.test(l)) lv = +v[1];
    const m = /^(.*?[a-z].*?)[\s:.]*([\d]{1,4}(?:[.,]\d{1,2})?)\s*(%?)\s*$/i.exec(l.replace(/[|]/g, " "));
    if (!m) return;
    const pct = !!m[3] || /[.,]/.test(m[2]), k = eiStatKey(m[1], pct);
    if (k) stats.push({ k, v: parseFloat(m[2].replace(",", ".")), pct });
  });
  const ec = eiBest(lines, echoList().map(x => x.n)), x = ec ? echoByName(ec.n) : null;
  // the fixed second main stat tells the cost when "COST" wasn't read
  // It's the flat ATK (cost 4 and 3) or flat HP (cost 1) whose size matches the echo's level: below +25 it's
  // smaller (ATK 36 on a +5 cost 3), so a fixed cut-off would take it for a substat.
  const at = c => fixVals(Object.assign(newEcho(c), { lv })).secV, fits = (v, e) => Math.abs(v - e) <= Math.max(2, e * .04);
  const secCosts = S => S.k === "hpF" ? [1] : S.k === "atkF" ? [4, 3] : [];
  let secAt = stats.findIndex((S, i) => i <= 2 && secCosts(S).some(c => (!cost || cost === c) && fits(S.v, at(c))));
  if (secAt < 0) secAt = stats.findIndex(S => (S.k === "atkF" && S.v > 60) || (S.k === "hpF" && S.v > 580));
  // the game always lists it second, right under the main stat
  if (secAt < 0 && stats.length >= 3 && secCosts(stats[1]).length && (!cost || secCosts(stats[1]).includes(cost))) secAt = 1;
  if (!cost && secAt >= 0) {
    const S = stats[secAt];
    cost = S.k === "hpF" ? 1 : Math.abs(at(4) - S.v) < Math.abs(at(3) - S.v) ? 4 : 3;
  }
  if (!cost && x) cost = x.c;
  if (!cost) { cost = 4; warn.add("cost"); }
  if (x && x.c !== cost) warn.add("echo");
  // main stat first, the fixed one second, then the substats (the game's order)
  let rest = stats.slice();
  if (secAt >= 0) rest.splice(secAt, 1);
  const okMain = k => MAINS[cost].some(([m]) => m === k);
  let main = "";
  const mi = rest.findIndex(s => okMain(s.k) && (secAt < 0 || stats.indexOf(s) < secAt));
  if (mi >= 0) { main = rest[mi].k; rest.splice(mi, 1); } else { main = MAINS[cost][0][0]; warn.add("main"); }
  const subs = [], seen = new Set();
  rest.forEach(s => {
    if (subs.length >= 5 || !ROLLS[s.k] || seen.has(s.k)) return;
    const R = ROLLS[s.k], near = R.reduce((a, b) => Math.abs(b - s.v) < Math.abs(a - s.v) ? b : a, R[0]);
    if (Math.abs(near - s.v) > (hcPct(s.k) ? .35 : 6)) warn.add("sv" + subs.length);
    seen.add(s.k); subs.push({ k: s.k, v: String(near) });
  });
  const want = Math.floor(lv / 5);
  for (let j = subs.length; j < 5; j++) { subs.push({ k: "", v: "" }); if (j < want) warn.add("sk" + j); }
  const st = eiBest(lines, SONATAS.map(s => s[0]));
  let set = st ? st.n : "";
  if (x && !set && x.s.length === 1) set = x.s[0];
  else if (x && set && !x.s.includes(set) && !st.sure) warn.add("set");
  if (!set) warn.add("set");
  if (!x) warn.add("echo"); else if (ec && !ec.sure) warn.add("echo");
  const q = fixVals(Object.assign(newEcho(cost), { lv, main, subs, set, echo: x ? x.n : "" }));
  return { q, warn, found: stats.length };
}
// ---- the window
function eiOpen(files, from) {
  const m = $("eiModal"), fresh = m.hidden;
  if (fresh && from === "build" && bld.key) { ei.dest = "build"; ei.key = bld.key; ei.slot = bld.slot || 0; }
  else if (fresh && from === "bag") ei.dest = "bag";
  if (files && files.length) eiAdd(files);
  if (m.hidden) { m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll"); }
  eiRender();
}
function eiClose() {
  const m = $("eiModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  ei.list.forEach(x => URL.revokeObjectURL(x.url)); ei.list = []; ei.i = 0; ei.big = false;
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
// where the next picture goes: the Bag, or the build's next slot nobody in the queue has taken yet
function eiTarget() {
  if (ei.dest !== "build" || !ei.key) return { dest: "bag", key: "", slot: 0 };
  const used = new Set(ei.list.filter(x => x.dest === "build" && x.key === ei.key).map(x => x.slot));
  let sl = ei.slot; for (let n = 0; n < 5 && used.has(sl); n++) sl = (sl + 1) % 5;
  ei.slot = (sl + 1) % 5;
  return { dest: "build", key: ei.key, slot: sl };
}
function eiAdd(files) {
  const add = [...files].filter(f => f && /^image\//.test(f.type));
  add.forEach(f => ei.list.push(Object.assign({ url: URL.createObjectURL(f), st: "wait" }, eiTarget())));
  if (add.length && ei.list.length > add.length) ei.i = ei.list.length - add.length;   // show the one just pasted
  eiNext();
}
const eiReady = it => it && it.st === "ok" && it.q && it.q.echo && (it.dest === "bag" || it.key);
const eiSure = it => eiReady(it) && !it.warn.size;
async function eiNext() {
  const it = ei.list.find(x => x.st === "wait"); if (!it || ei.list.some(x => x.st === "read")) return;
  it.st = "read"; ei.prog = 0; ei.msg = "Getting the text reader ready (only the first time)"; eiRender();
  try {
    const w = await eiLoadOcr(), cv = await eiPrep(it.url);
    ei.msg = "Reading the screenshot";
    const r = await w.recognize(cv);
    const P = eiParse(r && r.data && r.data.text);
    Object.assign(it, P, { st: P.found ? "ok" : "none", text: r.data.text });
    // "Save right away when sure": nothing to check, so it goes straight where it was headed
    if (ei.auto && eiSure(it)) { eiSaveItems([it]); return eiNext(); }
  } catch (e) { it.st = "err"; it.err = /offline|load/i.test(String(e && e.message)) ? "The text reader couldn't be downloaded. It needs the internet the first time." : "That picture couldn't be read."; }
  eiRender(); eiNext();
}
const EI_HELP = "Take a screenshot of an echo's details in the game: the Snipping Tool (Win+Shift+S) is enough, then press Ctrl+V here. You can also drop picture files here, several at once.\n\nFor a whole build: screenshot, Ctrl+V, screenshot, Ctrl+V... Each one goes to the next echo slot (1, 2, 3...), shown on its picture. Check them, then Save all. Enter saves the one on screen.\n\nThe picture is read on this PC and never uploaded. The text reader itself (about 4 MB) is downloaded the first time and kept by the browser.\n\nWorks with the game in English. Check what was read before saving: anything the reader wasn't sure about is marked.";
function eiRender() {
  const body = $("eiBody"); if (!body || $("eiModal").hidden) return;
  ei.i = Math.max(0, Math.min(ei.i, ei.list.length - 1));
  const it = ei.list[ei.i];
  $("eiHead").innerHTML = `Echoes from screenshots${qi(EI_HELP)}`;
  const nextT = ei.dest === "build" && ei.key ? `the next one goes to ${esc(((collItems().find(r => r.k === ei.key) || {}).name) || "")}'s echo ${ei.slot + 1}` : "the next one goes to the Bag";
  const auto = `<div class="ei-auto"><button type="button" class="sw" role="switch" aria-checked="${ei.auto}" data-eiauto><i></i><span>Save right away when sure</span></button>${qi("A screenshot read with nothing to check is saved as soon as it's read, without waiting for you. Undo is still there. Anything the reader wasn't sure about waits here for you.")}</div>`;
  const drop = `<div class="ei-dropw${it ? " sm" : ""}"><label class="ei-drop${it ? " sm" : ""}" id="eiDrop">${EI_CAM}<span><b>${it ? "Paste the next one (Ctrl+V)" : "Paste a screenshot with Ctrl+V"}</b><small>${it ? nextT : "or drop pictures here, or click to choose them"}</small></span><input type="file" accept="image/*" multiple hidden id="eiFile"></label>${auto}</div>`;
  if (!it) { body.innerHTML = drop; return; }
  const tag = x => x.dest === "build" ? String(x.slot + 1) : "Bag";
  const nav = ei.list.length > 1 ? `<div class="ei-nav">${ei.list.map((x, i) => `<button type="button" class="ei-th${i === ei.i ? " on" : ""} ${x.st}${eiSure(x) ? " sure" : eiReady(x) ? " chk" : ""}" data-eii="${i}" data-tip="${x.dest === "build" ? "Echo " + (x.slot + 1) : "Bag"}${x.q && x.q.echo ? DOT + esc(x.q.echo) : ""}${eiReady(x) && !eiSure(x) ? DOT + "has something to check" : ""}"><img src="${esc(x.url)}" alt=""><b class="ei-tag">${tag(x)}</b></button>`).join("")}</div>` : "";
  let right;
  if (it.st === "wait" || it.st === "read") right = `<div class="ei-busy"><span class="spin"></span><b id="eiProgT">${esc(it.st === "wait" ? "Waiting" : ei.msg)}</b><div class="track"><i id="eiProg" style="width:${Math.round(ei.prog * 100)}%"></i></div></div>`;
  else if (it.st === "err" || it.st === "none") right = `<div class="ei-busy"><b>${esc(it.st === "err" ? it.err : "No echo stats found in this picture.")}</b><small>${it.st === "none" ? "Crop it to the echo's details panel and try again." : ""}</small><div class="ei-btns"><button class="btn-sm" type="button" data-eiact="drop">Remove it</button>${it.st === "err" ? `<button class="btn-pri" type="button" data-eiact="retry">Try again</button>` : ""}</div></div>`;
  else right = eiForm(it);
  body.innerHTML = `${nav}<div class="ei-main"><div class="ei-pic${ei.big ? " big" : ""}" data-eiact="zoom" data-tip="${ei.big ? "Smaller" : "Bigger"}"><img src="${esc(it.url)}" alt="Your screenshot"></div><div class="ei-side">${right}</div></div>${drop}`;
}
function eiForm(it) {
  const q = it.q, W = it.warn, x = echoByName(q.echo);
  const chk = k => W.has(k) ? `<i class="ei-chk" data-tip="Check this: the reader wasn't sure">!</i>` : "";
  const echoes = echoList().filter(e => e.c === q.cost).map(e => [e.n, e.n]);
  const sets = (x && x.s.length ? x.s : SONATAS.map(s => s[0])).map(n => [n, n]);
  const fld = (lab, k, html) => `<div class="ei-f${W.has(k) ? " warn" : ""}"><span>${lab}${chk(k)}</span>${html}</div>`;
  const subs = q.subs.map((s, j) => `<div class="ei-sub${W.has("sk" + j) || W.has("sv" + j) ? " warn" : ""}">${csel(`data-eif="sk${j}" aria-label="Substat ${j + 1}"`, subOptsFor(q, j), s.k, { cls: "ei-dd" })}${csel(`data-eif="sv${j}" aria-label="Value ${j + 1}"`, rollOpts(s.k, s.v), String(s.v), { cls: "ei-dd ei-v" })}${chk("sk" + j) || chk("sv" + j)}</div>`).join("");
  const own = collItems().filter(r => !r.weapon && r.count > 0).sort((a, b) => a.name.localeCompare(b.name));
  if (it.dest === "build" && !own.some(r => r.k === it.key)) it.key = (own.find(r => BUILDS[r.k]) || own[0] || {}).k || "";
  const tb = BUILDS[it.key], tName = (own.find(r => r.k === it.key) || {}).name || "";
  const nReady = ei.list.filter(eiReady).length;
  const slotOpts = [0, 1, 2, 3, 4].map(i => { const e = tb && tb.echoes[i]; return [String(i), `Echo ${i + 1}${e && e.echo ? DOT + e.echo : tb ? DOT + "empty" : ""}`]; });
  return `<div class="ei-form">
    ${fld("Echo", "echo", csel(`data-eif="echo" aria-label="Echo"`, [["", "Pick the echo"], ...echoes], q.echo, { cls: "ei-dd", search: true, icon: v => (echoByName(v) || {}).i || "" }))}
    <div class="ei-row">${fld("Cost", "cost", `<div class="pills ei-cost">${[4, 3, 1].map(c => `<button type="button" class="pill${q.cost === c ? " on" : ""}" data-eic="${c}">${c}</button>`).join("")}</div>`)}
      ${fld("Level", "lv", csel(`data-eif="lv" aria-label="Level"`, ECHO_LV_OPTS, String(echoLv(q)), { cls: "ei-dd" }))}</div>
    ${fld("Sonata set", "set", csel(`data-eif="set" aria-label="Sonata set"`, [["", "Pick the set"], ...sets], q.set, { cls: "ei-dd", icon: v => setIconSrc(v) }))}
    ${fld("Main stat", "main", csel(`data-eif="main" aria-label="Main stat"`, MAINS[q.cost].map(([k]) => [k, STAT_LABEL[k] + DOT + fixVals(Object.assign(newEcho(q.cost), { lv: echoLv(q), main: k })).mainV]), q.main, { cls: "ei-dd" }))}
    <div class="ei-f"><span>Substats</span><div class="ei-subs">${subs}</div></div>
    <div class="ei-f"><span>Save to</span><div class="ei-dest"><div class="pills">${[["bag", "Bag"], ["build", "A build"]].map(([v, l]) => `<button type="button" class="pill${it.dest === v ? " on" : ""}" data-eid="${v}">${l}</button>`).join("")}</div>
      ${it.dest === "build" ? `${csel(`data-eif="key" aria-label="Resonator"`, own.map(r => [r.k, r.name]), it.key, { cls: "ei-dd", search: true, icon: v => { const r = own.find(z => z.k === v); return r ? ICONS[r.name] || resPic(r.name) : ""; } })}${csel(`data-eif="slot" aria-label="Slot"`, slotOpts, String(it.slot), { cls: "ei-dd" })}` : ""}</div></div>
    ${it.dest === "build" && tb && tb.echoes[it.slot] && tb.echoes[it.slot].echo ? `<p class="note">Replaces ${esc(tName)}'s ${esc(tb.echoes[it.slot].echo)}. Undo brings it back.</p>` : ""}
    <div class="ei-btns">${ei.list.length > 1 ? `<button class="btn-sm" type="button" data-eiact="drop">Skip this one</button>` : ""}${nReady > 1 ? `<button class="btn-sm go" type="button" data-eiact="all" data-tip="Saves every picture that's been read, each to its own slot">Save all ${nReady}</button>` : ""}<button class="btn-pri" type="button" data-eiact="save"${!eiReady(it) ? " disabled" : ""}>Save${it.dest === "bag" ? " to Bag" : tName ? " to " + esc(tName) : ""}<kbd>Enter</kbd></button></div>
  </div>`;
}
function eiSaveItems(L) {
  L = L.filter(eiReady); if (!L.length) return;
  const undos = [], names = new Set(); let where = "";
  L.forEach(it => {
    const q = JSON.parse(JSON.stringify(fixVals(it.q)));
    if (it.dest === "bag") {
      BAG.push(q); where = "the Bag";
      undos.push(() => { const i = BAG.indexOf(q); if (i >= 0) BAG.splice(i, 1); });
    } else {
      const r = collItems().find(x => x.k === it.key); if (!r) return;
      const key = it.key, sl = it.slot, made = !BUILDS[key]; if (made) BUILDS[key] = newBuild(roverName(key) || r.name);
      const b = BUILDS[key], prev = b.echoes[sl];
      b.echoes[sl] = q; names.add(r.name); where = L.length > 1 ? r.name + "'s build" : r.name + "'s echo " + (sl + 1);
      if (bld.key === key) bld.b = b;
      undos.push(() => { if (made) delete BUILDS[key]; else b.echoes[sl] = prev; if (bld.key === key) bld.b = BUILDS[key] || null; });
    }
    URL.revokeObjectURL(it.url); const i = ei.list.indexOf(it); if (i >= 0) { ei.list.splice(i, 1); if (ei.i > i) ei.i--; }
  });
  if (!undos.length) return;
  bagSave(); buildSave();
  if (names.size > 1) where = "their builds";
  undoBar((undos.length > 1 ? undos.length + " echoes" : (L[0].q.echo || "Echo")) + " saved to " + where, () => {
    undos.slice().reverse().forEach(f => f()); bagSave(); buildSave(); hcData.c = null; renderView();
  });
  hcData.c = null; renderView();
  if (!ei.list.length) eiClose(); else eiRender();
}
function eiSave() { eiSaveItems([ei.list[ei.i]]); }
// edits in the preview
$("eiBody").addEventListener("change", e => {
  const f = e.target.dataset && e.target.dataset.eif; if (!f) return;
  const it = ei.list[ei.i], v = e.target.value;
  // changing where this picture goes also points the next pastes there
  if (f === "key" && it) { it.key = ei.key = v; it.slot = 0; ei.slot = 1; return eiRender(); }
  if (f === "slot" && it) { it.slot = +v; if (it.key === ei.key) ei.slot = (it.slot + 1) % 5; return eiRender(); }
  if (!it || !it.q) return;
  const q = it.q; it.warn.delete(f);
  if (f === "echo") { const x = echoByName(v); q.echo = v; if (x) { if (x.c !== q.cost) { q.cost = x.c; if (!MAINS[q.cost].some(m => m[0] === q.main)) q.main = MAINS[q.cost][0][0]; } if (!x.s.includes(q.set)) q.set = x.s.length === 1 ? x.s[0] : ""; } }
  else if (f === "set") q.set = v;
  else if (f === "lv") q.lv = +v;
  else if (f === "main") q.main = v;
  else if (/^sk\d$/.test(f)) { const j = +f[2]; q.subs[j] = { k: v, v: v && ROLLS[v] ? String(ROLLS[v][ROLLS[v].length - 1]) : "" }; it.warn.delete("sv" + j); }
  else if (/^sv\d$/.test(f)) { const j = +f[2]; q.subs[j].v = v; it.warn.delete("sk" + j); }
  fixVals(q); eiRender();
});
$("eiBody").addEventListener("click", e => {
  if (e.target.closest("#eiDrop") && e.target.closest(".qi")) return;
  const it = ei.list[ei.i];
  const th = e.target.closest("[data-eii]"); if (th) { ei.i = +th.dataset.eii; return eiRender(); }
  const c = e.target.closest("[data-eic]"); if (c && it && it.q) { const q = it.q; q.cost = +c.dataset.eic; it.warn.delete("cost"); if (!MAINS[q.cost].some(m => m[0] === q.main)) q.main = MAINS[q.cost][0][0]; const x = echoByName(q.echo); if (x && x.c !== q.cost) q.echo = ""; fixVals(q); return eiRender(); }
  const d = e.target.closest("[data-eid]");
  if (d && it) {
    it.dest = ei.dest = d.dataset.eid;
    if (it.dest === "build") { if (!it.key) it.key = ei.key || (state.view === "build" && bld.key) || ""; ei.key = it.key; ei.slot = (it.slot + 1) % 5; }
    return eiRender();
  }
  const au = e.target.closest("[data-eiauto]");
  if (au) {
    ei.auto = !ei.auto; store.set("wuwa.eiAuto", ei.auto ? "1" : "0"); au.setAttribute("aria-checked", ei.auto);
    if (ei.auto) { const S = ei.list.filter(eiSure); if (S.length) eiSaveItems(S); }
    return;
  }
  const a = e.target.closest("[data-eiact]"); if (!a) return;
  const k = a.dataset.eiact;
  if (k === "save") eiSave();
  else if (k === "all") eiSaveItems(ei.list.slice());
  else if (k === "zoom") { ei.big = !ei.big; eiRender(); }
  else if (k === "drop" && it) { URL.revokeObjectURL(it.url); ei.list.splice(ei.i, 1); eiRender(); }
  else if (k === "retry" && it) { it.st = "wait"; eiNext(); }
});
$("eiBody").addEventListener("change", e => { if (e.target.id === "eiFile") { eiAdd(e.target.files); e.target.value = ""; } });
$("eiModal").addEventListener("click", e => { if (e.target === $("eiModal") || e.target.closest("[data-close]")) eiClose(); });
document.addEventListener("keydown", e => {
  if ($("eiModal").hidden || document.querySelector(".dd.open")) return;
  if (e.key === "Escape") eiClose();
  // Enter saves the one on screen (when no button or box has the keyboard)
  else if (e.key === "Enter" && !(e.target.closest && e.target.closest("button, input, textarea, .dd")) && eiReady(ei.list[ei.i])) { e.preventDefault(); eiSave(); }
});
document.addEventListener("click", e => { const b = e.target.closest("[data-eiopen]"); if (b) { e.preventDefault(); eiOpen(null, b.dataset.eiopen); } });
// Ctrl+V with a picture anywhere (not while typing in a box), or dropping picture files on the page
const eiImgs = dt => [...((dt && dt.files) || [])].filter(f => /^image\//.test(f.type));
document.addEventListener("paste", e => {
  const imgs = [...((e.clipboardData && e.clipboardData.items) || [])].filter(x => x.kind === "file" && /^image\//.test(x.type)).map(x => x.getAsFile()).filter(Boolean);
  if (!imgs.length) return;
  const typing = /^(INPUT|TEXTAREA)$/.test(document.activeElement && document.activeElement.tagName) && $("eiModal").hidden;
  if (typing) return;
  e.preventDefault(); eiOpen(imgs, state.view === "build" ? "build" : "bag");
});
document.addEventListener("dragover", e => { if (e.dataTransfer && [...e.dataTransfer.types].includes("Files")) { e.preventDefault(); document.body.classList.add("ei-drag"); } });
document.addEventListener("dragleave", e => { if (!e.relatedTarget) document.body.classList.remove("ei-drag"); });
document.addEventListener("drop", e => {
  document.body.classList.remove("ei-drag");
  const js = [...((e.dataTransfer && e.dataTransfer.files) || [])].find(f => /\.json$/i.test(f.name) || f.type === "application/json");
  if (js) { e.preventDefault(); impFile(js); return; }   // pull history (or a backup) dropped on the page
  const imgs = eiImgs(e.dataTransfer); if (!imgs.length) return;
  e.preventDefault(); eiOpen(imgs, state.view === "build" ? "build" : "bag");
});
// ---------- pity bar on the Tracker's banner cards: 0 to 80, the soft-pity stretch shaded, where you are now
function pityMedian() {
  if (pityMedian.v) return pityMedian.v;
  let sv = 1, p = 1; for (; p <= HARD5; p++) { sv *= 1 - rate5(p); if (sv <= .5) break; }
  return (pityMedian.v = p);
}
function pityBar(n, cap) {
  const pc = x => Math.max(0, Math.min(100, x / cap * 100)).toFixed(2) + "%", full = cap === HARD5;
  return `<div class="pbar${full && n + 1 >= SOFT_START ? " hot" : ""}" style="--p:${pc(n)};--s:${pc(SOFT_START - 1)};--m:${pc(pityMedian())}" aria-hidden="true">${full ? `<i class="pb-soft"></i><i class="pb-med"></i>` : ""}<i class="pb-fill"></i></div>`;
}
function pityTip(n, cap) {
  if (cap !== HARD5) return "";
  let s = 1; for (let i = 1; i <= 10; i++) s *= 1 - rate5(n + i);
  const pct = x => x >= .995 ? "100" : x >= .1 ? String(Math.round(x * 100)) : (x * 100).toFixed(1);
  return `<div class="bt-pity"><div><span>Next pull</span><b>${pct(rate5(n + 1))}% for a 5${STAR}</b></div><div><span>Next ten-pull</span><b>${pct(1 - s)}%</b></div>
    <small>Soft pity from pull ${SOFT_START}${DOT}half of players have one by pull ${pityMedian()}${DOT}sure by ${HARD5}</small></div>`;
}

// ---------- jump chips: long pages get a row of section buttons that follows you down
const jump = { el: null, H: [], key: "", t: 0, raf: 0 };
const JUMP_VIEWS = ["build", "planner"];
const jumpTop = () => { const t = document.querySelector(".topbar"); return t ? Math.max(0, t.getBoundingClientRect().bottom) : 0; };
const jumpLabel = h => [...h.childNodes].filter(n => n.nodeType === 3 || (n.nodeType === 1 && !n.matches(".qi, button, .dd, small, img, svg, .pills, .seg"))).map(n => n.textContent).join("").replace(/\s+/g, " ").trim();
function jumpScan() {
  const v = $("view-" + state.view);
  let H = [];
  if (v && JUMP_VIEWS.includes(state.view) && v.offsetHeight > innerHeight * 2)
    H = [...v.querySelectorAll("h3.hq, .panel > .panel-head h2, .panel > h2")].filter(h => h.offsetParent && !h.closest(".modal")).map(h => ({ h, l: jumpLabel(h), r: h.getBoundingClientRect() })).filter(x => x.l && x.l.length <= 30)
      .sort((p, q) => Math.abs(p.r.top - q.r.top) > 40 ? p.r.top - q.r.top : p.r.left - q.r.left);   // in the order they sit on the page
  const seen = new Set(); H = H.filter(x => !seen.has(x.l) && seen.add(x.l));
  if (H.length < 3) H = [];
  jump.H = H;
  if (!jump.el) {
    const el = jump.el = document.createElement("nav");
    el.className = "jump"; el.setAttribute("aria-label", "Jump to a section");
    document.body.appendChild(el);
    el.addEventListener("click", e => {
      const b = e.target.closest("[data-jmp]"), x = b && jump.H[+b.dataset.jmp]; if (!x) return;
      jump.lock = +b.dataset.jmp; clearTimeout(jump.lockT); jump.lockT = setTimeout(() => { jump.lock = null; jumpSpy(); }, 1500);
      jump.lockY = null;
      const top = x.h.getBoundingClientRect().top + scrollY - jumpTop() - el.offsetHeight - 22;
      window.scrollTo({ top: Math.max(0, top), behavior: REDUCED ? "auto" : "smooth" });
    });
  }
  const key = state.view + "|" + H.map(x => x.l).join("|");
  if (key !== jump.key) { jump.key = key; jump.el.innerHTML = `<i class="jump-ink"></i>` + H.map((x, i) => `<button type="button" data-jmp="${i}" style="--i:${i}">${esc(x.l)}</button>`).join(""); jump.a = -1; }
  jumpSpy();
}
function jumpSpy() {
  const el = jump.el; if (!el) return;
  const top = jumpTop(), v = $("view-" + state.view), head = v && v.querySelector(".page-head");
  const past = head ? head.getBoundingClientRect().bottom < top : jump.H.length && jump.H[0].h.getBoundingClientRect().top < top;
  const show = !!(jump.H.length && past && !document.body.classList.contains("noscroll"));
  el.style.top = top + 10 + "px";
  if (show && !el.classList.contains("on")) jump.a = -1;   // the highlight lands on its chip without gliding in from nowhere
  el.classList.toggle("on", show);
  if (!show) return;
  let a = 0; jump.H.forEach((x, i) => { if (x.h.getBoundingClientRect().top <= top + el.offsetHeight + 60) a = i; });
  if (innerHeight + scrollY >= document.documentElement.scrollHeight - 4) a = jump.H.length - 1;
  if (jump.lock != null && jump.H[jump.lock]) a = jump.lock;
  const ink = el.querySelector(".jump-ink"), B = el.querySelectorAll("button");
  if (ink && B[a] && (a !== jump.a || ink.offsetWidth !== B[a].offsetWidth)) {
    // the gold highlight glides from chip to chip, stretching a little on the way
    if (jump.a < 0) ink.classList.add("na");
    ink.style.width = B[a].offsetWidth + "px"; ink.style.transform = `translateX(${B[a].offsetLeft - 4}px)`;
    if (jump.a >= 0 && jump.a !== a) replayClass(ink, "mv");
    if (jump.a < 0) { void ink.offsetWidth; ink.classList.remove("na"); }
    jump.a = a;
  }
  B.forEach((b, i) => {
    b.classList.toggle("act", i === a);
    if (i === a && el.scrollWidth > el.clientWidth) {   // on a narrow screen the chip you're at stays in view
      const l = b.offsetLeft - 12, r = b.offsetLeft + b.offsetWidth + 12;
      if (l < el.scrollLeft) el.scrollLeft = l; else if (r > el.scrollLeft + el.clientWidth) el.scrollLeft = r - el.clientWidth;
    }
  });
}
addEventListener("scroll", () => {
  if (jump.raf) return;
  jump.raf = requestAnimationFrame(() => {
    jump.raf = 0;
    if (performance.now() - jump.t > 800) { jump.t = performance.now(); jumpScan(); } else jumpSpy();
  });
}, { passive: true });
addEventListener("resize", () => { jump.key = ""; jumpScan(); });
// the click's smooth scroll has landed (or you took over with the wheel or a finger): the highlight follows the page again
const jumpFree = () => { if (jump.lock == null) return; jump.lock = null; clearTimeout(jump.lockT); jumpSpy(); };
addEventListener("scrollend", jumpFree);
addEventListener("wheel", jumpFree, { passive: true });
addEventListener("touchstart", jumpFree, { passive: true });

// ---------- every page keeps its scroll position for when you come back (for this browser tab)
const scrollMem = (() => { try { return JSON.parse(sessionStorage.getItem("wuwa.scroll") || "{}"); } catch (e) { return {}; } })();
const viewKey = () => state.view === "build" ? "build/" + bld.key : state.view;
function scrollSave() {
  if (!state.view) return;
  scrollMem[viewKey()] = Math.round(scrollY);
  try { sessionStorage.setItem("wuwa.scroll", JSON.stringify(scrollMem)); } catch (e) { }
}
function scrollRestore() {
  const y = scrollMem[viewKey()] || 0;
  window.scrollTo({ top: y, behavior: "instant" });
  if (y) requestAnimationFrame(() => { if (Math.abs(scrollY - y) > 2) window.scrollTo({ top: y, behavior: "instant" }); });
}
addEventListener("pagehide", scrollSave);

// ---------- pictures shimmer softly until they've loaded
document.addEventListener("load", e => { const t = e.target; if (t && t.tagName === "IMG") t.classList.add("ld"); }, true);
document.addEventListener("error", e => { const t = e.target; if (t && t.tagName === "IMG") t.classList.add("ld"); }, true);

// ---------- right-click a resonator or weapon picture for a menu of shortcuts
const ctx = { el: null };
const CTX_ICO = {
  build: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.5 2.5-2.4-.6-.6-2.4z"/></svg>',
  teams: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18.5 14a6.5 6.5 0 0 1 3 6"/></svg>',
  vs: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 4v16M17 4v16M3 8h8M13 16h8"/></svg>',
  find: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>',
  copy: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="8" y="8" width="13" height="13" rx="2"/><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3"/></svg>'
};
const goHash = h => { if (location.hash === h) showView(h.slice(1)); else location.hash = h; };
function ctxValue(t) {
  if (!t || !t.closest || t.closest("input, textarea, [contenteditable], .dd, #tip, .ctx, .modal")) return "";
  const hc = t.closest("[data-hc]"); if (hc) return hc.dataset.hc;
  const im = t.tagName === "IMG" ? t : t.children && t.children.length <= 3 && t.offsetWidth <= 200 ? t.querySelector(":scope > img") : null;
  return im ? hcFromSrc(im.getAttribute("src")) : "";
}
function ctxClose(now) {
  const m = ctx.el; if (!m) return; ctx.el = null;
  if (now || REDUCED) { m.remove(); return; }
  m.classList.add("out"); setTimeout(() => m.remove(), 130);
}
function ctxOpen(v, x, y) {
  ctxClose(true);
  const kind = v[0], name = v.slice(2), L = [];
  if (kind === "r") {
    const rover = name === "Rover", k = rover ? "rover" : nameKey(name);
    const owned = rover || collItems().some(i => !i.weapon && i.k === k && i.count > 0);
    L.push(["build", "Open build", () => goHash("#build/" + k)]);
    const inTeam = () => { try { const own = ownedRes(); return allTeams().map(t => fitTeam(t, own)).some(t => !t.miss.length && t.mem.some(m => m.has && nameKey(m.c) === k)); } catch (e) { return false; } };
    if (owned && !rover && inTeam()) L.push(["teams", "Their teams", () => { tm.who = k; store.set("wuwa.tmWho", k); goHash("#teams"); }]);
    const bk = rover ? vsKeys().find(x => /^rover/.test(x)) : vsKeys().includes(k) ? k : "";
    if (bk) L.push(["vs", "Compare build...", () => vsOpen(bk)]);
  } else {
    L.push(["find", "Find in Collection", () => { coll.kind = "wp"; coll.q = name; goHash("#collection"); setTimeout(() => { const i = $("coSearch"); if (i) i.value = name; renderCollection(); }, 60); }]);
  }
  L.push(["copy", "Copy name", () => {
    const done = () => undoBar(`Copied "${name}"`);
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(name).then(done, () => { });
  }]);
  const pic = kind === "r" ? resPic(name) : ICONS[name];
  const m = document.createElement("div");
  m.className = "ctx"; m.setAttribute("role", "menu"); m.setAttribute("aria-label", name);
  m.innerHTML = `<div class="ctx-h">${pic ? `<img src="${esc(pic)}" alt="">` : ""}<b>${esc(name)}</b></div>` +
    L.map((it, i) => `<button type="button" role="menuitem" data-ctx="${i}">${CTX_ICO[it[0]] || ""}<span>${esc(it[1])}</span></button>`).join("");
  document.body.appendChild(m);
  const W = m.offsetWidth, H = m.offsetHeight, vw = document.documentElement.clientWidth, left = x + W + 8 > vw, up = y + H + 8 > innerHeight;
  m.style.left = Math.max(8, left ? x - W : x) + "px"; m.style.top = Math.max(8, up ? y - H : y) + "px";
  m.style.transformOrigin = (left ? "right " : "left ") + (up ? "bottom" : "top");
  m.addEventListener("click", ev => { const b = ev.target.closest("[data-ctx]"); if (!b) return; const f = L[+b.dataset.ctx][2]; ctxClose(); f(); });
  m.addEventListener("contextmenu", ev => ev.preventDefault());
  ctx.el = m;
  const tip = $("tip"); if (tip) tip.classList.remove("on");
  const f = m.querySelector("button"); if (f) f.focus({ preventScroll: true });
}
document.addEventListener("contextmenu", e => {
  if (e.shiftKey) return;   // Shift + right-click: the browser's own menu
  const v = ctxValue(e.target);
  if (!/^[rw]:./.test(v || "")) { ctxClose(); return; }
  e.preventDefault(); ctxOpen(v, e.clientX, e.clientY);
});
document.addEventListener("mousedown", e => { if (ctx.el && !ctx.el.contains(e.target)) ctxClose(); }, true);
addEventListener("scroll", () => ctxClose(), { passive: true });
addEventListener("resize", () => ctxClose());
addEventListener("blur", () => ctxClose());
document.addEventListener("keydown", e => {
  if (!ctx.el) return;
  if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); ctxClose(); return; }
  if (e.key === "ArrowDown" || e.key === "ArrowUp" || e.key === "Tab") {
    const B = [...ctx.el.querySelectorAll("button")], i = B.indexOf(document.activeElement), d = e.key === "ArrowUp" || (e.key === "Tab" && e.shiftKey) ? -1 : 1;
    e.preventDefault(); B[(i + d + B.length) % B.length].focus();
  }
}, true);

// ---------- compare two builds side by side (or one resonator's build now against a setup saved earlier)
const vs = { a: "", b: "", sa: -1, sb: -1 };   // sa / sb: -1 = their build now, else which saved setup
const vsSnaps = () => { try { return JSON.parse(store.get("wuwa.snaps") || "{}") || {}; } catch (e) { return {}; } };
const vsSnapSet = S => store.set("wuwa.snaps", JSON.stringify(S));
const vsKeys = () => Object.keys(BUILDS).filter(k => BUILDS[k] && Array.isArray(BUILDS[k].echoes) && BUILDS[k].echoes.length >= 2);
function vsSide(key, si, calc) {
  const S = vsSnaps()[key] || [], snap = si >= 0 ? S[si] : null;
  let b = snap ? snap.b : BUILDS[key];
  if (!b) return null;
  // two setups of one resonator: everything worked out from the echoes, so stats typed in from the game earlier don't hide the change
  if (calc) b = Object.assign({}, b, { stats: {} });
  const I = buildInfoFor(key, b), kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el });
  let GR = []; try { GR = echoGrades(I, b); } catch (e) { }
  const use = GR.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, g = ECHO_GRADES.find(t => use >= t[0] - 1e-9);
  const ty = b.stats || {}, typed = k => ty[k] !== "" && ty[k] != null && isFinite(parseFloat(ty[k]));
  let C = {}; try { C = calcStats(I.name, b, I.wr, I.el); } catch (e) { }
  const st = {}; ["hp", "atk", "def", "er", "cr", "cd", "elem"].forEach(k => { const v = typed(k) ? parseFloat(ty[k]) : C[k] !== "" && C[k] != null ? parseFloat(C[k]) : NaN; st[k] = isFinite(v) ? v : null; });
  let out = 0; try { out = bOut(bParts(I.name, b, kit, I.wr), kit); } catch (e) { }
  return { key, b, I, kit, GR, use, grade: GR.some(x => x) ? [g[1], g[2], use] : null, st, out, cv: b.echoes.reduce((a, q) => a + echoCV(q), 0), snap };
}
function vsOpen(key) {
  const K = vsKeys(), S = vsSnaps();
  vs.a = key || vs.a || (state.view === "build" && bld.key) || K[0] || ""; vs.sa = -1;
  if ((S[vs.a] || []).length) { vs.b = vs.a; vs.sb = S[vs.a].length - 1; }
  else { vs.b = K.find(k => k !== vs.a) || vs.a; vs.sb = -1; }
  const m = $("vsModal");
  if (m.hidden) { m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll"); }
  vsRender(true);
}
function vsClose() {
  const m = $("vsModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
function vsRender(fresh) {
  const box = $("vsBody"), mo = fresh ? null : snapMotion(box);
  const K = vsKeys(); [vs.a, vs.b].forEach(k => { if (k && BUILDS[k] && !K.includes(k)) K.push(k); });
  const nm = {}; K.forEach(k => { try { nm[k] = buildInfoFor(k, BUILDS[k]).name; } catch (e) { nm[k] = k; } });
  const opts = K.map(k => [k, nm[k]]).sort((x, y) => x[1].localeCompare(y[1]));
  const icon = k => resPic(/^Rover \(/.test(nm[k] || "") ? "Rover" : nm[k]);
  $("vsHead").innerHTML = `Compare builds${qi("Pick two builds to see their stats and echoes next to each other; the better number of each row is lit up.\n\nTo see if new echoes made a build better: Save this setup, change their echoes, then compare Now against the saved one. Damage only shows for two setups of the same resonator (different resonators hit in different ways).")}`;
  if (!K.length) { box.innerHTML = `<div class="empty" style="text-align:center">No builds with echoes yet. Fill in a resonator's echoes from Collection first.</div>`; return; }
  const same = vs.a === vs.b, A = vsSide(vs.a, vs.sa, same), B = vsSide(vs.b, vs.sb, same);
  const when = t => { const d = new Date(t); return d.toLocaleDateString(undefined, { day: "numeric", month: "short" }) + ", " + d.toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" }); };
  const pick = (side, X) => {
    const k = side === "a" ? vs.a : vs.b, si = side === "a" ? vs.sa : vs.sb, S = vsSnaps()[k] || [];
    const sOpts = [["-1", "Now"], ...S.map((s, i) => [String(i), "Saved " + when(s.t)])];
    const wpn = X && X.b.wpn ? `<span class="vs-w">${ICONS[X.b.wpn] ? `<img src="${esc(ICONS[X.b.wpn])}" alt="">` : ""}<span>${esc(X.b.wpn)}</span><small>R${X.I.wr || 1}</small></span>` : `<span class="vs-w none">No weapon set</span>`;
    const sets = X ? (() => { const c = {}; X.b.echoes.forEach(q => { if (q.set) c[q.set] = (c[q.set] || 0) + 1; }); return Object.entries(c).filter(([, n]) => n >= 2).sort((p, q) => q[1] - p[1]).map(([s, n]) => `<span class="vs-set" data-tip="${esc(s)}">${setIconSrc(s) ? `<img src="${esc(setIconSrc(s))}" alt="">` : ""}${n}pc</span>`).join(""); })() : "";
    const rings = X ? X.b.echoes.map((q, i) => { const xi = echoByName(q.echo), g = X.GR[i]; return `<span class="bb-ec${g ? "" : " none"}" style="--g:${g ? g[1] : "var(--input)"}"${bagBlank(q) ? ` data-tip="Empty slot"` : echoTip(q)}>${xi && xi.i ? `<img src="${esc(xi.i)}" alt="">` : ""}</span>`; }).join("") : "";
    return `<div class="vs-pick ${side}">
      ${csel(`data-vs="${side}" aria-label="Resonator"`, opts, k, { icon, cls: "vs-dd" })}
      <div class="vs-sub">${csel(`data-vss="${side}" aria-label="Setup"`, sOpts, String(si), { cls: "vs-dd sm" })}${si < 0
        ? `<button type="button" class="btn-sm" data-vsave="${side}" data-tip="Keep a copy of this build as it is now, to compare against after you change it">Save this setup</button>`
        : `<button type="button" class="btn-sm" data-vdel="${side}">Remove</button>`}</div>
      ${wpn}<div class="vs-sets">${sets}</div><div class="bb-ecs vs-ecs">${rings}</div></div>`;
  };
  const f1 = x => (+x.toFixed(1)).toLocaleString() + "%";
  const ROWS = [
    ["Echo grade", X => X.grade ? X.use : null, (x, X) => `${gradePill(X.grade)}<b>${gPct(x)}%</b>`, "The average of the five echo grades, each judged for its own resonator"],
    ["Crit Value", X => X.cv || null, x => x.toFixed(1), "Crit Rate x2 + Crit DMG from the five echoes' substats"],
    ["HP", X => X.st.hp, x => fmt(Math.round(x))], ["ATK", X => X.st.atk, x => fmt(Math.round(x))], ["DEF", X => X.st.def, x => fmt(Math.round(x))],
    ["Energy Regen", X => X.st.er, f1], ["Crit Rate", X => X.st.cr, f1], ["Crit DMG", X => X.st.cd, f1],
    [same ? (A && A.I.el ? A.I.el : "Element") + " DMG" : "Element DMG", X => X.st.elem, f1]
  ];
  const row = ([l, get, show, tip]) => {
    const va = A ? get(A) : null, vb = B ? get(B) : null; if (va == null && vb == null) return "";
    const mx = Math.max(Math.abs(va || 0), Math.abs(vb || 0)) || 1, wa = va != null && vb != null && va > vb + 1e-9, wb = va != null && vb != null && vb > va + 1e-9;
    const cell = (v, X, w, s) => `<span class="vs-v ${s}${w ? " win" : ""}" style="--w:${v == null ? 0 : Math.max(3, v / mx * 100).toFixed(1)}%">${v == null ? `<em>-</em>` : show(v, X)}</span>`;
    return `<div class="vs-row">${cell(va, A, wa, "a")}<span class="vs-l"${tip ? ` data-tip="${esc(tip)}"` : ""}>${l}</span>${cell(vb, B, wb, "b")}</div>`;
  };
  let dmg = "";
  if (same && A && B && A.out > 0 && B.out > 0) {
    const d = B.out / A.out - 1, s = x => (x > 0 ? "+" : "") + (x * 100).toFixed(1) + "%";
    dmg = `<div class="vs-row vs-dmg"><span class="vs-v a${d < -1e-4 ? " win" : ""}">${d < -1e-4 ? `<b>${s(-d / (1 + d))}</b>` : `<em>-</em>`}</span><span class="vs-l" data-tip="${esc(`How much more damage one setup does than the other, worked out from their echoes, weapon and Sonata sets, with ${A.I.name}'s skill mix from their guide. For two setups of one resonator every number here is worked out the same way, so it can be a little off from the game`)}">Damage</span><span class="vs-v b${d > 1e-4 ? " win" : ""}">${d > 1e-4 ? `<b>${s(d)}</b>` : `<em>-</em>`}</span></div>`;
  }
  box.innerHTML = `<div class="vs-head">${pick("a", A)}<button type="button" class="vs-x" data-vswap data-tip="Swap sides">VS</button>${pick("b", B)}</div>
    <div class="vs-rows">${dmg}${ROWS.map(row).join("")}</div>`;
  playMotion(box, mo);
}
$("vsModal").addEventListener("click", e => {
  if (e.target === $("vsModal") || e.target.closest("[data-close]")) { vsClose(); return; }
  if (e.target.closest("[data-vswap]")) { [vs.a, vs.b, vs.sa, vs.sb] = [vs.b, vs.a, vs.sb, vs.sa]; vsRender(); return; }
  const sv = e.target.closest("[data-vsave]");
  if (sv) {
    const side = sv.dataset.vsave, k = side === "a" ? vs.a : vs.b, S = vsSnaps(), L = S[k] = S[k] || [];
    L.push({ t: Date.now(), b: JSON.parse(JSON.stringify(BUILDS[k])) }); while (L.length > 5) L.shift();
    vsSnapSet(S);
    if (side === "a") vs.sa = L.length - 1; else vs.sb = L.length - 1;
    // the other side shows them as they are now, ready for after the change
    if (side === "a") { vs.b = k; vs.sb = -1; } else { vs.a = k; vs.sa = -1; }
    vsRender(); undoBar("Setup saved. Change their echoes, then come back to compare");
    return;
  }
  const dl = e.target.closest("[data-vdel]");
  if (dl) {
    const side = dl.dataset.vdel, k = side === "a" ? vs.a : vs.b, si = side === "a" ? vs.sa : vs.sb, S = vsSnaps(), L = S[k] || [], gone = L[si];
    if (!gone) return;
    L.splice(si, 1); if (!L.length) delete S[k]; vsSnapSet(S);
    [["a", "sa"], ["b", "sb"]].forEach(([s, f]) => { if (vs[s] === k) { if (vs[f] === si) vs[f] = -1; else if (vs[f] > si) vs[f]--; } });
    vsRender();
    undoBar("Saved setup removed", () => { const S2 = vsSnaps(), L2 = S2[k] = S2[k] || []; L2.splice(Math.min(si, L2.length), 0, gone); vsSnapSet(S2); vsRender(); });
  }
});
$("vsModal").addEventListener("change", e => {
  const t = e.target;
  if (t.dataset.vs) { if (t.dataset.vs === "a") { vs.a = t.value; vs.sa = -1; } else { vs.b = t.value; vs.sb = -1; } vsRender(); }
  else if (t.dataset.vss) { if (t.dataset.vss === "a") vs.sa = +t.value; else vs.sb = +t.value; vsRender(); }
});
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("vsModal").hidden && !document.querySelector(".dd.open")) vsClose(); });
$("bdVs").addEventListener("click", () => vsOpen(bld.key));
const VIEWS = ["home", "tracker", "planner", "collection", "echoes", "leaderboard", "teams", "matrix", "extras", "build"];
function renderView() {
  if (state.view === "home") renderHome();
  else if (state.view === "planner") renderPlanner();
  else if (state.view === "collection") renderCollection();
  else if (state.view === "echoes") renderEchoPage();
  else if (state.view === "leaderboard") renderLb();
  else if (state.view === "teams") renderTeams();
  else if (state.view === "matrix") renderMatrix();
  else if (state.view === "extras") renderExtras();
  else if (state.view === "build") renderBuild();
}
function showView(v) {
  scrollSave();
  let [base, arg, sub] = String(v || "").split("/");
  if (base === "echoes" && arg === "tune") base = "extras";   // the Tuning Simulator moved to Extras
  if (base === "build") {
    if (arg === "rover") arg = roverKey(roverEls().find(e => BUILDS[roverKey(e)]) || roverEls()[0]);
    if (!arg) base = "collection";
    else if (state.view !== "build" || bld.key !== arg) bld.edit = false;
    if (arg && bld.key !== arg) { bld.key = arg; bld.b = null; bld.slot = 0; }
  }
  state.view = VIEWS.includes(base) ? base : "home";
  if (state.view !== "extras") ach.fresh = null;
  if (state.view !== "collection" && coll.edit && !collChanged()) { coll.edit = false; coll.snap = null; }
  if (state.view === "collection" && arg === "inv") { coll.kind = "inv"; history.replaceState(null, "", "#collection"); }
  if (state.view === "echoes" && ["swap", "find", "rare", "best", "td", "bag", "plan"].includes(arg)) {
    ecTab.t = arg; store.set("wuwa.ecTab", arg); history.replaceState(null, "", "#echoes");
    if (arg === "bag" && sub != null && sub !== "" && !isNaN(+sub)) bag.sel = +sub;
    if (arg === "find" && sub) { sf.hl = decodeURIComponent(sub); sf.who = ""; }
  }
  if (state.view === "leaderboard" && (arg === "builds" || arg === "echoes")) { lbPage.t = arg; store.set("wuwa.lbTab", arg); history.replaceState(null, "", "#leaderboard"); }
  if (state.view === "extras" && EX_TABS.some(x => x[0] === arg)) { ex.t = arg; store.set("wuwa.exTab", arg); history.replaceState(null, "", "#extras"); }
  document.querySelectorAll(".view").forEach(s => s.classList.toggle("on", s.id === "view-" + state.view));
  navMark(); navClose(0);
  moveInk(!navInk || !navInk.dataset.ready); if (navInk) navInk.dataset.ready = "1";
  renderView();
  enterView();
  scrollRestore(); setTimeout(jumpScan, 80);
  if (state.view === "tracker") requestAnimationFrame(updateMore);
  if (state.view === "planner" && arg === "codes" && $("rcPanel")) setTimeout(() => $("rcPanel").scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "center" }), 60);
}
window.addEventListener("hashchange", () => showView(location.hash.slice(1)));

function renderAll() {
  document.body.classList.toggle("nodata", !pools.length);
  document.body.classList.toggle("nopulls", !!DATA && !pools.length);
  renderProfBox();
  if (DATA && !pools.length) {
    const me = profCur();
    $("bootEmpty").innerHTML = `<b>No pulls for ${esc(profLabel(me))} yet${qi(me.uid
      ? `Pulls show up once the tracker has fetched them for UID ${me.uid}: open Convene > History in game on that account, then run the tracker.`
      : "Add this profile's UID (shown in game at the bottom of the screen), then open Convene > History in game on that account and run the tracker. The Collection, Echoes and Teams pages work without pulls: add the resonators you own in Collection > Edit.")}</b>
      <button class="btn-sm" type="button" data-pf-open>Settings</button>`;
  }
  renderHeader(); renderBanners(); renderPanels(); renderRecent(); renderHistPool(); renderHist();
  homeChrome();
  renderView(); achDot();
  pageBg();
  if (!motion.first && pools.length) { motion.first = true; enterView(); }
}

// ---------- saving to the PC: everything the page remembers is written to wuwa-data\saved.js, so clearing the
// browser's data loses nothing. Written by the save helper, a small server on this PC that run-wuwa.bat starts (hidden,
// works in every browser). While it isn't running, Chrome/Edge keep using a wuwa-data folder picked in older versions.
const disk = { h: null, state: "off", timer: 0, busy: false, again: false, prevDone: false, msg: "" };
function idbKV(mode, fn) {
  return new Promise((res, rej) => {
    const r = indexedDB.open("wuwa", 1);
    r.onupgradeneeded = () => r.result.createObjectStore("kv");
    r.onerror = () => rej(r.error);
    r.onsuccess = () => { const t = r.result.transaction("kv", mode), q = fn(t.objectStore("kv")); t.oncomplete = () => res(q && q.result); t.onerror = () => rej(t.error); };
  });
}
const diskStamp = () => +(localStorage.getItem("wuwa._stamp") || 0);
let diskAt = +((window.__wuwaSaved || {}).at || 0);   // when the file on the PC was last written
function diskPayload() {
  const data = {};
  for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (/^wuwa\.(?!_)/.test(k)) data[k] = localStorage.getItem(k); }
  const at = diskStamp() || Date.now();
  return { at, txt: "// WuWa Companion: your settings, Collection edits, builds and plans, written by the page.\n// The page loads it back if the browser forgets them. saved-prev.js is the copy from before your last visit.\nwindow.__wuwaSaved = " + JSON.stringify({ at, data }) + ";\n" };
}
async function diskWriteFile(name, txt) {
  const w = await (await disk.h.getFileHandle(name, { create: true })).createWritable();
  await w.write(txt); await w.close();
}
async function diskRead(name) { try { return await (await (await disk.h.getFileHandle(name)).getFile()).text(); } catch (e) { return null; } }

// the save helper: helper.js, which it writes next to this page, gives its port and a key other websites can't read
const hp = { port: 0, key: "", ok: false, busy: false, starting: 0, look: Date.now(), tick: 0 };
window.__wuwaHelper = h => {
  if (!h || !(h.port > 0) || !/^[0-9a-f]+$/.test(h.key || "")) return;
  if (h.port !== hp.port || h.key !== hp.key) { hp.port = h.port; hp.key = h.key; hp.ok = false; }
  if (!hp.ok) hpPing();
};
function hpFetch(path, opt) {
  return fetch(`http://127.0.0.1:${hp.port}${path}?k=${hp.key}`, Object.assign({ cache: "no-store" }, opt))
    .then(r => r.text().then(t => { if (!r.ok) throw new Error(t || "HTTP " + r.status); return t; }));
}
async function hpPing() {
  if (!hp.port || hp.busy) return;
  hp.busy = true;
  const was = hp.ok;
  try { hp.ok = (await hpFetch("/ping")) === "wuwa-ok"; } catch (e) { hp.ok = false; }
  hp.busy = false;
  if (hp.ok && !was) { hp.starting = 0; disk.msg = ""; disk.state = "ok"; if (diskStamp() > diskAt) diskSave(); else diskShow("ok"); }
  else if (!hp.ok && was) { hp.port = 0; hp.look = Date.now(); diskFallback(); }
}
// not connected: look for helper.js (it appears when the helper starts), every 3s for two minutes, then every 15s.
// Connected: check in every 30s, which also keeps the helper running (it stops ~5 minutes after the last check-in).
setInterval(() => {
  hp.tick++;
  if (!hp.ok && (Date.now() - hp.look < 12e4 || hp.tick % 5 === 0)) loadScript("helper.js");
}, 3000);
setInterval(() => { if (hp.ok) hpPing(); }, 30000);
document.addEventListener("visibilitychange", () => { if (document.hidden) return; if (hp.ok) hpPing(); else loadScript("helper.js"); });
loadScript("helper.js");
// start the helper from the page (the app wasn't opened with run-wuwa.bat, or the helper stopped): a wuwasave: link,
// set up by run-wuwa.bat. The browser asks once whether to open it.
function hpStart() {
  hp.starting = Date.now(); hp.look = Date.now(); disk.msg = "";
  diskShow(disk.state);
  location.href = "wuwasave://start";
  const at = hp.starting;
  setTimeout(() => {
    if (hp.ok || hp.starting !== at) return;
    hp.starting = 0;
    diskShow(disk.state, "Saving didn't start. If your browser asked whether to open WuWa Companion, allow it. Still nothing? Run run-wuwa.bat once (it sets this button up), then try again.");
  }, 20000);
}
// no helper: a folder picked in Chrome/Edge before (older versions asked for one) still works while it's allowed
async function diskFallback() {
  if (disk.h) {
    try {
      if (await disk.h.queryPermission({ mode: "readwrite" }) === "granted") { disk.state = "ok"; if (diskStamp() > diskAt) diskSave(); else diskShow("ok"); return; }
    } catch (e) { }
  }
  diskShow("off");
}
async function diskSave() {
  const viaHelper = hp.ok;
  if (!viaHelper && (!disk.h || disk.state === "off")) return;
  if (disk.busy) { disk.again = true; return; }
  disk.busy = true; diskShow("saving");
  try {
    const p = diskPayload();
    if (viaHelper) await hpFetch("/save", { method: "POST", headers: { "Content-Type": "text/plain;charset=UTF-8" }, body: p.txt });
    else {
      if (!disk.prevDone) {   // once per visit, keep the file as it was before, in case something goes wrong today
        const old = await diskRead("saved.js");
        if (old && old.length > 60) await diskWriteFile("saved-prev.js", old);
        disk.prevDone = true;
      }
      await diskWriteFile("saved.js", p.txt);
    }
    diskAt = p.at; diskShow("ok");
  } catch (e) {
    disk.busy = false;
    if (viaHelper) {   // the helper stopped: use the folder if there is one, else offer to start it again
      hp.ok = false; hp.port = 0; hp.look = Date.now(); loadScript("helper.js");
      await diskFallback();
      if (disk.state === "ok") return diskSave();
      return diskShow("off", "The save helper stopped, so your latest changes are only in this browser. Click to start it again.");
    }
    diskShow(e && e.name === "NotAllowedError" ? "off" : "err", e && e.message);
  }
  disk.busy = false;
  if (disk.again) { disk.again = false; diskSave(); }
}
window.__wuwaDirty = () => {
  if (disk.state === "ok" || disk.state === "saving" || disk.state === "err") { clearTimeout(disk.timer); disk.timer = setTimeout(diskSave, 500); }
  else diskShow(disk.state);
};
// the top bar's button: Saved to PC, Saving..., Couldn't save (click to retry), or Save to PC (click to start the helper)
function diskShow(state, msg) {
  disk.state = state; if (msg !== undefined) disk.msg = msg || "";
  const box = $("diskBox"); if (!box) return;
  const ico = `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7.5A2.5 2.5 0 0 1 6.5 5H10l2 2.5h5.5A2.5 2.5 0 0 1 20 10v6.5a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 16.5Z"/></svg>`;
  let cls, label, tip;
  if (state === "saving") { cls = "ok"; label = "Saving\u2026"; tip = "Writing wuwa-data\\saved.js"; }
  else if (state === "err") { cls = "bad"; label = "Couldn't save \u2013 retry"; tip = "Writing saved.js failed" + (disk.msg ? ": " + disk.msg : "") + ". Click to try again."; }
  else if (state === "ok") {
    cls = "ok"; label = "Saved to PC";
    tip = "Everything is in wuwa-data\\saved.js and loads back if the browser forgets it. The copy from before this visit is saved-prev.js."
      + (hp.ok ? "\n\nA small helper writes it: it runs hidden on this PC while the app is open, and stops by itself a few minutes after you close it." : "");
  }
  else if (hp.starting) { cls = "warn"; label = "Starting\u2026"; tip = "Starting to save to your PC. If your browser asks whether to open WuWa Companion, allow it."; }
  else {
    cls = "warn"; label = "Save to PC";
    tip = "Right now your settings, Collection edits, builds and plans are only kept by this browser. Click to also save them to wuwa-data\\saved.js, so clearing the browser loses nothing.\n\nThis starts on its own when you open the app with run-wuwa.bat. The first time you click, your browser asks whether to open WuWa Companion: allow it, and tick \"Always allow\".";
  }
  if (disk.msg && state !== "err") tip = disk.msg + "\n\n" + tip;
  const html = `<button class="disk ${cls}" id="diskBtn" data-tip="${esc(tip)}">${ico}<span>${label}</span></button>`;
  if (!sameH(box, html)) {
    const was = box.firstElementChild && box.firstElementChild.className;
    setH(box, html);
    if (was && was !== `disk ${cls}`) replayClass(box.firstElementChild, "flip");
  }
  homeWelcomeSync();
}
function diskClick() {
  disk.msg = "";
  if (disk.state === "err") diskSave();
  else if (disk.state === "off" && !hp.starting) hpStart();
}
$("diskBox").addEventListener("click", e => { if (e.target.closest("#diskBtn")) diskClick(); });
(async () => {
  diskShow("off");
  if (!window.showDirectoryPicker || !window.indexedDB) return;
  try {
    const h = await idbKV("readonly", s => s.get("dir"));
    if (!h) return;
    disk.h = h;
    if (!hp.ok) await diskFallback();
  } catch (e) { }
})();

// ---------- profile switcher (top bar) and the Profiles window
function renderProfBox() {
  const P = profs(), nNew = olNew(), me = olMeNow();
  // signed in: the profile in use shows your username and avatar
  const opts = P.list.map(p => [p.id, p.id === P.cur && me ? me.username : profLabel(p)]).concat([["__manage", "Settings"]], me ? [["__out", "Sign out"]] : []);
  if (me && !ol.cardsOff) opts.splice(P.list.length, 0, ["__card", "Your card"]);
  // a header with who you are; the profile list only shows when this PC has more than one profile
  const cp = P.list.find(p => p.id === P.cur), uid = cp && cp.uid;
  const head = `<li class="dd-head">${me ? olBadge(me) : `<span class="prof-av">${esc((cp ? profLabel(cp) : "?").slice(0, 1).toUpperCase())}</span>`}<span><b>${esc(me ? olName(me) : cp ? profLabel(cp) : "")}</b><small>${esc(me ? olAt(me) : uid ? "UID " + uid : "Not signed in")}</small></span></li>`;
  let html = csel('id="prof" title="Profile"', opts, P.cur, { cls: "srv-dd prof-dd" + (me ? " has-av" : "") + (P.list.length > 1 ? " multi" : ""), lead: me ? olBadge(me) : "", head });
  if (P.list.length < 2) html = html.replace(`<li data-v="${esc(P.cur)}" class="sel">`, `<li data-v="${esc(P.cur)}" class="sel gone">`);
  // redrawn only when it changed, so the picture doesn't blink
  const bx = $("profBox");
  if (!sameH(bx, html) && !bx.querySelector(".dd.open")) setH(bx, html);
  if (hbg.w === "me") pageBg();   // it can follow your profile picture
  navDot.fr = nNew; navDots();
}
$("profBox").addEventListener("change", e => {
  if (e.target.id !== "prof") return;
  if (e.target.value === "__manage") { $("profBox").innerHTML = ""; renderProfBox(); openProfiles(); }
  else if (e.target.value === "__friends") { $("profBox").innerHTML = ""; renderProfBox(); openOl(); }
  else if (e.target.value === "__card") { $("profBox").innerHTML = ""; renderProfBox(); const me = olMeNow(); if (me) openPc(me.id); }
  else if (e.target.value === "__out") { $("profBox").innerHTML = ""; renderProfBox(); olSignOut(); }
  else profSwitch(e.target.value);
});
