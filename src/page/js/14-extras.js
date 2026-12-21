// ================================================================== Extras: WuWa Wrapped, Convene Simulator, Achievements
const EX_TABS = [["wrap", "WuWa Wrapped"], ["sim", "Convene Simulator"], ["tune", "Tuning Simulator"], ["ach", "Achievements"]];
const ex = { t: EX_TABS.some(x => x[0] === store.get("wuwa.exTab")) ? store.get("wuwa.exTab") : "wrap", y: "", sig: "" };
const pickOne = l => l[Math.floor(Math.random() * l.length)];
const byTime = (a, b) => a.t < b.t ? -1 : a.t > b.t ? 1 : a.type - b.type || a.idx - b.idx;
const ymd = t => { const m = /(\d{4})-(\d\d)-(\d\d)/.exec(t || ""); return m ? `${MON[+m[2] - 1]} ${+m[3]}, ${m[1]}` : ""; };
const portrait = n => { const a = ART[n] || ICONS[n]; return a ? (DATA && DATA.thumbs && DATA.thumbs[a]) || a : ""; };
const ex3 = n => n.length > 1 ? n.slice(0, -1).join(", ") + " and " + n[n.length - 1] : n[0] || "";
function exGo(t) {
  if (ex.t === t) return;
  ex.t = t; store.set("wuwa.exTab", t); renderExtras(true); navMark(); moveInk();
}
function renderExtras(fresh) {
  const box = $("exBody"); if (!box) return;
  $("exTabs").querySelectorAll(".pill").forEach(b => b.classList.toggle("on", b.dataset.t === ex.t));
  const EXH = { wrap: ["WuWa Wrapped", "Your year in WuWa: pulls, luck and favourites."], sim: ["Convene Simulator", "Pull on any banner for free, with the real odds."],
    tune: ["Tuning Simulator", "Tune echoes for free and see how the rolls land."], ach: ["Achievements", "Milestones from your pulls, builds and collection."] }[ex.t] || ["Extras", ""];
  $("exH").textContent = EXH[0]; $("exSub").textContent = EXH[1];
  const sig = ex.t + "|" + ex.y + "|" + allRows.length;
  fresh = fresh || ex.sig !== sig; ex.sig = sig;
  if (ex.t !== "ach") ach.fresh = null;
  $("exBody").hidden = ex.t === "tune"; $("ecSimBox").hidden = ex.t !== "tune";
  if (ex.t === "tune") { renderSim(); if (fresh) popIn(document.querySelectorAll("#ecSimBox > *")); }
  else if (ex.t === "sim") renderConv(fresh); else if (ex.t === "ach") renderAch(fresh); else renderWrap(fresh);
  achDot();
}

// ---------------------------------------------------------------- WuWa Wrapped: one year of your pulls, builds and luck
const wrapYears = () => [...new Set(allRows.map(r => String(r.t).slice(0, 4)).filter(y => /^\d{4}$/.test(y)))].sort().reverse();
// the Convene title: how much you pulled, and how lucky it went
const WRAP_SIZE = [[1500, "Tidal Wave"], [600, "Storm Chaser"], [200, "Wave Rider"], [0, "Calm Waters"]];
function wrapStats(y) {
  const rows = allRows.filter(r => String(r.t).startsWith(y)).sort(byTime);
  const fives = rows.filter(r => r.q === 5), fours = rows.filter(r => r.q === 4);
  const fifty = fives.filter(f => f.status === "won" || f.status === "lost");
  let st = 0, best = 0; fifty.forEach(f => { if (f.status === "won") { st++; best = Math.max(best, st); } else st = 0; });
  const byMonth = Array(12).fill(0), byDay = {};
  rows.forEach(r => { byMonth[+String(r.t).slice(5, 7) - 1]++; const d = String(r.t).slice(0, 10); byDay[d] = (byDay[d] || 0) + 1; });
  const bigDay = Object.entries(byDay).sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1))[0] || null;
  const lk = pk(fives).filter(f => !FREE_POOLS.includes(f.type));   // not the free selector's pick
  const lucky = lk.slice().sort((a, b) => a.pity - b.pity || byTime(a, b))[0] || null;
  const slow = lk.slice().sort((a, b) => b.pity - a.pity || byTime(a, b))[0] || null;
  const c4 = {}; fours.filter(r => /resonator/i.test(r.k)).forEach(r => { c4[r.n] = (c4[r.n] || 0) + 1; });
  const fav4 = Object.entries(c4).sort((a, b) => b[1] - a[1])[0] || null;
  // luck on the Featured Resonator banner this year, from the pity and guarantee it had when the year started
  let luck = null;
  const p1 = pools.find(p => p.type === FEATURED_RES);
  if (p1) {
    const inY = p1.rows.filter(r => String(r.t).startsWith(y));
    if (inY.length) {
      let pity = 0, guar = false;
      for (const r of p1.rows) { if (String(r.t).slice(0, 4) >= y) break; pity++; if (r.q === 5) { pity = 0; guar = r.status === "lost"; } }
      luck = luckPct(inY.length, inY.filter(r => r.q === 5 && r.status !== "lost").length, false, Math.min(HARD5 - 1, pity), guar);
    }
  }
  // the 5-star resonator pulled most this year; with a tie, the latest one
  const c5 = {}; fives.filter(r => /resonator/i.test(r.k)).forEach(r => { const x = c5[r.n] = c5[r.n] || { n: r.n, c: 0 }; x.c++; x.t = r.t; });
  const most = Object.values(c5).sort((a, b) => b.c - a.c || (a.t < b.t ? 1 : -1))[0] || null;
  let top = null;
  if (y === srvNow().slice(0, 4)) try { Object.values(gradedCtx()).forEach(x => { if (!top || x.use > top.use) top = x; }); } catch (e) { }
  const ach = achList().filter(a => a.on && String(a.date).startsWith(y));
  const size = WRAP_SIZE.find(s => rows.length >= s[0])[1];
  return { y, rows, n: rows.length, paid: rows.filter(r => !FREE_POOLS.includes(r.type)).length, fives, fours, most, won: fifty.filter(f => f.status === "won").length, lost: fifty.filter(f => f.status === "lost").length,
    fifty, best, byMonth, bigDay, lucky, slow, fav4, luck, top, ach, title: (luck != null ? (luckWord(luck) === "Average" ? "Steady" : luckWord(luck)) + " " : "") + size,
    avg: lk.length ? lk.reduce((a, f) => a + f.pity, 0) / lk.length : null };
}
function renderWrap(fresh) {
  const box = $("exBody"), Y = wrapYears();
  if (!Y.length) { box.innerHTML = `<div class="panel"><p class="note" style="margin:0">No pulls yet: your year in review appears once the tracker has your Convene history.</p></div>`; return; }
  if (!Y.includes(ex.y)) ex.y = Y.includes(srvNow().slice(0, 4)) ? srvNow().slice(0, 4) : Y[0];
  const S = wrapStats(ex.y), me = profCur(), cArt = S.most ? artsOf(S.most.n).sp || "" : "";
  achFlag("wrapped");
  const days = Math.round(S.paid * 160 / 60);
  const card = (cls, head, body) => `<div class="wr-card ${cls}"><div class="wr-h">${head}</div>${body}</div>`;
  const hero = (r, lbl, sub) => r ? `<div class="wr-hero">${portrait(r.n) ? `<img src="${esc(portrait(r.n))}" alt="">` : ""}<div class="wr-hero-t"><b>${esc(r.n)}</b><span>${lbl}</span><small>${sub}</small></div></div>` : `<p class="note">${S.fives.length ? `This year's 5${STAR} pulls were added by hand, so their pity isn't known.` : `No 5${STAR} this year.`}</p>`;
  const mMax = Math.max(1, ...S.byMonth), mTop = S.byMonth.indexOf(Math.max(...S.byMonth));
  const cards = [
    card("wide haul", `Your 5${STAR} haul<span class="wr-n wr-num">${S.fives.length}</span>`,
      S.fives.length ? `<div class="wr-avs">${S.fives.map(f => avatar(f.n, 5, { pity: f.pity, spark: f.status === "won", title: `${f.n}\n${f.t}\n${pityLbl(f)}${f.status === "lost" ? DOT + "lost 50/50" : f.status === "won" ? DOT + "won 50/50" : ""}` })).join("")}</div>
        ${S.avg != null ? `<p class="wr-foot">A 5${STAR} every <b class="wr-num">${S.avg.toFixed(1)}</b> pulls on average</p>` : ""}` : `<p class="note">No 5${STAR} this year yet.</p>`),
    card("luck", "Luckiest pull", hero(S.lucky, S.lucky ? `at pity <b>${S.lucky.pity}</b>` : "", S.lucky ? esc(ymd(S.lucky.t)) : "")),
    card("slow", "Longest wait", hero(S.slow, S.slow ? `at pity <b>${S.slow.pity}</b>` : "", S.slow ? esc(ymd(S.slow.t)) : "")),
    card("coin", "Your 50/50s", S.fifty.length ? `<div class="wr-big"><span class="t-good wr-num">${S.won}</span><i>won</i><span class="t-bad wr-num">${S.lost}</span><i>lost</i></div>
      <div class="wr-coins">${S.fifty.map((f, i) => `<i class="${f.status}" style="--i:${i}" data-tip="${esc(f.n + DOT + (f.status === "won" ? "won" : "lost") + DOT + ymd(f.t))}"></i>`).join("")}</div>
      <p class="wr-foot">Longest win streak: <b>${S.best}</b></p>` : `<p class="note">No 50/50s this year.</p>`),
    card("wide month", "Busiest month", `<div class="wr-bars">${S.byMonth.map((v, i) => `<div class="wr-bar${i === mTop && v ? " top" : ""}" data-tip="${esc(MON[i] + DOT + fmt(v) + " pulls")}"><i style="--h:${(v / mMax * 100).toFixed(1)}%;--i:${i}"></i><span>${MON[i].slice(0, 1)}</span></div>`).join("")}</div>
      <p class="wr-foot">${S.byMonth[mTop] ? `<b>${MON[mTop]}</b> with ${fmt(S.byMonth[mTop])} pulls` : ""}${S.bigDay ? `${DOT}biggest day <b>${esc(ymd(S.bigDay[0]))}</b> (${fmt(S.bigDay[1])})` : ""}</p>`),
    card("pct", "Your luck", S.luck != null ? `<div class="wr-pct"><b class="wr-num">${Math.round(S.luck * 100)}%</b><span>luckier than other players on the Featured Resonator banner this year</span></div>
      <div class="track"><i style="width:${(S.luck * 100).toFixed(1)}%"></i></div><p class="wr-foot"><b>${luckWord(S.luck)}</b>${qi("Out of every player who made the same Featured Resonator pulls this year, starting from the pity you had on January 1, the share who got fewer featured 5" + STAR + "s than you. From the official odds.")}</p>`
      : `<p class="note">No Featured Resonator pulls this year.</p>`),
    S.fav4 ? card(S.top ? "fav" : "wide fav", `Most loyal 4${STAR}`, hero({ n: S.fav4[0] }, `came home <b>${S.fav4[1]}</b> time${S.fav4[1] === 1 ? "" : "s"}`, "")) : "",
    S.top ? card("build", "Best-built right now", hero({ n: S.top.I.name }, `echoes graded <b>${gradeOf(S.top.use)[0]}</b>`, `${gPct(S.top.use)}% of ideal`)) : "",
    card("wide achw", `Achievements this year<span class="wr-n wr-num">${S.ach.length}</span>`, S.ach.length ? `<div class="wr-badges">${S.ach.slice(0, 8).map(a => achBadge(a, true)).join("")}</div>` : `<p class="note">None yet this year.</p>`)
  ].join("");
  box.innerHTML = `<div class="wr-top">${Y.length > 1 ? `<div class="pills" id="wrYears">${Y.map(y => `<button class="pill${y === ex.y ? " on" : ""}" data-wy="${y}">${y}</button>`).join("")}</div>` : "<span></span>"}
      <button class="btn-pri" id="wrPng" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12"/><path d="m7 10 5 5 5-5"/><path d="M5 21h14"/></svg>Save as picture</button></div>
    <div class="wr-cover${cArt ? " art" : ""}" style="--ec:${cArt && EL_COLOR[elOf(S.most.n)] || "#8d7bff"}">
      ${cArt ? `<img class="wr-sp" style="${spF(S.most.n)}" src="${esc(cArt)}" alt="">` : ""}<div class="wr-glow"></div>
      <div class="wr-cover-t"><span class="wr-kick">WuWa Wrapped</span><h2><span class="wr-num">${S.y}</span></h2><p>${esc(profLabel(me))}${DOT}<b>${esc(S.title)}</b></p>${S.most ? `<button class="wr-fav" type="button" ${gvOk(S.most.n) ? gvAt(S.most.n, "sp") : "disabled"}>${resPic(S.most.n) ? `<img src="${esc(resPic(S.most.n))}" alt="">` : ""}<span><small>${S.most.c > 1 ? "Most pulled" : "Latest 5" + STAR}</small><b>${esc(S.most.n)}${S.most.c > 1 ? " &times;" + S.most.c : ""}</b></span></button>` : ""}</div>
      <div class="wr-stats">
        <div><b class="wr-num">${fmt(S.n)}</b><span>Convenes</span></div>
        <div><b class="wr-num">${fmt(S.paid * 160)}</b><span>Astrites${qi("What those pulls are worth in Astrites (160 each), whatever you paid with. That's about " + fmt(days) + " days of daily activity Astrites.")}</span></div>
        <div><b class="wr-num g">${S.fives.length}</b><span>5${STAR} pulls</span></div>
        <div><b class="wr-num p">${S.fours.length}</b><span>4${STAR} pulls</span></div>
      </div>
    </div>
    <p class="note wr-png-note" id="wrNote"></p>
    <div class="wr-grid">${cards}</div>`;
  if (fresh) { playMotion(box, null); popIn(box.querySelectorAll(".wr-cover, .wr-card")); }
  box.querySelectorAll("[data-wy]").forEach(b => b.onclick = () => { ex.y = b.dataset.wy; renderExtras(true); });
  $("wrPng").onclick = () => wrapPng(S);
  const g = box.querySelector(".wr-grid"); wrFill(g);
  if (!wrFill.ro) wrFill.ro = new ResizeObserver(() => { const x = $("exBody") && $("exBody").querySelector(".wr-grid"); if (x) wrFill(x); });
  wrFill.ro.disconnect(); wrFill.ro.observe(g);
}
// every row of the Wrapped grid ends flush: a card that would leave a gap stretches to the end of its row
function wrFill(g) {
  const n = getComputedStyle(g).gridTemplateColumns.split(" ").filter(Boolean).length || 1;
  let left = n, last = null;
  const span = (c, k) => { c.dataset.sp = k; c.style.gridColumn = "span " + k; };
  [...g.children].forEach(c => {
    const w = Math.min(c.classList.contains("wide") ? 2 : 1, n);
    if (w > left && last) { span(last, +last.dataset.sp + left); left = n; }
    span(c, w); left -= w; last = c;
    if (!left) left = n;
  });
  if (last && left < n) span(last, +last.dataset.sp + left);
}
// the shareable picture: 1080 x 1350, dark in every theme like the build card
async function wrapPng(S) {
  const W = 1080, H = 1350, cv = document.createElement("canvas"); cv.width = W; cv.height = H;
  const ctx = cv.getContext("2d"), F = CARD_FONT, me = profCur();
  const five = S.fives.slice(-18), got = await Promise.all(five.map(f => cardImage(ICONS[f.n] || resPic(f.n))));
  const aSrc = S.most && artsOf(S.most.n).sp, aGot = aSrc ? await cardImage(aSrc) : null;
  if (got.some(r => !r.safe)) { $("wrNote").textContent = "Run the script once more so the pictures are ready for the picture (it saves a copy the page is allowed to export)."; return; }
  const g = ctx.createLinearGradient(0, 0, W, H); g.addColorStop(0, "#0c1020"); g.addColorStop(.55, "#151230"); g.addColorStop(1, "#1d1426");
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  const glow = (x, y, r, c) => { const rg = ctx.createRadialGradient(x, y, 0, x, y, r); rg.addColorStop(0, c); rg.addColorStop(1, "rgba(0,0,0,0)"); ctx.fillStyle = rg; ctx.fillRect(0, 0, W, H); };
  glow(900, 120, 520, "rgba(255,200,60,.22)"); glow(120, 1200, 560, "rgba(170,110,255,.18)");
  if (aGot && aGot.img && aGot.safe) {   // faded out towards the year on the left and the stats below
    const aw = 860, ah = aw * aGot.img.height / aGot.img.width, a = document.createElement("canvas"); a.width = aw; a.height = 500;
    const c = a.getContext("2d"), f = (SP_FACE[nameKey(S.most.n)] || 38) / 100;
    c.drawImage(aGot.img, 0, 215 - ah * f, aw, ah); c.globalCompositeOperation = "destination-in";
    [[0, 0, aw * .55, 0, 0, 1], [0, 300, 0, 500, 1, 0]].forEach(([x0, y0, x1, y1, o0, o1]) => { const m = c.createLinearGradient(x0, y0, x1, y1); m.addColorStop(0, `rgba(0,0,0,${o0})`); m.addColorStop(1, `rgba(0,0,0,${o1})`); c.fillStyle = m; c.fillRect(0, 0, aw, 500); });
    ctx.drawImage(a, W - aw + 90, 0);
    ctx.shadowColor = "rgba(8,8,20,.8)"; ctx.shadowBlur = 22;
  }
  ctx.textBaseline = "alphabetic"; ctx.fillStyle = "#ffd25a"; ctx.font = `800 30px ${F}`;
  ctx.fillText("WUWA WRAPPED", 72, 118);
  ctx.fillStyle = "#fff"; ctx.font = `900 190px ${F}`; ctx.fillText(S.y, 64, 300);
  ctx.font = `600 36px ${F}`; ctx.fillStyle = "rgba(255,255,255,.75)"; ctx.fillText(profLabel(me), 72, 362);
  ctx.font = `800 36px ${F}`; const tw = ctx.measureText(S.title).width;
  ctx.fillStyle = "rgba(255,210,90,.16)"; rRect(ctx, 72, 392, tw + 48, 60, 30); ctx.fill();
  ctx.fillStyle = "#ffd25a"; ctx.fillText(S.title, 96, 434); ctx.shadowBlur = 0;
  const stats = [[fmt(S.n), "Convenes"], [fmt(S.paid * 160), "Astrites"], [String(S.fives.length), "5\u2726 pulls"],
    [S.fifty.length ? S.won + " - " + S.lost : "-", "50/50 won - lost"], [S.luck != null ? Math.round(S.luck * 100) + "%" : "-", "luckier than others"], [S.lucky ? String(S.lucky.pity) : "-", "luckiest pity"]];
  stats.forEach(([v, l], i) => {
    const x = 72 + (i % 3) * 320, y = 520 + Math.floor(i / 3) * 190;
    ctx.fillStyle = "rgba(255,255,255,.06)"; rRect(ctx, x, y, 296, 160, 22); ctx.fill();
    ctx.fillStyle = i === 2 ? "#ffd25a" : "#fff"; ctx.font = `800 ${v.length > 7 ? 50 : 62}px ${F}`; ctx.fillText(v, x + 28, y + 88);
    ctx.fillStyle = "rgba(255,255,255,.62)"; ctx.font = `600 26px ${F}`; ctx.fillText(l, x + 28, y + 130);
  });
  ctx.fillStyle = "rgba(255,255,255,.85)"; ctx.font = `800 30px ${F}`; ctx.fillText(!five.length ? "No 5\u2726 this year" : S.fives.length > five.length ? "Your 5\u2726 haul (latest " + five.length + " of " + S.fives.length + ")" : "Your 5\u2726 haul", 72, 958);
  five.forEach((f, i) => {
    const s = 96, x = 72 + (i % 9) * 106, y = 990 + Math.floor(i / 9) * 128, im = got[i] && got[i].img;
    ctx.save(); ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, s / 2, 0, Math.PI * 2); ctx.closePath();
    ctx.fillStyle = "#2a2440"; ctx.fill(); ctx.clip(); if (im) ctx.drawImage(im, x, y, s, s); ctx.restore();
    ctx.lineWidth = 4; ctx.strokeStyle = f.status === "lost" ? "rgba(255,255,255,.35)" : "#ffd25a"; ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, s / 2 - 2, 0, Math.PI * 2); ctx.stroke();
    if (f.pity == null) return;
    const t = String(f.pity); ctx.font = `800 22px ${F}`; const bw = ctx.measureText(t).width + 18;
    ctx.fillStyle = f.pity <= 40 ? "#3fae6a" : f.pity <= 65 ? "#c79a1c" : "#c8503c"; rRect(ctx, x + s - bw + 6, y + s - 26, bw, 30, 15); ctx.fill();
    ctx.fillStyle = "#fff"; ctx.fillText(t, x + s - bw + 15, y + s - 4);
  });
  ctx.fillStyle = "rgba(255,255,255,.45)"; ctx.font = `600 24px ${F}`; ctx.fillText("WuWa Companion", 72, H - 56);
  try {
    cv.toBlob(blob => {
      if (!blob) return;
      const a = document.createElement("a"); a.href = URL.createObjectURL(blob); a.download = "WuWa Wrapped " + S.y + ".png";
      document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    }, "image/png");
    $("wrNote").textContent = "";
  } catch (err) { $("wrNote").textContent = "The browser blocked the export: run the script once more so the pictures are ready."; }
}
function rRect(ctx, x, y, w, h, r) { ctx.beginPath(); ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r); ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath(); }

// ---------------------------------------------------------------- Convene Simulator: the official odds, play money only
const SIM_B = [[1, "Featured Resonator"], [2, "Featured Weapon"], [3, "Standard Resonator Convene"]];
const sim = { b: 1, feat: "", from: "mine", res: [], hist: [] };
const simShowOn = () => store.get("wuwa.simShow") !== "off";
// every 5-star of a pull, one after another, full screen; then the cards turn over
const sr = { L: [], i: 0, t: 0, k: "" };
function srOpen(L, k) {
  const A = L.filter(r => r.q === 5 && (r.w ? ART[r.n] : artsOf(r.n).sp || bigArt(r.n).src));
  if (!A.length || !simShowOn()) return false;
  sr.L = A; sr.i = 0; sr.k = k;
  const m = $("srModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  srShow(); m.focus({ preventScroll: true });
  return true;
}
function srShow() {
  const r = sr.L[sr.i], a = artsOf(r.n), b = r.w ? { src: ART[r.n], c: "wp" } : a.sp ? { src: a.sp, c: "sp" } : { src: bigArt(r.n).src, c: "po" };
  const how = r.feat === false && sim.b === 1 ? `<span class="sr-c bad">Lost the 50/50</span>` : r.won ? `<span class="sr-c ok">Won the 50/50</span>` : "", el = r.w ? "" : elOf(r.n);
  sr.t = Date.now();
  const m = $("srModal"); m.style.setProperty("--ec", EL_COLOR[el] || "#ffd000");
  $("srBody").innerHTML = `${r.w ? "" : artBack(r.n)}<div class="sr-fl"></div><img class="sr-im ${b.c}" src="${esc(b.src)}" alt="" draggable="false">
    <div class="sr-t"><span class="sr-st">${STAR.repeat(5)}</span><b>${esc(r.n)}</b><span class="sr-cs">${el ? `<span class="sr-c el">${typeIcon(el) ? `<img src="${esc(typeIcon(el))}" alt="">` : ""}${esc(el)}</span>` : ""}<span class="sr-c">Pity ${r.pity}</span>${how}</span></div>
    <div class="sr-go">${sr.L.length > 1 ? `<b>${sr.i + 1} / ${sr.L.length}</b>` : ""}Click to continue</div>`;
}
function srNext(all) {
  const m = $("srModal"); if (m.hidden || m.classList.contains("closing") || Date.now() - sr.t < 350) return;   // a double click on Convene doesn't skip it
  if (!all && sr.i < sr.L.length - 1) { sr.i++; srShow(); return; }
  document.body.classList.remove("noscroll");
  if ($("simStage")) { const y = scrollY; renderConv(false, true); window.scrollTo({ top: y, behavior: "instant" }); const b = $("exBody").querySelector(`[data-sp="${sr.k}"]`); if (b) b.focus({ preventScroll: true }); }
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
$("srModal").addEventListener("click", () => srNext());
document.addEventListener("keydown", e => {
  if ($("srModal").hidden) return;
  if (["Escape", "Enter", " ", "ArrowRight"].includes(e.key)) { if (!e.repeat) srNext(e.key === "Escape"); } else if (e.key !== "Tab") return;
  e.preventDefault(); e.stopImmediatePropagation();
}, true);
window.addEventListener("hashchange", () => { if (!$("srModal").hidden) { $("srModal").hidden = true; document.body.classList.remove("noscroll"); } });
function simReset() {
  const p = sim.from === "mine" ? pools.find(x => x.type === sim.b) : null;
  Object.assign(sim, { pity: p ? Math.min(HARD5 - 1, p.p5) : 0, p4: p ? Math.min(9, p.p4) : 0, guar: !!(p && sim.b === FEATURED_RES && p.guaranteed), n: 0, f5: 0, fw: 0, f4: 0, res: [], hist: [], dbl: 0, tens: 0, multi5: 0 });
  sim.start = { pity: sim.pity, guar: sim.guar };
}
function simPool() {
  const L = liveBanners(sim.b === 3 ? 0 : sim.b), W = Object.values(weaponTable());
  const feats = uniqNames(L.flatMap(b => arr(b.five))), up4 = uniqNames(L.flatMap(b => arr(b.four)));
  if (!feats.includes(sim.feat)) sim.feat = feats[0] || "";
  const histW4 = uniqNames(allRows.filter(r => r.q === 4 && !/resonator/i.test(r.k)).map(r => r.n));
  const w4 = histW4.length ? histW4 : W.filter(w => w.q === 4).map(w => w.n), w3 = W.filter(w => w.q === 3).map(w => w.n);
  return { feats, up4, all4: sim.b === 2 ? w4 : FOUR_STAR_RES.concat(w4), w3: w3.length ? w3 : ["3" + STAR + " weapon"] };
}
function simOne(P) {
  sim.pity++; sim.p4++; sim.n++;
  if (Math.random() < rate5(sim.pity)) {
    let n, feat = sim.b !== 3; const fair = sim.b === 1 && !sim.guar;
    if (sim.b === 1) { if (sim.guar || Math.random() < .5) { n = sim.feat || "Featured 5" + STAR; sim.guar = false; } else { n = pickOne(STANDARD_5); feat = false; sim.guar = true; } }
    else if (sim.b === 2) n = sim.feat || "Featured weapon";
    else n = pickOne(STANDARD_5);
    const r = { n, q: 5, pity: sim.pity, feat, won: fair && feat, w: sim.b === 2, no: sim.n };
    sim.f5++; if (feat || sim.b === 3) sim.fw++; sim.hist.push(r); sim.pity = 0; sim.p4 = 0;
    if (r.pity <= 10) achFlag("simLucky");
    return r;
  }
  if (sim.p4 >= 10 || Math.random() < .06) {
    const n = P.up4.length && Math.random() < .5 ? pickOne(P.up4) : pickOne(P.all4);
    sim.p4 = 0; sim.f4++;
    return { n, q: 4, w: !FOUR_STAR_RES.includes(n), no: sim.n };
  }
  return { n: pickOne(P.w3), q: 3, w: true, no: sim.n };
}
const simTens = () => { try { return Object.assign({ t: 0, d: 0, best: 0 }, JSON.parse(store.get("wuwa.simTens") || "{}")); } catch (e) { return { t: 0, d: 0, best: 0 }; } };
const MULTI_WORD = ["", "", "Double", "Triple", "Quadruple", "Quintuple", "Sextuple", "Septuple", "Octuple", "Nonuple", "Decuple"];
// one ten-pull's results: counts a double (or more) and the featured-then-standard order
function simTen(ten, T) {
  const F5 = ten.filter(r => r.q === 5), f = F5.length;
  const both = f >= 2 && sim.b === 1 && F5.some((r, i) => r.feat && F5.slice(i + 1).some(x => !x.feat));
  T.t++; sim.tens = (sim.tens || 0) + 1;
  if (f >= 2) { T.d++; sim.dbl = (sim.dbl || 0) + 1; T.best = Math.max(T.best || 0, f); achFlag("simDbl"); if (f >= 3) achFlag("simTri"); if (f >= 4) achFlag("simQuad"); }
  if (both) achFlag("simBoth");
  if (f >= 2 && f >= sim.multi5) { sim.multi5 = f; sim.both = sim.both || both; }
}
function simPull(k) {
  const P = simPool(), out = [], T = simTens();
  sim.multi5 = 0; sim.both = false;
  if (k === "until") {
    // ten at a time, like in the game, until the ten-pull that brings the one you want
    const want = () => out.some(r => r.q === 5 && (r.feat || sim.b === 3));
    for (let i = 0; i < 2 * HARD5 / 10 + 1 && !want(); i++) { const ten = []; for (let j = 0; j < 10; j++) ten.push(simOne(P)); out.push(...ten); simTen(ten, T); }
    sim.res = out.filter(r => r.q >= 4).slice(-20); sim.until = out.length;
  } else {
    for (let i = 0; i < k; i++) out.push(simOne(P)); sim.res = out; sim.until = 0;
    if (k === 10) simTen(out, T);
  }
  store.set("wuwa.simTens", JSON.stringify(T));
  renderConv(false, !srOpen(sim.res, String(k)));
}
function renderConv(fresh, reveal) {
  const box = $("exBody"), P = simPool();
  const key = sim.b + "|" + sim.from + "|" + allRows.length;   // a new banner, start or pull history starts over
  if (sim.key !== key) { sim.key = key; simReset(); }
  const lp = sim.n ? luckPct(sim.n, sim.fw, sim.b !== FEATURED_RES, sim.start.pity, sim.start.guar, true) : null;
  const tile = (l, v, c, sub) => `<div class="tile"><span class="l">${l}</span><b class="v${c ? " " + c : ""}${/^[d,./% -]+$/.test(v) ? "" : " txt"}">${v}</b>${sub ? `<span class="s">${sub}</span>` : ""}</div>`;
  const fiveWord = sim.b === 3 ? "5" + STAR : "featured 5" + STAR;
  const help = "Play money only: nothing here touches your pulls, pity or Astrites.\n\nThe same odds as the game's Convene rules: 0.8% a pull for a 5" + STAR + " (1.8% on average with soft pity, one by pull 80), 6% for a 4" + STAR + " (one every 10 pulls at most), and on the Featured Resonator banner a 50/50 for the featured one, guaranteed after a loss. Half the 4" + STAR + "s are the banner's featured ones.";
  const card = (r, i) => `<div class="sim-card q${r.q}${r.feat === false && r.q === 5 ? " off" : ""}" style="--i:${i}">
      <div class="sim-in"><div class="sim-back"><span>${STAR}</span></div>
        <div class="sim-front">${portrait(r.n) ? `<img class="${r.w ? "wp" : ""}" src="${esc(portrait(r.n))}" alt="" loading="lazy">` : `<span class="sim-ph">${STAR}</span>`}
          <div class="sim-cap"><span class="sim-st">${STAR.repeat(r.q)}</span><b>${esc(r.n)}</b>${r.q === 5 ? `<small>pity ${r.pity}${r.q === 5 && r.feat === false ? DOT + "lost 50/50" : ""}</small>` : ""}</div></div></div></div>`;
  const best = sim.res.reduce((a, r) => Math.max(a, r.q), 0);
  box.innerHTML = `<div class="panel sim-panel">
    <div class="panel-head"><h2 class="hq">Convene Simulator${qi(help)}</h2>
      <div class="sim-opts">${csel('id="simB" aria-label="Banner"', SIM_B.map(([v, l]) => [String(v), l]), String(sim.b), { cls: "sim-dd" })}
        ${sim.b !== 3 && P.feats.length > 1 ? csel('id="simF" aria-label="Featured"', P.feats.map(n => [n, n]), sim.feat, { cls: "sim-dd", icon: v => ICONS[v] || resPic(v) }) : ""}
        <div class="pills" id="simFrom">${[["mine", "Your pity"], ["fresh", "From 0"]].map(([v, l]) => `<button class="pill${sim.from === v ? " on" : ""}" data-sf="${v}">${l}</button>`).join("")}</div>
        <button type="button" class="sw sr-sw" role="switch" aria-checked="${simShowOn()}" id="simShow" data-tip="Show each 5${STAR}'s art full screen before the cards"><i></i><span>5${STAR} art</span></button></div></div>
    <div class="sim-stage${reveal && best === 5 ? " gold" : reveal && best === 4 ? " purple" : ""}" id="simStage">
      ${sim.res.length ? `${sim.until ? `<p class="sim-sum">It took <b>${sim.until / 10}</b> ten-pull${sim.until === 10 ? "" : "s"} (${fmt(sim.until)} pulls, ${fmt(sim.until * 160)} Astrites). The 4${STAR} and 5${STAR} ones:</p>` : ""}
        ${reveal && sim.multi5 ? `<div class="sim-dbl" style="--d:${(260 + sim.res.length * 110 + 300) / 1000}s"><span>${STAR.repeat(sim.multi5)}</span>${MULTI_WORD[sim.multi5]} 5${STAR}!${sim.both ? `<small>Next 5${STAR} guaranteed</small>` : ""}</div>` : ""}
        <div class="sim-cards${sim.res.length < 5 ? " few" : ""}${reveal ? " flip" : " shown"}" style="--n:${Math.min(5, sim.res.length)}">${sim.res.map(card).join("")}</div>`
      : `<div class="sim-empty"><span>${STAR}</span><p>Pick a banner and Convene. Your real pity is the starting point unless you pick From 0.</p></div>`}
    </div>
    <div class="sim-btns"><button class="btn-sm" type="button" data-sp="1">Convene &times;1</button><button class="btn-pri" type="button" data-sp="10">Convene &times;10</button>
      <button class="btn-sm" type="button" data-sp="until">Until a ${fiveWord}</button><span class="sim-gap"></span><button class="btn-sm" type="button" data-sp="reset">Start over</button></div>
    <div class="sim-tiles" style="--c:${sim.b === 1 ? 4 : 3}">${tile("Convenes", fmt(sim.n), "", fmt(sim.n * 160) + " Astrites")}${(() => { const T = simTens(); return tile("Double 5" + STAR + qi("Ten-pulls with two or more 5" + STAR + "s: " + sim.dbl + " of " + sim.tens + " this session.\n\nAll-time here: " + T.d + " of " + fmt(T.t) + " ten-pulls" + (T.best > 2 ? ", best " + T.best + " in one" : "") + ".\n\nOver many pulls about 1 ten-pull in 170 has two or more (0.6%). From low pity it's about 1 in 360; near soft pity about 1 in 20."), String(sim.dbl || 0), sim.dbl ? "g" : ""); })()}${tile(sim.b === 3 ? "5" + STAR : "Featured 5" + STAR, String(sim.fw), "g")}
      ${sim.b === 1 ? tile("Lost 50/50s", String(sim.f5 - sim.fw)) : ""}${tile("4" + STAR, String(sim.f4), "p")}${tile("5" + STAR + " pity", sim.pity + "/" + HARD5)}
      ${sim.b === 1 ? tile("Next 5" + STAR, sim.guar ? "Guaranteed" : "50/50") : ""}${tile("Luckier than" + qi("Out of every player who made these same pulls from the same pity, the share who'd get fewer " + fiveWord + "s, from the official odds."), lp == null ? "-" : Math.round(lp * 100) + "%")}</div>
    ${sim.hist.length ? `<h3 class="pn-h">This session's 5${STAR}s${sim.hist.length > 40 ? `<small class="sim-more">latest 40 of ${fmt(sim.hist.length)}</small>` : ""}</h3><div class="sim-hist">${sim.hist.slice(-40).map(r => `<span class="sim-h${r.feat || sim.b === 3 ? "" : " off"}">${ICONS[r.n] || resPic(r.n) ? `<img src="${esc(ICONS[r.n] || resPic(r.n))}" alt="">` : ""}<b>${esc(r.n)}</b><small>pull ${r.no}${DOT}pity ${r.pity}</small></span>`).join("")}</div>` : ""}
  </div>`;
  if (fresh) popIn(box.querySelectorAll(".sim-panel"));
  if (reveal) {
    const cs = box.querySelector(".sim-cards");
    if (cs && !REDUCED) { cs.onclick = () => cs.classList.add("shown"); setTimeout(() => cs.classList.add("shown"), 260 + sim.res.length * 110 + 700); }
    else if (cs) cs.classList.add("shown");
  }
  box.querySelectorAll("[data-sp]").forEach(b => b.onclick = () => {
    const k = b.dataset.sp, y0 = b.getBoundingClientRect().top;
    if (k === "reset") { simReset(); renderConv(false); } else simPull(k === "until" ? k : +k);
    const nb = $("exBody").querySelector(`[data-sp="${k}"]`);
    if (nb && $("srModal").hidden) { const dy = nb.getBoundingClientRect().top - y0; if (Math.abs(dy) > .5) window.scrollTo({ top: scrollY + dy, behavior: "instant" }); nb.focus({ preventScroll: true }); }
  });
  $("simShow").onclick = () => { const on = !simShowOn(); store.set("wuwa.simShow", on ? "on" : "off"); $("simShow").setAttribute("aria-checked", on); };
  box.querySelectorAll("[data-sf]").forEach(b => b.onclick = () => { if (sim.from === b.dataset.sf) return; sim.from = b.dataset.sf; renderConv(false); });
}
$("exBody").addEventListener("change", e => {
  if (e.target.id === "simB") { sim.b = +e.target.value; renderConv(false); }
  else if (e.target.id === "simF") { sim.feat = e.target.value; simReset(); renderConv(false); }
});

// ---------------------------------------------------------------- Achievements: worked out from your pulls, collection, builds and teams
const ACH_ICON = {
  pull: '<path d="M12 2.5c.8 4.4 4.1 7.7 8.5 8.5-4.4.8-7.7 4.1-8.5 8.5-.8-4.4-4.1-7.7-8.5-8.5 4.4-.8 7.7-4.1 8.5-8.5Z"/>',
  luck: '<path d="M12 12c-2.6-1-4.6-3.2-4.6-5.4A2.6 2.6 0 0 1 12 5a2.6 2.6 0 0 1 4.6 1.6c0 2.2-2 4.4-4.6 5.4Zm0 0c1 2.6 3.2 4.6 5.4 4.6A2.6 2.6 0 0 0 19 12a2.6 2.6 0 0 0-1.6-4.6M12 12c-1 2.6-3.2 4.6-5.4 4.6A2.6 2.6 0 0 1 5 12a2.6 2.6 0 0 1 1.6-4.6M12 12v9.5" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>',
  sad: '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="9" cy="10" r="1.3"/><circle cx="15" cy="10" r="1.3"/><path d="M8.5 16.2c2-1.8 5-1.8 7 0" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
  crown: '<path d="M3.5 8 8 11.5 12 5l4 6.5L20.5 8 19 18H5Z"/>',
  echo: '<path d="M12 2.5 20.5 7v10L12 21.5 3.5 17V7Z" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 7.5 16 10v4.5L12 17l-4-2.5V10Z"/>',
  team: '<circle cx="8.5" cy="8" r="3"/><circle cx="16" cy="9" r="2.5"/><path d="M3 19c.5-3.3 2.8-5 5.5-5s5 1.7 5.5 5Zm11.5 0c-.2-1.6-.8-2.9-1.7-3.8.8-.6 1.6-.8 2.4-.8 2.3 0 4 1.5 4.3 4.6Z"/>',
  spark: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M5.6 5.6l2.8 2.8M15.6 15.6l2.8 2.8M18.4 5.6l-2.8 2.8M8.4 15.6l-2.8 2.8" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>'
};
const ACH_TIERS = ["bronze", "silver", "gold", "prism"];
const achSeen = () => { try { return JSON.parse(store.get("wuwa.achSeen") || "[]"); } catch (e) { return []; } };
const achDates = () => { try { return JSON.parse(store.get("wuwa.achDates") || "{}"); } catch (e) { return {}; } };
const achFlags = () => { try { return JSON.parse(store.get("wuwa.achFlags") || "{}"); } catch (e) { return {}; } };
function achFlag(k) { const f = achFlags(); if (f[k]) return; f[k] = srvNow().slice(0, 10); store.set("wuwa.achFlags", JSON.stringify(f)); }
function achList() {
  const A = [], rows = allRows.slice().sort(byTime), D = achDates(), FL = achFlags();
  const add = (id, ic, tier, t, d, on, prog, date, secret) => A.push({ id, ic, tier, t, d, on: !!on, prog, date: on ? date || D[id] || "" : "", secret: !!secret });
  const nth = k => rows[k - 1] ? rows[k - 1].t : "";
  [[1, "First Ripple", "Make your first Convene", 0], [100, "Rising Tide", "Make 100 Convenes", 0], [1000, "Tidal Surge", "Make 1,000 Convenes", 1], [3000, "Ocean of Astrite", "Make 3,000 Convenes (480,000 Astrites)", 2]]
    .forEach(([n, t, d, tier]) => add("pull" + n, "pull", tier, t, d, rows.length >= n, [rows.length, n], nth(n)));
  const fives = rows.filter(r => r.q === 5);
  [[1, "Golden Glimmer", "Pull your first 5" + STAR, 0], [10, "Golden Hoard", "Pull 10 5" + STAR + "s", 1], [30, "Sun Collector", "Pull 30 5" + STAR + "s", 2]]
    .forEach(([n, t, d, tier]) => add("five" + n, "pull", tier, t, d, fives.length >= n, [fives.length, n], fives[n - 1] && fives[n - 1].t));
  const lk = pk(fives).filter(f => !FREE_POOLS.includes(f.type));   // the free selector's pick (always pity 1) isn't luck
  const early = lk.find(f => f.pity <= 10), one = lk.find(f => f.pity === 1), wire = lk.find(f => f.pity >= HARD5 - 1);
  add("early", "luck", 1, "Early Bird", "Pull a 5" + STAR + " within 10 pulls of the last one", early, null, early && early.t);
  add("single", "luck", 3, "Miracle Pull", "Pull a 5" + STAR + " on the very first pull after the last one", one, null, one && one.t, true);
  add("wire", "sad", 0, "Down to the Wire", "Pull a 5" + STAR + " at pity " + (HARD5 - 1) + " or later", wire, null, wire && wire.t);
  // several 5-stars in one ten-pull (its ten rows share a time on the same banner)
  const tens = [];
  pools.forEach(p => {
    const n = {}; p.rows.forEach(r => { n[r.t] = (n[r.t] || 0) + 1; });
    const g = {}; p.fives.forEach(f => { if (n[f.t] >= 10) (g[f.t] = g[f.t] || []).push(f); });
    Object.entries(g).forEach(([t, F]) => tens.push({ t, type: p.type, F: F.sort((a, b) => a.idx - b.idx) }));
  });
  tens.sort((a, b) => a.t.localeCompare(b.t));
  const multi = k => tens.find(x => x.F.length >= k);
  const m2 = multi(2), m3 = multi(3), m4 = multi(4);
  add("double", "luck", 2, "Double Gold", "Pull two 5" + STAR + "s in one ten-pull", m2, null, m2 && m2.t);
  add("triple", "luck", 3, "Triple Crown", "Pull three 5" + STAR + "s in one ten-pull", m3, null, m3 && m3.t, true);
  add("quad", "luck", 3, "Starfall", "Pull four or more 5" + STAR + "s in one ten-pull", m4, null, m4 && m4.t, true);
  // the good order: the featured one first, then a lost 50/50, so the next 5-star is guaranteed
  const both = tens.find(x => x.type === FEATURED_RES && x.F.some((f, i) => (f.status === "won" || f.status === "guaranteed" || f.status === "guar") && x.F.slice(i + 1).some(g => g.status === "lost")));
  add("both", "luck", 2, "Best of Both", "In one ten-pull, get the featured 5" + STAR + " and then a standard one: your next 5" + STAR + " is guaranteed", both, null, both && both.t);
  const fifty = pools.filter(p => p.type === FEATURED_RES).flatMap(p => p.fives).filter(f => f.status === "won" || f.status === "lost");
  const streak = (k, n) => { let s = 0; for (const f of fifty) { s = f.status === k ? s + 1 : 0; if (s >= n) return f; } return null; };
  const w3 = streak("won", 3), w5 = streak("won", 5), l3 = streak("lost", 2), won1 = fifty.find(f => f.status === "won");
  add("won1", "luck", 0, "Heads!", "Win a 50/50", won1, null, won1 && won1.t);
  add("won3", "luck", 1, "Coin Whisperer", "Win three 50/50s in a row", w3, null, w3 && w3.t);
  add("won5", "luck", 3, "Can't Lose", "Win five 50/50s in a row", w5, null, w5 && w5.t);
  add("lost2", "sad", 0, "Not Again", "Lose two 50/50s in a row", l3, null, l3 && l3.t);
  const lp = poolLuck(pools.find(p => p.type === FEATURED_RES));
  add("blessed", "luck", 3, "Blessed by the Tides", "Be luckier than 90% of players on the Featured Resonator banner", lp != null && lp >= .9, lp != null ? [Math.round(lp * 100), 90] : null);
  add("cursed", "sad", 1, "Storm-Cursed", "Be luckier than fewer than 10% of players on the Featured Resonator banner", lp != null && lp < .1, null, "", true);
  // collection
  const items = collItems(), res5 = items.filter(x => !x.weapon && x.q === 5 && x.count > 0 && !(x.free && x.k !== roverKey(roverEls()[0])));
  const s6 = items.find(x => !x.weapon && !x.free && x.count >= 7), r5 = items.find(x => x.weapon && x.q === 5 && x.count > 0 && wRank(x) >= 5);
  add("s6", "crown", 3, "Full Resonance", "Unlock a resonator's whole Resonance Chain (S6)", s6);
  add("r5", "crown", 2, "Perfect Refinement", "Refine a 5" + STAR + " weapon to R5", r5);
  [[10, "Growing Roster", 1], [25, "Grand Roster", 2]].forEach(([n, t, tier]) => add("roster" + n, "crown", tier, t, "Own " + n + " 5" + STAR + " resonators", res5.length >= n, [res5.length, n]));
  const els = new Set(res5.map(x => x.free ? "" : elOf(x.name)).filter(Boolean));
  add("six", "crown", 2, "Six Elements", "Own a 5" + STAR + " resonator of every element", els.size >= 6, [els.size, 6]);
  // builds and echoes
  let B = {}; try { B = buildCtx(); } catch (e) { }
  const full = Object.values(B).filter(x => x.b.echoes.every(q => q.echo && q.subs.some(s => s.k)));
  add("build1", "echo", 0, "Echo Crafter", "Fill in all five echoes on a build", full.length >= 1, [full.length, 1]);
  add("build10", "echo", 2, "Master Tuner", "Fill in all five echoes on 10 builds", full.length >= 10, [full.length, 10]);
  const div = Object.values(B).some(x => x.GR.some(g => g && g[0] === "Divine"));
  add("divine", "echo", 3, "Divine Echo", "Have an echo graded Divine", div);
  const cvTop = Math.max(0, ...Object.values(B).map(x => x.b.echoes.reduce((a, q) => a + echoCV(q), 0)));
  add("cv200", "echo", 2, "Crit Lord", "Reach 200 Crit Value across one build's echoes", cvTop >= 200, [Math.round(cvTop), 200]);
  // teams and the rest
  let ready = 0; try { const own = ownedRes(); ready = uniqTeams(allTeams().map(t => fitTeam(t, own)).filter(t => !t.miss.length)).length; } catch (e) { }
  add("team5", "team", 0, "Team Player", "Be able to make 5 recommended teams", ready >= 5, [ready, 5]);
  add("team20", "team", 2, "Strategist", "Be able to make 20 recommended teams", ready >= 20, [ready, 20]);
  const codes = rcList();
  add("codes", "spark", 0, "Code Breaker", "Redeem every code that works right now", codes.length && !rcUnclaimed() && codes.every(x => rcUsed.has(x.c)));
  add("wrapped", "spark", 0, "Looking Back", "Open WuWa Wrapped", FL.wrapped, null, FL.wrapped);
  add("simDbl", "spark", 1, "Twin Stars", "Pull two 5" + STAR + "s in one ten-pull in the Convene Simulator", FL.simDbl, null, FL.simDbl);
  add("simTri", "spark", 2, "Triple Practice", "Pull three 5" + STAR + "s in one ten-pull in the Convene Simulator", FL.simTri, null, FL.simTri, true);
  add("simQuad", "spark", 3, "Simulated Starfall", "Pull four or more 5" + STAR + "s in one ten-pull in the Convene Simulator", FL.simQuad, null, FL.simQuad, true);
  add("simBoth", "spark", 1, "Best of Both, Practised", "In the Convene Simulator, get the featured 5" + STAR + " and then a standard one in one ten-pull", FL.simBoth, null, FL.simBoth);
  add("simLucky", "spark", 1, "Practice Run", "Pull a 5" + STAR + " within 10 pulls in the Convene Simulator", FL.simLucky, null, FL.simLucky, true);
  // the day something without a pull date was first seen
  let ch = false; const today = srvNow().slice(0, 10);
  A.forEach(a => { if (a.on && !a.date) { a.date = D[a.id] = today; ch = true; } });
  if (ch) store.set("wuwa.achDates", JSON.stringify(D));
  return A;
}
function achBadge(a, small) {
  return `<span class="ach-b ${ACH_TIERS[a.tier]}${a.on ? "" : " off"}${small ? " sm" : ""}"${small ? ` data-tip="${esc(a.t + DOT + a.d)}"` : ""}><svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${a.on || !a.secret ? ACH_ICON[a.ic] : '<text x="12" y="17" text-anchor="middle" font-size="13" font-weight="800">?</text>'}</svg></span>`;
}
const ach = { f: "all" };
function renderAch(fresh) {
  const A = achList(), on = A.filter(a => a.on);
  if (!ach.fresh) { ach.s0 = new Set(achSeen()); ach.fresh = new Set(); }
  on.forEach(a => { if (!ach.s0.has(a.id)) ach.fresh.add(a.id); });
  const box = $("exBody"), seen = { has: id => !ach.fresh.has(id) };
  const list = A.filter(a => ach.f === "all" || (ach.f === "on") === a.on).sort((a, b) => (b.on - a.on) || (a.on ? String(b.date).localeCompare(String(a.date)) : (b.prog ? b.prog[0] / b.prog[1] : 0) - (a.prog ? a.prog[0] / a.prog[1] : 0)));
  const pct = A.length ? on.length / A.length * 100 : 0;
  box.innerHTML = `<div class="panel ach-panel">
    <div class="panel-head"><h2 class="hq">Achievements${qi("Worked out from your pulls, Collection, builds and teams, so they unlock by themselves. Pull achievements are dated by the pull that earned them; the rest by the day the app first saw them.")}</h2>
      <div class="pills" id="achF">${[["all", "All"], ["on", "Unlocked"], ["off", "Locked"]].map(([v, l]) => `<button class="pill${ach.f === v ? " on" : ""}" data-af="${v}">${l}</button>`).join("")}</div></div>
    <div class="ach-sum"><b class="wr-num">${on.length}</b><span>of ${A.length} unlocked</span><div class="track"><i style="width:${pct.toFixed(1)}%"></i></div></div>
    <div class="ach-grid">${list.map(a => { const hid = a.secret && !a.on;
      return `<div class="ach-card${a.on ? "" : " off"}${a.on && !seen.has(a.id) ? " new" : ""}">${achBadge(a)}
        <div class="ach-t"><b>${hid ? "Secret achievement" : esc(a.t)}</b><span>${hid ? "Keep playing to find out" : esc(a.d)}</span>
          ${a.on ? `<small>${a.date ? "Unlocked " + esc(ymd(a.date)) : "Unlocked"}</small>` : a.prog && !hid ? `<div class="ach-prog"><div class="track"><i style="width:${Math.min(100, a.prog[0] / a.prog[1] * 100).toFixed(1)}%"></i></div><small>${fmt(Math.min(a.prog[0], a.prog[1]))} / ${fmt(a.prog[1])}</small></div>` : ""}</div>
        ${a.on && !seen.has(a.id) ? `<span class="ach-new">New</span>` : ""}</div>`; }).join("")}</div></div>`;
  if (fresh) { playMotion(box, null); popIn(box.querySelectorAll(".ach-card")); }
  box.querySelectorAll("[data-af]").forEach(b => b.onclick = () => { ach.f = b.dataset.af; renderAch(true); });
  store.set("wuwa.achSeen", JSON.stringify(on.map(a => a.id)));
}
// a dot on Extras (and on the Achievements tab) while something new is unlocked
let _achT = 0;
function achDot() {
  clearTimeout(_achT);
  _achT = setTimeout(() => {
    let n = 0; try { const s = new Set(achSeen()); n = achList().filter(a => a.on && !s.has(a.id)).length; } catch (e) { }
    if (state.view === "extras" && ex.t === "ach") n = 0;
    navDot.ach = n > 0; navDots();
    const p = $("exTabs") && $("exTabs").querySelector('[data-t="ach"]'); if (p) p.classList.toggle("dot", n > 0);
  }, 400);
}
$("exTabs").querySelectorAll(".pill").forEach(b => b.onclick = () => exGo(b.dataset.t));
// ---------- the top bar: Home and three groups (Convene, Resonators, Community). Each group opens a menu of its pages,
// so new pages go into a menu and the bar never grows. Pages keep their own addresses (#tracker, #echoes/best...).
// the game's Echo icon (the wiki's, as a data: URL so it works as a mask from file://): takes the text colour like the line icons;
// the gem until it has been fetched
let echoIcSet = "";
const ECHO_I = () => { const u = DATA && DATA.echoIc; if (!u) return NI(NAV_IC.rare);
  if (echoIcSet !== u) { echoIcSet = u; document.documentElement.style.setProperty("--ic-echo", `url("${u}")`); }
  return '<i class="ic-echo" aria-hidden="true"></i>'; };
const NI = p => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
const NAV_IC = {
  tracker: '<path d="M4 19.5V5M4 19.5h16"/><path d="m7.5 15 3.5-4 3 2.5 5-6"/>',
  planner: '<rect x="4" y="2.5" width="16" height="19" rx="2"/><path d="M8 7h8M8 12h.01M12 12h.01M16 12h.01M8 16.5h.01M12 16.5h.01M16 16.5h.01"/>',
  sim: '<path d="M12 3.5c.6 3.6 2.9 5.9 6.5 6.5-3.6.6-5.9 2.9-6.5 6.5-.6-3.6-2.9-5.9-6.5-6.5 3.6-.6 5.9-2.9 6.5-6.5Z"/><path d="M19 15.5c.25 1.5 1 2.25 2.5 2.5-1.5.25-2.25 1-2.5 2.5-.25-1.5-1-2.25-2.5-2.5 1.5-.25 2.25-1 2.5-2.5Z"/>',
  wrap: '<rect x="3.5" y="8.5" width="17" height="12" rx="1.5"/><path d="M2.5 8.5h19M12 8.5v12"/><path d="M12 8.5C10 4 6 4 6.5 6.5S12 8.5 12 8.5ZM12 8.5c2-4.5 6-4.5 5.5-2S12 8.5 12 8.5Z"/>',
  collection: '<rect x="3" y="3" width="7.5" height="7.5" rx="1.5"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="1.5"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="1.5"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="1.5"/>',
  matrix: '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><rect x="14" y="14" width="6" height="6" rx="1"/>',
  teams: '<circle cx="8" cy="9" r="4"/><circle cx="16" cy="9" r="4"/><circle cx="12" cy="15.5" r="4"/>',
  ach: '<circle cx="12" cy="9" r="5.5"/><path d="m8.5 13.5-1.5 7.5 5-2.5 5 2.5-1.5-7.5"/>',
  best: '<path d="M8 21h8M12 17v4"/><path d="M7 4h10v5a5 5 0 0 1-10 0Z"/><path d="M7 6H4.5v1.5A3.5 3.5 0 0 0 8 11M17 6h2.5v1.5A3.5 3.5 0 0 1 16 11"/>',
  rare: '<path d="M6.5 3.5h11l3.5 5-9 12-9-12Z"/><path d="M3 8.5h18M9.5 3.5 8 8.5l4 12 4-12-1.5-5"/>',
  swap: '<path d="M4 8h13.5M14 4.5 17.5 8 14 11.5M20 16H6.5M10 12.5 6.5 16l3.5 3.5"/>',
  find: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>',
  plan: '<rect x="5" y="4" width="14" height="17.5" rx="2"/><path d="M9 4V2.5h6V4M8.5 12l2.3 2.3 4.7-4.6M8.5 17.5h7"/>',
  td: '<path d="M12 2.5 20.5 7v10L12 21.5 3.5 17V7Z"/><path d="M12 7.5 16 10v4.5L12 17l-4-2.5V10Z"/>',
  tune: '<path d="M5 3.5v17M12 3.5v17M19 3.5v17"/><circle cx="5" cy="14" r="2.2" fill="var(--card)"/><circle cx="12" cy="8" r="2.2" fill="var(--card)"/><circle cx="19" cy="15.5" r="2.2" fill="var(--card)"/>',
  lb: '<path d="M8 21h8M12 17v4"/><path d="M7 4h10v5a5 5 0 0 1-10 0Z"/><path d="M7 6H4.5v1.5A3.5 3.5 0 0 0 8 11M17 6h2.5v1.5A3.5 3.5 0 0 1 16 11"/>',
  lbx: '<path d="M4 20.5h16"/><rect x="4.5" y="12" width="4" height="8.5" rx="1"/><rect x="10" y="7" width="4" height="13.5" rx="1"/><rect x="15.5" y="14.5" width="4" height="6" rx="1"/>',
  friends: '<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.6-3.2 2.9-5 5.5-5s4.9 1.8 5.5 5"/><circle cx="17" cy="9" r="2.6"/><path d="M15.8 14.6c2.4-.3 4.3 1.2 4.8 4.4"/>'
};
const ecLbl = t => { const b = $("ecTabs") && $("ecTabs").querySelector(`[data-t="${t}"]`); return b ? b.textContent : t; };
const exOn = t => () => state.view === "extras" && ex.t === t;
const ecOn = t => () => state.view === "echoes" && ecTab.t === t;
const NAV_GROUPS = {
  convene: { label: "Convene", cols: [["", [
    { go: "#tracker", t: "Pull Tracker", d: "Pity, luck and every pull", ic: "tracker", on: () => state.view === "tracker" },
    { go: "#planner", t: "Pull Planner", d: "Plan your Astrites, see your odds", ic: "planner", on: () => state.view === "planner" },
    { go: "#extras/sim", t: "Convene Simulator", d: "Pull for free with the real odds", ic: "sim", on: exOn("sim") },
    { go: "#extras/wrap", t: "WuWa Wrapped", d: "Your year of pulls and luck", ic: "wrap", on: exOn("wrap") }]]] },
  res: { label: "Resonators", cols: [
    ["", [
      { go: "#collection", t: "Collection", d: "Your resonators and weapons", ic: "collection", on: () => state.view === "collection" || state.view === "build" },
      { go: "#teams", t: "Teams", d: "Who to build next, and your teams", ic: "teams", on: () => state.view === "teams" },
      { go: "#matrix", t: "Endstate Matrix", d: "Teams for this phase's bosses", ic: "matrix", on: () => state.view === "matrix" },
      { go: "#extras/ach", t: "Achievements", d: "Milestones you've unlocked", ic: "ach", on: exOn("ach"), dot: () => navDot.ach }]]] },
  ec: { label: "Echoes", cols: [
    ["", [
      { go: "#echoes/swap", t: () => ecLbl("swap"), d: "Is that echo an upgrade?", ic: "swap", on: ecOn("swap") },
      { go: "#echoes/find", t: () => ecLbl("find"), d: "Better echoes you already own", ic: "find", on: ecOn("find") },
      { go: "#echoes/rare", t: () => ecLbl("rare"), d: "Your rarest echo rolls", ic: "echo", on: ecOn("rare") },
      { go: "#echoes/best", t: () => ecLbl("best"), d: "Every build graded", ic: "best", on: ecOn("best") },
      { go: "#echoes/td", t: () => ecLbl("td"), d: "What to feed the Transducer", ic: "td", on: ecOn("td") },
      { go: "#echoes/bag", t: "Bag", d: "Echoes you aren't wearing", ic: "bag", on: ecOn("bag"), n: () => BAG.length },
      { go: "#echoes/plan", t: () => ecLbl("plan"), d: "What the game locks or discards", ic: "plan", on: ecOn("plan") },
      { go: "#extras/tune", t: "Tuning Simulator", d: "Tune echoes for free", ic: "tune", on: exOn("tune") }]]] },
  com: { label: "Community", cols: [["", [
    { go: "#leaderboard", t: "Leaderboard", d: "Builds and echoes, ranked", ic: "lbx", on: () => state.view === "leaderboard" },
    { act: () => openOl(), t: "Friends", d: "Add friends and answer requests", ic: "friends", on: () => false, n: () => navDot.fr, hot: true }]]] }
};
// which group the page you're on belongs to (its link is underlined)
function navGroupOf() {
  const v = state.view;
  if (v === "tracker" || v === "planner") return "convene";
  if (v === "extras") return ex.t === "sim" || ex.t === "wrap" ? "convene" : ex.t === "tune" ? "ec" : "res";
  if (v === "echoes") return "ec";
  if (v === "collection" || v === "build" || v === "teams" || v === "matrix") return "res";
  if (v === "leaderboard") return "com";
  return "home";
}
function navMark() {
  const g = navGroupOf();
  document.querySelectorAll(".nav a[data-nav]").forEach(a => a.classList.toggle("on", a.dataset.nav === g));
  gtabsSync();
}
// page tabs: under a page's title, the other pages of its menu, so they're one click away (the Echoes page has its own)
function gtabsHtml(g) {
  const G = NAV_GROUPS[g]; if (!G) return "";
  const L = G.cols.flatMap(c => c[1]).filter(x => x.go); if (L.length < 2) return "";
  const val = v => typeof v === "function" ? v() : v;
  // the Bag is its own button on the right, as on the Echoes page
  const bag = L.find(x => x.ic === "bag"), bagHtml = bag ? `<button type="button" class="ec-bag${bag.on() ? " on" : ""}" data-go="${bag.go}"><span class="ec-bag-i">${BAG_SVG}</span>Bag<b class="ec-bag-n">${val(bag.n) || ""}</b></button>` : "";
  return L.filter(x => x !== bag).map(x => { const on = x.on(), n = x.n ? val(x.n) : 0;
    return `<button type="button" class="pill${on ? " on" : ""}" data-go="${x.go}"${on ? ' aria-current="page"' : ""}><span class="pill-ic">${x.ic === "bag" ? BAG_SVG : x.ic === "echo" ? ECHO_I() : NI(NAV_IC[x.ic])}</span>${esc(val(x.t))}${n ? `<b class="gt-n">${n}</b>` : ""}${x.dot && x.dot() ? '<i class="gt-d"></i>' : ""}</button>`; }).join("") + bagHtml;
}
function gtabsSync() {
  const v = state.view, el = document.querySelector(`#view-${v} .gtabs`); if (!el) return;
  const h = gtabsHtml(navGroupOf()); if (el._h !== h) { el._h = h; el.innerHTML = h; } el.hidden = !h;
}
document.addEventListener("click", e => {
  const b = e.target.closest(".gtabs [data-go]"); if (!b) return;
  if (b.classList.contains("on")) { scrollTo({ top: 0, behavior: REDUCED ? "auto" : "smooth" }); return; }
  location.hash = b.dataset.go;
});
// little dots on a group while something inside is new (an achievement, a friend request)
var navDot = { ach: false, fr: 0 };   // var: the profile button sets it before this line runs
function navDots() {
  const set = (g, on) => { const a = document.querySelector(`.nav a[data-nav="${g}"]`); if (a) a.classList.toggle("upd", !!on); };
  set("res", navDot.ach); set("com", navDot.fr > 0);
}
var navPop = { g: "", by: "", t: 0 };
function navMenuHtml(g) {
  const G = NAV_GROUPS[g]; let i = 0;
  const val = v => typeof v === "function" ? v() : v;
  const item = x => {
    const n = x.n ? val(x.n) : 0, on = x.on();
    return `<button type="button" class="np-r${on ? " on" : ""}" role="menuitem" style="--i:${i++}" ${x.go ? `data-go="${x.go}"` : `data-act="${g}:${esc(val(x.t))}"`}${on ? ' aria-current="page"' : ""}>
      <span class="np-ic">${x.ic === "bag" ? BAG_SVG : x.ic === "echo" ? ECHO_I() : NI(NAV_IC[x.ic])}</span>
      <span class="np-tx"><b>${esc(val(x.t))}${x.dot && x.dot() ? '<i class="np-d"></i>' : ""}</b><small>${esc(x.d)}</small></span>
      ${n ? `<em class="np-n${x.hot ? " hot" : ""}">${n}</em>` : ""}</button>`;
  };
  return `<div class="np-cols${G.cols.length > 1 ? " two" : ""}">${G.cols.map(([h, L]) => `<div class="np-col">${h ? `<div class="np-h">${h}</div>` : ""}${L.map(item).join("")}</div>`).join("")}</div>`;
}
function navOpen(a, by) {
  const pop = $("navPop"), g = a.dataset.nav; clearTimeout(navPop.t);
  if (navPop.g && navPop.g !== g) { const o = document.querySelector(`.nav a[data-nav="${navPop.g}"]`); if (o) { o.classList.remove("dd-open"); o.setAttribute("aria-expanded", "false"); } }
  const same = navPop.g === g && pop.classList.contains("open");
  navPop.g = g; navPop.by = by === "hover" && same ? navPop.by : by;
  if (!same) {
    pop.innerHTML = navMenuHtml(g); pop.classList.toggle("wide", !!NAV_GROUPS[g].wide); pop.setAttribute("aria-label", NAV_GROUPS[g].label);
    if (!REDUCED) replayClass(pop, "fresh");
  }
  const r = a.getBoundingClientRect();
  pop.style.top = Math.round(r.bottom + 6) + "px";
  pop.style.maxHeight = Math.max(200, innerHeight - r.bottom - 18) + "px";
  pop.style.left = Math.round(Math.max(8, Math.min(innerWidth - pop.offsetWidth - 8, r.left + r.width / 2 - pop.offsetWidth / 2))) + "px";
  pop.classList.add("open"); a.classList.add("dd-open"); a.setAttribute("aria-expanded", "true");
}
function navClose(d = 140) {
  clearTimeout(navPop.t);
  navPop.t = setTimeout(() => {
    $("navPop").classList.remove("open");
    document.querySelectorAll(".nav a.dd-open").forEach(a => { a.classList.remove("dd-open"); a.setAttribute("aria-expanded", "false"); });
    navPop.g = ""; navPop.by = "";
  }, d);
}
(() => {
  const pop = $("navPop"), FINE = matchMedia("(hover:hover) and (pointer:fine)");
  document.querySelectorAll(".nav a[data-grp]").forEach(a => {
    a.setAttribute("aria-haspopup", "menu"); a.setAttribute("aria-expanded", "false"); a.setAttribute("role", "button");
    a.addEventListener("mouseenter", () => { if (FINE.matches) navOpen(a, "hover"); });
    a.addEventListener("mouseleave", () => { if (navPop.by === "hover") navClose(); });
    a.addEventListener("click", e => {
      e.preventDefault();
      const open = pop.classList.contains("open") && navPop.g === a.dataset.nav;
      if (open && navPop.by === "click") { navClose(0); return; }
      navOpen(a, "click");
      if (e.detail === 0) { const f = pop.querySelector(".np-r"); if (f) f.focus(); }   // opened from the keyboard
    });
    a.addEventListener("keydown", e => {
      if (e.key === "ArrowDown") { e.preventDefault(); navOpen(a, "click"); const f = pop.querySelector(".np-r"); if (f) f.focus(); }
      else if (e.key === "Escape") navClose(0);
    });
  });
  pop.addEventListener("mouseenter", () => clearTimeout(navPop.t));
  pop.addEventListener("mouseleave", () => { if (navPop.by === "hover") navClose(); });
  pop.addEventListener("keydown", e => {
    const L = [...pop.querySelectorAll(".np-r")], i = L.indexOf(document.activeElement);
    if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); L[(i + (e.key === "ArrowDown" ? 1 : L.length - 1)) % L.length].focus(); }
    else if (e.key === "Escape" || e.key === "Tab") {
      const a = document.querySelector(`.nav a[data-nav="${navPop.g}"]`); navClose(0); if (a) a.focus(); if (e.key === "Tab") e.preventDefault();
    }
  });
  pop.addEventListener("focusout", e => { if (e.relatedTarget && !pop.contains(e.relatedTarget) && !e.relatedTarget.closest(".nav a[data-grp]")) navClose(0); });
  pop.addEventListener("click", e => {
    const b = e.target.closest(".np-r"); if (!b) return;
    navClose(0);
    if (b.dataset.act) { const [g, t] = b.dataset.act.split(":"); const x = NAV_GROUPS[g].cols.flatMap(c => c[1]).find(y => (typeof y.t === "function" ? y.t() : y.t) === t); if (x) x.act(); return; }
    if (location.hash === b.dataset.go) { scrollTo({ top: 0, behavior: REDUCED ? "auto" : "smooth" }); return; }
    location.hash = b.dataset.go;
  });
  document.addEventListener("pointerdown", e => { if (pop.classList.contains("open") && !pop.contains(e.target) && !e.target.closest(".nav a[data-grp]")) navClose(0); });
  addEventListener("scroll", () => { if (pop.classList.contains("open") && navPop.by === "hover") navClose(0); }, { passive: true });
  addEventListener("resize", () => { if (pop.classList.contains("open")) navClose(0); });
})();
