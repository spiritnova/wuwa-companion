// ================================================================== echo tuning simulator (just for fun)
// Odds are the ones Kuro publishes: each tune picks one of the 13 substats not already on the echo, all equally likely,
// and its value with these chances (in %, lowest value first). Crit has its own: the three lowest values are by far the
// most common, the top two only 3% each.
const ROLL_ODDS = {
  crit: [23.3333, 23.3333, 23.3333, 8, 8, 8, 3, 3],
  atkF: [6.7961, 52.4272, 37.8641, 2.9126],
  defF: [14.5631, 44.6602, 32.0388, 8.7379],
  other: [6.7961, 7.7670, 20.3883, 24.2718, 17.4757, 14.5631, 5.8252, 2.9126]
};
const rollOdds = k => k === "cr" || k === "cd" ? ROLL_ODDS.crit : ROLL_ODDS[k] || ROLL_ODDS.other;
const rollIdx = (k, v) => { const R = ROLLS[k]; if (!R) return -1; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return bi; };
// how much a roll counts, from how rare it is: the lowest value 50%, up to 100% for the top one, by the share of rolls it beats
const rollCredit = (k, v) => {
  const i = rollIdx(k, v); if (i < 0 || !(v > 0)) return 0;
  const o = rollOdds(k), below = o.slice(0, i).reduce((a, x) => a + x, 0), most = o.slice(0, o.length - 1).reduce((a, x) => a + x, 0);
  return .5 + .5 * below / most;
};
const expCredit = k => { const o = rollOdds(k), t = o.reduce((a, x) => a + x, 0); return ROLLS[k].reduce((a, x, i) => a + rollCredit(k, x) * o[i], 0) / t; };
const SIM = { last: null, busy: false, token: 0, stats: { n: 0, dc: 0, best: 0, top: 0 } };
try { Object.assign(SIM.stats, JSON.parse(localStorage.getItem("wuwa.sim") || "{}")); } catch (e) { }
function simSave() { try { localStorage.setItem("wuwa.sim", JSON.stringify(SIM.stats)); } catch (e) { } }
function simPick(w) { let r = Math.random() * w.reduce((a, b) => a + b, 0); for (let i = 0; i < w.length; i++) { r -= w[i]; if (r < 0) return i; } return w.length - 1; }
function simRoll() {
  const pool = SUBS.map(x => x[0]), out = [];
  for (let n = 0; n < 5; n++) {
    const k = pool.splice(Math.floor(Math.random() * pool.length), 1)[0], r = ROLLS[k];
    const i = simPick(rollOdds(k));
    out.push({ k, i, v: r[i], L: r.length });
  }
  return out;
}
const simTier = s => { const o = rollOdds(s.k), p = o.slice(s.i).reduce((a, x) => a + x, 0) / o.reduce((a, x) => a + x, 0); return p <= .1 ? 3 : p <= .34 ? 2 : s.i > 0 ? 1 : 0; };   // by how rare a roll this good is
const simVal = s => /%$/.test(STAT_LABEL[s.k] || "") ? s.v.toFixed(1) + "%" : String(s.v);
const simCV = list => list.reduce((a, s) => a + (s.k === "cr" ? 2 * s.v : s.k === "cd" ? s.v : 0), 0);
// rarity in general: 1 in how many tuned echoes rolls values this good or better on all five substats, each on its own odds
// (crit's included: its top values are rarer than most). Which stats it got doesn't count: any five are equally likely.
const simRarity = list => {
  let p = 1; list.forEach(x => { const o = rollOdds(x.k); p *= o.slice(x.i).reduce((a, y) => a + y, 0) / o.reduce((a, y) => a + y, 0); });
  return { n: 1 / p, k: list.length, dc: list.some(x => x.k === "cr") && list.some(x => x.k === "cd") };
};
const simChip = r => rarChip(r);   // the same chip as everywhere else
function simRowHtml(s, n) {
  const lv = `<span class="lv">+${(n + 1) * 5}</span>`;
  if (!s) return `<div class="sim-row empty" data-n="${n}">${lv}<span class="k">Locked</span><span class="v">&mdash;</span><span class="pips">${"<i></i>".repeat(8)}</span></div>`;
  const pips = Array.from({ length: s.L }, (_, j) => `<i${j <= s.i ? ` class="on"` : ""}></i>`).join("");
  return `<div class="sim-row t${simTier(s)}${s.k === "cr" || s.k === "cd" ? " crit" : ""}" data-n="${n}">${lv}<span class="k">${esc(STAT_LABEL[s.k].replace(/ %$/, ""))}</span><span class="v">${simVal(s)}</span><span class="pips">${pips}</span></div>`;
}
function simSideHtml(list) {
  const st = SIM.stats, cv = list ? simCV(list) : 0, r = list ? simRarity(list) : null;
  const rk = !list ? `<span class="note">Press Tune to roll an echo.</span>`
    : `${simChip(r)}<span class="note">1 in ${fmtOdds(r.n)} echoes</span>`;
  return `<div class="sim-cv"><span class="num">${cv.toFixed(1)}</span><span class="what">Crit Value</span></div>
    <div class="sim-rk">${rk}</div>
    <div class="kv"><span>Echoes tuned</span><b>${st.n.toLocaleString("en-US")}</b></div>
    <div class="kv"><span>Tuners used</span><b>${(st.n * 50).toLocaleString("en-US")}</b></div>
    <div class="kv"><span>Double crits</span><b>${st.dc.toLocaleString("en-US")}${st.n ? ` (${(st.dc / st.n * 100).toFixed(1)}%)` : ""}</b></div>
    <div class="kv"><span>Top rolls</span><b>${st.top.toLocaleString("en-US")}</b></div>
    <div class="kv g"><span>Best Crit Value</span><b>${st.best.toFixed(1)}</b></div>`;
}
function renderSim() {
  const box = $("ecSim"); if (!box) return;
  SIM.token++; SIM.busy = false;
  const list = SIM.last;
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Echo Tuning Simulator${qi("Just for fun: rolls a +25 echo's five substats, like tuning it in game.\n\nOdds are the ones the game publishes:\n- Each substat is one of the 13 that isn't on the echo yet, all equally likely (Crit Rate and Crit DMG together: about 13% of echoes).\n- Values come in fixed steps. Crit Rate and Crit DMG land on one of their three lowest values 70% of the time, and on each of the top two only 3%. Other stats are most often in the middle, with the top value about 3% (flat DEF 9%).\n\nThe rarity chip uses the same tiers as the Echoes pages: how many tuned echoes it takes to roll values this good on all five substats. Which stats it got doesn't count, since any five are equally likely.\n\nCrit Value = Crit Rate x 2 + Crit DMG. The bars show which step each value rolled; gold is the top roll.")}</h2>
    <div class="sim-btns"><button class="btn-sm" data-simreset>Reset stats</button><button class="btn-pri sim-tune" data-tune>${DATA && DATA.items && DATA.items.tun ? `<img class="sim-tun" src="${esc(DATA.items.tun)}" alt="">` : ""}<span>Tune</span></button></div></div>
    <div class="sim"><div class="sim-echo">${[0, 1, 2, 3, 4].map(n => simRowHtml(list && list[n], n)).join("")}</div><div class="sim-side">${simSideHtml(list)}</div></div>`;
  renderSimTop();
}
// your top 10: the rarest echoes rolled here (by the rarity chip), kept between visits; rarer ones push the rest out
const simFromTop = e => e.s.filter(([k, i]) => ROLLS[k] && ROLLS[k][i] != null).map(([k, i]) => ({ k, i, v: ROLLS[k][i], L: ROLLS[k].length }));
function simTopAdd(list) {
  const st = SIM.stats, r = simRarity(list); if (!r) return -1;
  const e = { s: list.map(x => [x.k, x.i]), n: r.n, cv: +simCV(list).toFixed(1), at: st.n };
  st.top10 = (st.top10 || []).concat([e]).sort((a, b) => b.n - a.n || b.cv - a.cv).slice(0, 10);
  return st.top10.indexOf(e);
}
if (SIM.stats.top10) { SIM.stats.top10 = SIM.stats.top10.filter(e => simFromTop(e).length === 5); SIM.stats.top10.forEach(e => { e.n = simRarity(simFromTop(e)).n; }); SIM.stats.top10.sort((a, b) => b.n - a.n || b.cv - a.cv); }
function renderSimTop(T, hl) {
  const box = $("ecSimTop"); if (!box) return;
  T = T || SIM.stats.top10 || [];
  const help = "The 10 rarest echoes you've tuned here, rarest first, by the same rarity chip as the simulator: how lucky all five rolled values are. A rarer one pushes the 10th out.\n\nClick one to look at it in the simulator again. Reset stats clears this too.";
  const rows = T.map((e, j) => {
    const l = simFromTop(e), r = simRarity(l);
    const subs = l.map(s => `<span class="rk-sub t${simTier(s)}${s.k === "cr" || s.k === "cd" ? " crit" : ""}">${esc(STAT_LABEL[s.k].replace(/ %$/, ""))} <b>${simVal(s)}</b></span>`).join("");
    return `<div class="rk-row${j === hl ? " new" : ""}" role="button" tabindex="0" data-simtop="${j}" title="Show it in the simulator">
      <span class="rk-n">${j + 1}</span><span class="rk-subs">${subs}</span>
      <span class="st-cv"><small>CV</small> <b>${e.cv.toFixed(1)}</b></span>
      <span class="rk-rar">${simChip(r)}<span class="rk-odds"><small>1 in</small> ${fmtOdds(r.n)}</span></span></div>`;
  }).join("");
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Your top 10${qi(help)}</h2><span class="note">${T.length ? T.length + " of 10" : ""}</span></div>
    ${rows ? `<div class="rk-list sim-top">${rows}</div>` : `<div class="empty" style="text-align:center">Your rarest rolls land here. Press Tune to start.</div>`}`;
  if (hl >= 0) { const n = box.querySelector(".rk-row.new"); if (n) popIn([n]); }
}
function simTune() {
  if (SIM.busy) return;
  const list = simRoll(), st = SIM.stats, cv = simCV(list);
  st.n++; if (list.some(s => s.k === "cr") && list.some(s => s.k === "cd")) st.dc++;
  st.top += list.filter(s => s.i === s.L - 1).length; st.best = Math.max(st.best, cv);
  const oldTop = (st.top10 || []).slice(), hi = simTopAdd(list); simSave();
  SIM.last = list; renderSim();
  const box = $("ecSim"), btn = box.querySelector("[data-tune]"), side = box.querySelector(".sim-side");
  if (REDUCED) { renderSimTop(null, hi); return; }
  renderSimTop(oldTop);   // the new one joins the top 10 once it's revealed
  const tok = ++SIM.token; SIM.busy = true; btn.disabled = true; btn.lastChild.textContent = "Tuning...";
  // hide what's coming, then reveal one slot at a time with a quick shuffle of names first
  const rows = [...box.querySelectorAll(".sim-row")], finals = rows.map(r => r.outerHTML);
  rows.forEach((r, n) => r.outerHTML = simRowHtml(null, n));
  const sideHtml = side.innerHTML, cvEl = side.querySelector(".sim-cv .num"), gEl = side.querySelector(".sim-rk");
  cvEl.textContent = "0.0"; if (gEl) gEl.style.visibility = "hidden";
  const names = SUBS.map(x => x[1].replace(/ %$/, ""));
  let run = 0;
  const step = n => {
    if (tok !== SIM.token) return;
    if (n >= 5) {
      SIM.busy = false; btn.disabled = false; btn.lastChild.textContent = "Tune";
      const cvNow = side.querySelector(".sim-cv .num").textContent;
      side.innerHTML = sideHtml;
      tweenText(side.querySelector(".sim-cv .num"), cvNow);
      const g = side.querySelector(".sim-rk"); if (g) replayClass(g, "pop");
      renderSimTop(null, hi);
      return;
    }
    const row = box.querySelector(`.sim-row[data-n="${n}"]`);
    row.classList.remove("empty"); row.classList.add("spin");
    const k = row.querySelector(".k"), t0 = performance.now();
    const shuffle = () => {
      if (tok !== SIM.token) return;
      if (performance.now() - t0 < 320) { k.textContent = names[(run++ * 7 + n) % names.length]; setTimeout(shuffle, 55); return; }
      const tmp = document.createElement("div"); tmp.innerHTML = finals[n];
      const fin = tmp.firstElementChild; row.replaceWith(fin); replayClass(fin, "hit");
      const part = list.slice(0, n + 1), el = side.querySelector(".sim-cv .num"), from = el.textContent;
      el.textContent = simCV(part).toFixed(1); tweenText(el, from);
      setTimeout(() => step(n + 1), 140);
    };
    shuffle();
  };
  step(0);
}
function renderEchoes() {
  renderEchoKit(); renderEchoStats(); renderEchoCard("A"); renderEchoCard("B"); renderEchoOut();
}
// ---------- Echo Plan: the game's Echo Management (Data Bank): for each Sonata set, which main stats it locks or discards
// as new echoes drop. Everyone starts on the app's default plan and its share code; the first change makes it your own,
// kept with the rest of your data (wuwa.echoPlan), and you can put in your own code for others to import.
const EP_STATS = { 4: ["cr", "cd", "atkP", "hpP", "defP", "heal"], 3: [...ELEMENTS.map(e => "el:" + e), "atkP", "hpP", "defP", "er"], 1: ["atkP", "hpP", "defP"] };
const EP_LBL = { cr: "Crit. Rate", cd: "Crit. DMG", atkP: "ATK", hpP: "HP", defP: "DEF", heal: "Healing Bonus", er: "Energy Regen" };
const epLbl = k => EP_LBL[k] || k.slice(3) + " DMG Bonus";
// the app's recommended plan: the owner's own, copied from their saved plan on 2026-12-12
// the recommended plan and its code are the app owner's own, from their account
const EP_OWNER = "Nova";
const EP_OWNER_TIP = `This plan and its code come from ${EP_OWNER}'s own account: ${EP_OWNER} made WuWa Companion. Import the code in game to use the same plan.`;
const EP_DEFAULT = { code: "PEJzpwoESYWI5uBuRDj5", auto: true, sets: {
  "Flower of Tinged Yearning": { on: true, m: { "4:cr": "d", "4:cd": "d", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "l", "4:heal": "l", "3:er": "l", "3:defP": "d", "1:atkP": "l", "1:defP": "l", "1:hpP": "l" } },
  "Flash of Electric Reflection": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:hpP": "d", "4:heal": "d", "4:atkP": "d", "4:defP": "d", "3:el:Glacio": "d", "3:el:Electro": "l", "3:el:Fusion": "d", "3:el:Aero": "d", "3:el:Havoc": "d", "3:hpP": "d", "3:er": "d", "3:defP": "d", "3:el:Spectro": "d", "1:atkP": "l", "1:defP": "d", "1:hpP": "d" } },
  "Heart of Sworn Vigil": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:defP": "d", "4:hpP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Aero": "d", "3:el:Electro": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:defP": "d", "3:hpP": "d", "3:er": "d", "1:atkP": "l", "1:defP": "d", "1:hpP": "d" } },
  "Lamp of Nether Road": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:hpP": "d", "4:heal": "d", "4:atkP": "d", "4:defP": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "l" } },
  "Heart of Evil's Purge": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:defP": "d", "1:hpP": "d" } },
  "Song of Feathered Trace": { on: true, m: { "1:atkP": "l", "1:hpP": "l", "1:defP": "d", "4:cr": "l", "4:cd": "l", "4:hpP": "l", "4:heal": "l", "4:atkP": "d", "4:defP": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "l", "3:atkP": "d", "3:hpP": "l", "3:defP": "d", "3:er": "l" } },
  "Shadow of Shattered Dreams": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d" } },
  "Reel of Spliced Memories": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:hpP": "d", "3:defP": "d", "1:atkP": "l", "1:defP": "d", "1:hpP": "d" } },
  "Wishes of Quiet Snowfall": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "l", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Sound of True Name": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Chromatic Foam": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "l", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Trailblazing Star": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Rite of Gilded Revelation": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "l", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Halo of Starry Radiance": { on: true, m: { "4:defP": "l", "4:heal": "l", "4:cr": "d", "4:cd": "d", "4:atkP": "d", "4:hpP": "d", "3:defP": "l", "3:el:Glacio": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:er": "l", "3:el:Fusion": "l", "1:defP": "l", "1:atkP": "d", "1:hpP": "d" } },
  "Pact of Neonlight Leap": { on: true, m: { "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "l", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Thread of Severed Fate": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "l", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Flamewing's Shadow": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Law of Harmony": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "l", "1:hpP": "d", "1:defP": "d", "1:atkP": "l" } },
  "Crown of Valor": { on: true, m: { "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "l", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Dream of the Lost": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "l", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Flaming Clawprint": { on: true, m: { "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d", "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d" } },
  "Windward Pilgrimage": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "l", "1:defP": "d" } },
  "Gusts of Welkin": { on: true, m: { "1:atkP": "l", "1:hpP": "d", "1:defP": "d", "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d" } },
  "Tidebreaking Courage": { on: true, m: { "4:cd": "l", "4:cr": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "l", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Empyrean Anthem": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "l", "3:el:Fusion": "l", "3:el:Electro": "l", "3:el:Aero": "l", "3:el:Spectro": "l", "3:el:Havoc": "l", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "l", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Midnight Veil": { on: true, m: { "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "l", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "l", "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Eternal Radiance": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "l", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Frosty Resolve": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "l", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Lingering Tunes": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "l", "3:el:Electro": "l", "3:el:Fusion": "l", "3:el:Aero": "l", "3:el:Spectro": "l", "3:el:Havoc": "l", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "l", "1:atkP": "l", "1:defP": "d", "1:hpP": "d" } },
  "Rejuvenating Glow": { on: true, m: { "1:atkP": "l", "1:hpP": "l", "1:defP": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "d", "3:hpP": "l", "3:defP": "d", "3:er": "l", "4:atkP": "d", "4:defP": "d", "4:cr": "l", "4:cd": "l", "4:hpP": "l", "4:heal": "l" } },
  "Havoc Eclipse": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "l", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Celestial Light": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "l", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Void Thunder": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "l", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Molten Rift": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "l", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Moonlit Clouds": { on: true, m: { "3:el:Glacio": "l", "3:el:Fusion": "l", "3:el:Electro": "l", "3:el:Aero": "l", "3:el:Spectro": "l", "3:el:Havoc": "l", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "l", "1:atkP": "l", "1:hpP": "d", "1:defP": "l", "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d" } },
  "Sierra Gale": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "d", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "l", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } },
  "Freezing Frost": { on: true, m: { "4:cr": "l", "4:cd": "l", "4:atkP": "d", "4:hpP": "d", "4:defP": "d", "4:heal": "d", "3:el:Glacio": "l", "3:el:Fusion": "d", "3:el:Electro": "d", "3:el:Aero": "d", "3:el:Spectro": "d", "3:el:Havoc": "d", "3:atkP": "l", "3:hpP": "d", "3:defP": "d", "3:er": "d", "1:atkP": "l", "1:hpP": "d", "1:defP": "d" } } } };
const EP_TIP = "The game's Echo Management, in the Data Bank, locks or discards new echoes as they drop, by their Sonata set and main stat.\n\nEveryone starts on the plan of the app's maker (" + EP_OWNER + "). Press Edit plan to make it your own: like in game, each main stat has a Discard (heart) and a Lock (padlock) button. With neither, the game leaves it alone.";
const EP_CODE_TIP = "Where to find a plan's code: in game, open the Data Bank, go to Echo Management and press Share & Import at the top right. Your plan's code is there to copy.\n\nTo use a code: same place, paste it under Import Plans and press Read Plan Code. It replaces the plan you have in game.";
const EP_DISCARD = '<svg class="epl-dc" viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 20.6S2.8 15.2 2.8 9.1A4.8 4.8 0 0 1 12 6.8a4.8 4.8 0 0 1 9.2 2.3c0 6.1-9.2 11.5-9.2 11.5Z"/><path d="m8.6 16.6 7.8-7.8M11.8 18.4l6.3-6.3" fill="none" stroke="var(--cut,var(--bg))" stroke-width="1.7" stroke-linecap="round"/></svg>';
const EP_LOCK = on => `<svg class="epl-lkic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"${on ? ' fill="currentColor"' : ""}/><path d="${on ? "M8 11V8a4 4 0 0 1 8 0v3" : "M8 11V7.5a4 4 0 0 1 7.7-1.6"}"/>${on ? '<path d="M12 14.5v3" stroke="var(--cut,var(--bg))"/>' : ""}</svg>`;
const epl = { set: store.get("wuwa.planSet") || "", edit: false };
function epMine() { try { const p = JSON.parse(store.get("wuwa.echoPlan") || "null"); return p && p.sets ? p : null; } catch (e) { return null; } }
const epCur = () => epMine() || EP_DEFAULT;
const epSets = () => DATA && DATA.setFx ? Object.keys(DATA.setFx).reverse() : Object.keys(EP_DEFAULT.sets);   // newest first, like the game
// the first change turns the default into your own copy; the default's code is for the default plan, so it isn't kept
function epEdit(fn, hl) {
  const p = epMine() || Object.assign(JSON.parse(JSON.stringify(EP_DEFAULT)), { code: "" });
  fn(p); store.set("wuwa.echoPlan", JSON.stringify(p)); renderEp();
  if (hl) replayClass($("ecPlan").querySelector(hl), "pop");
}
// only the costs that set has echoes in (Shadow of Shattered Dreams is Cost 4 only), like the game
const epCosts = n => { const c = new Set(); for (const x of echoList()) if ((x.s || []).includes(n)) c.add(x.c); return c.size ? [4, 3, 1].filter(k => c.has(k)) : [4, 3, 1]; };
const epSetOf = (p, n) => p.sets[n] || (p.sets[n] = { on: true, m: {} });
function renderEp() {
  const box = $("ecPlan"); if (!box) return;
  const P = epCur(), mine = !!epMine(), sets = epSets(), E = epl.edit;
  // (turning a set's plan on or off only happens in game, so there's no switch for it here; sets with nothing marked are grey)
  const marks = n => P.sets[n] && P.sets[n].m ? Object.keys(P.sets[n].m).length : 0;
  if (!sets.includes(epl.set)) epl.set = sets.find(marks) || sets[0] || "";
  const S = P.sets[epl.set] || { on: false, m: {} }, M = S.m || {};
  const oldList = box.querySelector(".epl-list"), scroll = oldList ? oldList.scrollTop : 0;
  const list = sets.map(n => { const si = setIconSrc(n), k = marks(n);
    return `<div class="epl-set${n === epl.set ? " sel" : ""}${k ? "" : " none"}" role="button" tabindex="0" data-epl-set="${esc(n)}"${k ? "" : ` data-tip="Nothing marked yet"`}>${si ? `<img src="${esc(si)}" alt="">` : `<i class="epl-noic"></i>`}<span class="epl-n">${esc(n)}</span></div>`; }).join("");
  const TIP = { l: "Locked: kept and locked when it drops", d: "Discarded: marked to discard when it drops", "": "Left alone" };
  const tile = (c, k) => { const id = c + ":" + k, v = M[id] || "", el = k.startsWith("el:") ? k.slice(3) : "", ic = el && typeIcon(el);
    const inner = `${ic ? `<img class="el-ico" src="${esc(ic)}" alt="">` : ""}<span>${esc(epLbl(k))}</span><b class="epl-mk">${v === "l" ? EP_LOCK(true) : v === "d" ? EP_DISCARD : ""}</b>`;
    const btns = `<span class="epl-bs"><button type="button" class="epl-b dc${v === "d" ? " on" : ""}" data-epl-mk="${id}|d" aria-pressed="${v === "d"}" data-tip="${v === "d" ? "Discarded: click to undo" : "Discard it"}">${EP_DISCARD}</button>`
      + `<button type="button" class="epl-b lk${v === "l" ? " on" : ""}" data-epl-mk="${id}|l" aria-pressed="${v === "l"}" data-tip="${v === "l" ? "Locked: click to undo" : "Lock it"}">${EP_LOCK(v === "l")}</button></span>`;
    return E ? `<div class="epl-st ed ${v === "l" ? "lk" : v === "d" ? "dc" : ""}" data-epl-st="${id}">${ic ? `<img class="el-ico" src="${esc(ic)}" alt="">` : ""}<span>${esc(epLbl(k))}</span>${btns}</div>`
      : `<div class="epl-st ${v === "l" ? "lk" : v === "d" ? "dc" : ""}" data-tip="${TIP[v]}">${inner}</div>`; };
  const cost = c => `<div class="epl-cost"><div class="epl-ch"><b>Cost ${c}</b>${E ? `<span class="epl-all"><button type="button" class="lnk" data-epl-all="${c}|l">Lock all</button><button type="button" class="lnk" data-epl-all="${c}|d">Discard all</button><button type="button" class="lnk" data-epl-all="${c}|">Clear</button></span>` : ""}</div>
    <div class="epl-grid">${EP_STATS[c].map(k => tile(c, k)).join("")}</div></div>`;
  const code = P.code ? `<span class="epl-cv">${esc(P.code)}</span><button type="button" class="btn-sm epl-copy" data-epl="copy">Copy</button>`
    : `<span class="epl-none">${E ? "" : "No code yet"}</span>${E ? "" : `<button type="button" class="lnk" data-epl="edit">Add yours</button>`}`;
  const si = setIconSrc(epl.set);
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Echo Management Plan${qi(EP_TIP)}</h2>
      <div class="epl-hr"><span class="epl-who${mine ? " mine" : ""}"${mine ? "" : ` data-tip="${esc(EP_OWNER_TIP)}" tabindex="0"`}>${mine ? "Your plan" : esc(EP_OWNER) + "'s plan"}</span>
        ${mine && !E ? `<button type="button" class="lnk" data-epl="reset">Use ${esc(EP_OWNER)}'s plan</button>` : ""}
        <button type="button" class="${E ? "btn-pri" : "btn-sm"} epl-edit" data-epl="edit">${E ? "Done" : "Edit plan"}</button></div></div>
    <div class="epl-top">
      <div class="epl-code"><span class="epl-k">${mine || E ? "Plan code" : esc(EP_OWNER) + "'s code"}${qi(EP_CODE_TIP)}</span>${E ? `<input class="inp epl-inp" type="text" data-epl-code value="${esc(P.code || "")}" placeholder="Paste your plan's code" maxlength="40" spellcheck="false" autocomplete="off">` : code}</div>
      ${E ? `<button type="button" class="sw epl-auto" role="switch" aria-checked="${!!P.auto}" data-epl="auto"><i></i><span>Auto-discard non-5${STAR} echoes</span></button>`
        : `<span class="epl-autov${P.auto ? " on" : ""}">Auto-discard non-5${STAR} echoes <b>${P.auto ? "On" : "Off"}</b></span>`}
    </div>
    <div class="ep">
      <div class="epl-list">${list}</div>
      <div class="epl-plan">
        <div class="epl-ph">${si ? `<img src="${esc(si)}" alt="">` : ""}<b>${esc(epl.set)}</b></div>
        ${epCosts(epl.set).map(cost).join("")}
      </div>
    </div>`;
  const nl = box.querySelector(".epl-list"); if (nl) nl.scrollTop = scroll;
}
function epCopy(b) {
  const t = epCur().code; if (!t) return;
  const done = () => { b.textContent = "Copied"; setTimeout(() => { if (b.isConnected) b.textContent = "Copy"; }, 1500); };
  (navigator.clipboard && navigator.clipboard.writeText ? navigator.clipboard.writeText(t) : Promise.reject()).then(done, () => undoBar("Couldn't copy: select the code and press Ctrl+C", null));
}
$("ecPlan").addEventListener("click", e => {
  const t = e.target; let x;
  if ((x = t.closest("[data-epl-set]"))) { if (x.dataset.eplSet === epl.set) return; epl.set = x.dataset.eplSet; store.set("wuwa.planSet", epl.set); renderEp(); popIn($("ecPlan").querySelectorAll(".epl-ph, .epl-st")); return; }
  if ((x = t.closest("[data-epl-mk]"))) { const [id, m] = x.dataset.eplMk.split("|");
    epEdit(p => { const s = epSetOf(p, epl.set); s.m = s.m || {}; if (s.m[id] === m) delete s.m[id]; else s.m[id] = m; }, `[data-epl-mk="${id}|${m}"]`); return; }
  if ((x = t.closest("[data-epl-all]"))) { const [c, v] = x.dataset.eplAll.split("|");
    epEdit(p => { const s = epSetOf(p, epl.set); s.m = s.m || {}; EP_STATS[c].forEach(k => { if (v) s.m[c + ":" + k] = v; else delete s.m[c + ":" + k]; }); }); return; }
  const a = t.closest("[data-epl]"); if (!a) return;
  const w = a.dataset.epl;
  if (w === "edit") { epl.edit = !epl.edit; renderEp(); if (epl.edit && !epCur().code) { const i = $("ecPlan").querySelector("[data-epl-code]"); if (i) i.focus(); } }
  else if (w === "copy") epCopy(a);
  else if (w === "auto") epEdit(p => { p.auto = !p.auto; });
  else if (w === "reset") { const old = store.get("wuwa.echoPlan"); store.set("wuwa.echoPlan", ""); renderEp(); undoBar("Back on " + EP_OWNER + "'s plan", () => { store.set("wuwa.echoPlan", old); renderEp(); }); }
});
$("ecPlan").addEventListener("keydown", e => { const x = e.target.closest && e.target.closest(".epl-set"); if (x && e.target === x && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); x.click(); } });
// the code is saved as you type, without redrawing (that would take the cursor out of the box)
$("ecPlan").addEventListener("input", e => {
  const i = e.target.closest("[data-epl-code]"); if (!i) return;
  const p = epMine() || Object.assign(JSON.parse(JSON.stringify(EP_DEFAULT)), { code: "" });
  p.code = i.value.trim(); store.set("wuwa.echoPlan", JSON.stringify(p));
  const who = $("ecPlan").querySelector(".epl-who"); if (who) { who.textContent = "Your plan"; who.classList.add("mine"); }
});

// ---------- Echoes page tabs: the Swap Checker, the Rarest Echoes and Best Builds leaderboards, the Tuning Simulator
const ecTab = { t: ["find", "rare", "best", "td", "bag", "plan"].includes(store.get("wuwa.ecTab")) ? store.get("wuwa.ecTab") : "swap" };
const EC_SUB = { swap: "Should you swap an echo? Compares the one a character is wearing with another, using their real stats.",
  find: "Echoes worth trading between your resonators: who gains, who gives up, and how much.",
  rare: "Your echoes ranked: how useful they are to whoever wears them, and how lucky.",
  best: "Your resonators ranked by their five echoes: how useful they are, and how lucky.",
  td: "Which echo to use a Transducer on, the odds it pays off, and what the Coral would buy in pulls instead.",
  bag: "Echoes you own but aren't wearing: add them here and the Swap Finder and Transducer check them too.",
  plan: "Which new echoes the game locks or discards, by Sonata set and main stat. Copy the code into the game, or make the plan your own." };
const EC_POP = { swap: "#ecSwap > *", find: "#ecFind .sf-card, #ecFind .empty", rare: "#ecRare .rk-card, #ecRare .rk-row", best: "#ecBest .rk-card, #ecBest .bb-row", td: "#ecTd .rk-st, #ecTd .td-row", bag: "#ecBag .bd-slotw, #ecBag .bd-edit, #ecBag .empty", plan: "#ecPlan .epl-top, #ecPlan .epl-set, #ecPlan .epl-ph, #ecPlan .epl-st" };
function renderEchoPage() {
  const T = ecTab.t, mT = snapMotion($("ecTabs"));
  $("ecTabs").querySelectorAll(".pill[data-t]").forEach(x => x.classList.toggle("on", x.dataset.t === T));
  playMotion($("ecTabs"), mT);
  $("ecBagBtn").classList.toggle("on", T === "bag"); $("ecBagBtn").querySelector(".ec-bag-n").textContent = BAG.length || "";
  $("ecSwap").hidden = T !== "swap"; $("ecFindBox").hidden = T !== "find"; $("ecRareBox").hidden = T !== "rare"; $("ecBestBox").hidden = T !== "best"; $("ecTdBox").hidden = T !== "td"; $("ecBagBox").hidden = T !== "bag"; $("ecPlanBox").hidden = T !== "plan"; $("ecSub").textContent = EC_SUB[T];
  if (T === "find") renderFind(); else if (T === "rare") renderRare(); else if (T === "best") renderBest(); else if (T === "td") renderTd(); else if (T === "bag") renderBag(); else if (T === "plan") renderEp(); else renderEchoes();
}
function ecGo(t) {
  if (ecTab.t === t) return;
  ecTab.t = t; store.set("wuwa.ecTab", t); renderEchoPage();
  popIn(document.querySelectorAll(EC_POP[t]));
}
$("ecTabs").querySelectorAll(".pill").forEach(b => b.onclick = () => b.dataset.go ? (location.hash = b.dataset.go) : ecGo(b.dataset.t));
$("ecBagBtn").onclick = () => ecGo("bag");

// ---------- swap finder: echoes worth trading between two resonators. Only trades the game allows as they stand: the
// same cost, every Sonata bonus both builds have stays, each main stat recommended for its new wearer, main echoes (the
// first slot) stay put, and two Rover elements never trade. A quick pass grades every echo for everyone on their own stats,
// then the best trades are graded again on the actually swapped builds (their stats move with the trade).
const sf = { mode: store.get("wuwa.sfMode") === "all" ? "all" : "safe", who: "", all: false, hl: "", open: new Set() };
const sfMoveId = x => x.bag != null ? "b" + x.bag + "." + x.s[0].X.key : "";
const SF_TOL = 0.005;   // a build moving less than half a percent counts as staying the same
const SWAP_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M7 4 3 8l4 4"/><path d="M3 8h13"/><path d="m17 20 4-4-4-4"/><path d="M21 16H8"/></svg>';
function sfSearch() {
  const B = gradedCtx(), keys = Object.keys(B), E = [], out = bagMoves(B);
  keys.forEach(key => B[key].b.echoes.forEach((q, i) => { if (i > 0 && B[key].GR[i]) E.push({ key, i, q }); }));
  if (keys.length < 2 || E.length < 2) return { list: out.sort((a, b) => b.tot - a.tot), n: keys.length };
  // quick pass: every movable echo graded for every resonator at once
  const M = {};
  keys.forEach(key => {
    const x = B[key]; M[key] = E.map(() => 0);
    try {
      const fit = adviseEchoes(x.I.name, Object.assign({}, x.b, { echoes: E.map(e => e.q), real: x.b.echoes }), x.kit, x.P);
      E.forEach((e, n) => { const f = fit.find(y => y.i === n); M[key][n] = f && isFinite(f.score) ? f.score : 0; });
    } catch (er) { }
  });
  const cand = [];
  E.forEach((ea, na) => E.forEach((eb, nb) => {
    if (nb <= na || ea.key === eb.key || +ea.q.cost !== +eb.q.cost) return;
    const A = B[ea.key], Z = B[eb.key];
    if (A.rover && Z.rover) return;
    const est = (M[ea.key][nb] - A.GR[ea.i][2] + M[eb.key][na] - Z.GR[eb.i][2]) / 5;
    if (est <= 0.002 || !mainFits(A, eb.q, ea.q) || !mainFits(Z, ea.q, eb.q)) return;
    const nA = A.b.echoes.slice(), nZ = Z.b.echoes.slice(); nA[ea.i] = eb.q; nZ[eb.i] = ea.q;
    if (!sfKeeps(A.b.echoes, nA) || !sfKeeps(Z.b.echoes, nZ) || !sfNoDup(A.b.echoes, nA) || !sfNoDup(Z.b.echoes, nZ)) return;
    cand.push({ ea, eb, est, nA, nZ });
  }));
  cand.sort((a, b) => b.est - a.est);
  // exact pass: both builds graded again after the trade
  cand.slice(0, 160).forEach(c => {
    const A = B[c.ea.key], Z = B[c.eb.key];
    try {
      const bA = Object.assign({}, A.b, { echoes: c.nA }), bZ = Object.assign({}, Z.b, { echoes: c.nZ });
      const GA = echoGrades(buildInfoFor(A.key, bA), bA), GZ = echoGrades(buildInfoFor(Z.key, bZ), bZ);
      const uA = GA.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, uZ = GZ.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5;
      const s1 = { X: A, i: c.ea.i, give: c.ea.q, get: c.eb.q, g0: A.GR[c.ea.i], g1: GA[c.ea.i], u: uA, d: uA - A.use };
      const s2 = { X: Z, i: c.eb.i, give: c.eb.q, get: c.ea.q, g0: Z.GR[c.eb.i], g1: GZ[c.eb.i], u: uZ, d: uZ - Z.use };
      if (s1.d + s2.d > 0.002) out.push({ s: s1.d >= s2.d ? [s1, s2] : [s2, s1], tot: s1.d + s2.d });
    } catch (er) { }
  });
  return { list: out.sort((a, b) => b.tot - a.tot), n: keys.length };
}
function renderFind() {
  const box = $("ecFind"), R = sfSearch(), safe = sf.mode === "safe";
  const inMode = R.list.filter(x => !safe || x.s.every(y => y.d >= -SF_TOL));
  const owners = [...new Map(inMode.flatMap(x => x.s.map(y => [y.X.key, y.X.I]))).entries()].sort((a, b) => a[1].name.localeCompare(b[1].name));
  if (sf.who && !owners.some(([k]) => k === sf.who)) sf.who = "";
  const hlAt = sf.hl ? inMode.findIndex(x => sfMoveId(x) === sf.hl) : -1;
  if (hlAt >= 0) { sf.who = ""; if (hlAt >= 12) sf.all = true; }
  const l = sf.who ? inMode.filter(x => x.s.some(y => y.X.key === sf.who)) : inMode, shown = sf.all ? l : l.slice(0, 12);
  const pc = v => gPct(v) + "%";
  const dl = d => { const v = d * 100; return Math.abs(v) < 0.05 ? ["eq", "&plusmn;0"] : [v > 0 ? "up" : "dn", (v > 0 ? "+" : "&minus;") + (Math.abs(v) < 1 ? Math.abs(v).toFixed(1) : Math.round(Math.abs(v)))]; };
  const ic = q => { const xi = echoByName(q.echo), si = setIconSrc(q.set);
    return `<span class="bd-slot has"${echoTip(q)}>${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>`; };
  const en = q => { const xi = echoByName(q.echo); return bagBlank(q) ? "Empty slot" : esc(xi ? xi.n : "Cost " + q.cost + " echo"); };
  const gr = (g, q) => g ? `<span class="sf-g">${gradePill(g)}<small>${pc(g[2])}</small></span>` : `<span class="sf-g"><small>${q && !bagBlank(q) ? "+" + echoLv(q) : "-"}</small></span>`;
  // an echo row opens to its full stats (dimmed: substats the resonator on that side doesn't use); open rows stay open
  const WT = {}, wantOf = X => !X ? null : WT[X.key] !== undefined ? WT[X.key] : (WT[X.key] = (() => { try { return echoWants(X.I, X.b); } catch (e) { return null; } })());
  const CHEV = '<svg class="sf-chev" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>';
  const det = (q, X, k) => { if (bagBlank(q)) return ["", "", ""]; const on = sf.open.has(k);
    return [` role="button" tabindex="0" aria-expanded="${on}" data-sfo="${esc(k)}"`, CHEV, `<div class="sf-det${on ? " on" : ""}" data-sfd="${esc(k)}"><div>${echoStatsHTML(q, wantOf(X), true)}</div></div>`]; };
  const side = (y, k) => { const [c, t] = dl(y.d), d0 = det(y.give, y.X, k + "|out"), d1 = det(y.get, y.X, k + "|in");
    return `<div class="sf-side">
      <div class="sf-who">${avatar(avName(y.X.I), y.X.I.q)}<span class="sf-nm"><b>${esc(y.X.I.name)}</b><small data-tip="Their build's usefulness: the average of their five echo grades">Build ${pc(y.X.use)} &rarr; ${pc(y.u)}</small></span><span class="sf-d ${c}">${t}</span></div>
      <div class="sf-ec out"${d0[0]}>${ic(y.give)}<span class="sf-en"><small>Gives</small><b>${en(y.give)}</b></span>${gr(y.g0, y.give)}${d0[1]}</div>${d0[2]}
      <div class="sf-ec in"${d1[0]}>${ic(y.get)}<span class="sf-en"><small>Gets</small><b>${en(y.get)}</b></span>${gr(y.g1)}${d1[1]}</div>${d1[2]}</div>`; };
  // a bag move: the resonator on the left, the bag on the right (it gives the echo and gets back the one it replaces)
  const bagCard = (x, a, tt) => { const k = sfMoveId(x), b0 = det(a.get, null, k + "|1|out"), b1 = det(a.give, null, k + "|1|in");
    return `<div class="sf-card${sf.hl && k === sf.hl ? " hl" : ""}" data-sfk="${esc(k)}">${side(a, k + "|0")}
      <div class="sf-mid"><span class="sf-swap bag">${BAG_SVG}</span><b class="sf-tot up">${tt}</b><small>from your bag</small>
        <button class="btn-sm go" data-sfb="${x.bag}|${esc(a.X.key)}|${a.i}" data-tip="Put this echo from your bag on ${esc(a.X.I.name)}. ${bagBlank(a.give) ? "" : "The echo it replaces goes into your bag. "}Stats you typed on their build move by what the change does.">Equip</button></div>
      <div class="sf-side bag">
        <div class="sf-who"><span class="sf-bag">${BAG_SVG}</span><span class="sf-nm"><b>Your bag</b><small>Echoes you aren't wearing</small></span></div>
        <div class="sf-ec out"${b0[0]}>${ic(a.get)}<span class="sf-en"><small>Gives</small><b>${en(a.get)}</b></span>${b0[1]}</div>${b0[2]}
        <div class="sf-ec in"${b1[0]}>${bagBlank(a.give) ? `<span class="bd-slot none"><span class="plus">-</span></span><span class="sf-en"><small>Gets</small><b>Nothing</b></span>` : `${ic(a.give)}<span class="sf-en"><small>Gets</small><b>${en(a.give)}</b></span>${b1[1]}`}</div>${b1[2]}</div></div>`; };
  const cards = shown.map(x => { const [a, b] = x.s, [tc, tt] = dl(x.tot), id = x.s.map(y => y.X.key + "." + y.i).join("~");
    if (x.bag != null) return bagCard(x, a, tt);
    return `<div class="sf-card">${side(a, id + "|0")}
      <div class="sf-mid"><span class="sf-swap">${SWAP_SVG}</span><b class="sf-tot ${tc}">${tt}</b><small>in total</small>
        <button class="btn-sm go" data-sf="${esc(a.X.key)}|${a.i}|${esc(b.X.key)}|${b.i}" data-tip="Trade these two echoes on both builds. Stats you typed on them move by what the trade changes.">Equip swap</button></div>
      ${side(b, id + "|1")}</div>`; }).join("");
  const more = l.length > shown.length ? `<button class="btn-sm rk-more" data-sfall>Show all ${l.length}</button>` : sf.all && l.length > 12 ? `<button class="btn-sm rk-more" data-sfall>Show top 12</button>` : "";
  const filter = owners.length > 1 ? csel('id="sfWho"', [["", "All resonators"], ...owners.map(([k, I]) => [k, I.name])], sf.who,
    { icon: k => k ? ICONS[avName(owners.find(o => o[0] === k)[1])] || "" : "", cls: "rk-who-sel" }) : "";
  const help = "Echoes worth trading between two of your resonators, judged with the same usefulness grade as everywhere else. Each side shows their build's usefulness before and after the trade (the average of their five echo grades) and the grade each of the two echoes gets on them.\n\nOnly trades you can make in the game as your builds stand: the two echoes cost the same, every Sonata bonus both builds have stays (the game counts the same echo only once toward a set, so a trade that doubles one up is left out), each echo's main stat is one recommended for its new wearer, and main echoes (the first slot, whose Echo Skill they use) stay put. Two Rover elements never trade with each other.\n\nNobody loses: neither build drops by more than half a percent. Best overall: the biggest total gain, even when one side gives some up.\n\nEquip swap makes the trade on both builds, and Undo is right there. Echoes in your Bag (its own tab) are checked too, with the same rules: one that would do better on a resonator than an echo they wear shows with your bag on the other side, and equipping it puts the echo it replaces in the bag.\n\nClick an echo to open its full stats under it (open both sides to compare). Substats the resonator on that side doesn't use are dimmed; gold and purple values are high rolls.";
  const empty = R.n < 2 && !BAG.length ? "Fill in echoes on at least two resonators' builds (Collection, then a character) and trades between them show up here."
    : safe && R.list.length ? `No trade helps both sides right now. Best overall has ${R.list.length === 1 ? "one" : R.list.length} where one side gives a little up.`
    : "No trade helps right now: each echo is already on the resonator it suits best, among the ones it could go to.";
  box.innerHTML = `<div class="panel-head ph3"><h2 class="hq">Swap finder${qi(help)}</h2>${segSw("sfMode", [["safe", "Nobody loses"], ["all", "Best overall"]], sf.mode, "data-sfm")}<div class="ev-right"><span class="note">${l.length ? l.length + (l.length === 1 ? " trade" : " trades") : ""}</span>${filter}</div></div>
    ${l.length ? `<div class="sf-list">${cards}</div>${more}` : `<div class="empty" style="text-align:center">${empty}</div>`}`;
  segGo(box);
  if (sf.hl) {   // opened from a link: bring that move into view (the highlight stays until the list is drawn again)
    sf.hl = "";
    const c = box.querySelector(".sf-card.hl");
    if (c) setTimeout(() => c.scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "center" }), 120);
  }
}
// stats typed on a build move by what a change to its echoes changes (C0: its worked-out stats before)
function typedShift(key, bb, C0) {
  const C1 = buildCalcFor(key, bb), d = k => { const a = parseFloat(C0[k]), b = parseFloat(C1[k]); return isFinite(a) && isFinite(b) ? b - a : 0; };
  const moved = (v, dv, flat) => { const x = parseFloat(v); return v === "" || v == null || !isFinite(x) ? v : String(flat ? Math.round(x + dv) : +(x + dv).toFixed(1)); };
  const st = bb.stats; if (!st) return;
  ["hp", "atk", "def"].forEach(k => { if (k in st) st[k] = moved(st[k], d(k), true); });
  ["er", "cr", "cd", "elem", "heal", "skillD", "basicD", "heavyD", "libD"].forEach(k => { if (k in st) st[k] = moved(st[k], d(k)); });
}
function sfToggle(r) {
  const k = r.dataset.sfo, on = !sf.open.has(k), d = $("ecFind").querySelector(`[data-sfd="${CSS.escape(k)}"]`);
  if (on) sf.open.add(k); else sf.open.delete(k);
  r.setAttribute("aria-expanded", on); if (d) d.classList.toggle("on", on);
}
$("ecFind").addEventListener("click", e => { const r = e.target.closest("[data-sfo]"); if (r && !e.target.closest("button")) sfToggle(r); });
$("ecFind").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sfo]")) { e.preventDefault(); sfToggle(e.target); } });
$("ecFind").addEventListener("change", e => { if (e.target.id === "sfWho") { sf.who = e.target.value; sf.all = false; renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); } });
$("ecFind").addEventListener("click", e => {
  const m = e.target.closest("[data-sfm]");
  if (m) { if (sf.mode !== m.dataset.sfm) { sf.mode = m.dataset.sfm; store.set("wuwa.sfMode", sf.mode); sf.all = false; renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); } return; }
  if (e.target.closest("[data-sfall]")) { sf.all = !sf.all; renderFind(); if (sf.all) popIn($("ecFind").querySelectorAll(".sf-card")); return; }
  const sb = e.target.closest("[data-sfb]");
  if (sb) {   // a bag echo onto a build; the echo it replaces goes into the bag
    const [n, k, i] = sb.dataset.sfb.split("|"), b = BUILDS[k], q = BAG[+n];
    if (!b || !q || !b.echoes[+i]) return;
    const was = { bag: JSON.stringify(BAG), e: JSON.stringify(b.echoes[+i]), st: JSON.stringify(b.stats || null) };
    const old = b.echoes[+i], C0 = buildCalcFor(k, b), back = !bagBlank(old);
    b.echoes[+i] = q; if (back) BAG[+n] = old; else BAG.splice(+n, 1);
    typedShift(k, b, C0); buildSave(); bagSave(); renderFind(); popIn($("ecFind").querySelectorAll(".sf-card"));
    const nm = x => { const xi = echoByName(x.echo); return xi ? xi.n : "the echo"; };
    let who = k; try { who = buildInfoFor(k, b).name; } catch (er) { }
    undoBar(`${nm(q)} is on ${who}${back ? ", " + nm(old) + " went into your bag" : ""}`, () => {
      const b2 = BUILDS[k]; if (!b2) return;
      b2.echoes[+i] = JSON.parse(was.e); const st = JSON.parse(was.st); if (st) b2.stats = st;
      BAG.splice(0, BAG.length, ...JSON.parse(was.bag).map(fixVals)); buildSave(); bagSave();
      if (state.view === "echoes" && ecTab.t === "find") { renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); }
    });
    return;
  }
  const s = e.target.closest("[data-sf]"); if (!s) return;
  const [ka, ia, kb, ib] = s.dataset.sf.split("|"), A = BUILDS[ka], Z = BUILDS[kb];
  if (!A || !Z || !A.echoes[ia] || !Z.echoes[ib]) return;
  const was = { a: JSON.stringify(A.echoes[ia]), z: JSON.stringify(Z.echoes[ib]), sa: JSON.stringify(A.stats || null), sz: JSON.stringify(Z.stats || null) };
  const qa = A.echoes[ia], qz = Z.echoes[ib], CA = buildCalcFor(ka, A), CZ = buildCalcFor(kb, Z);
  A.echoes[ia] = qz; Z.echoes[ib] = qa;
  typedShift(ka, A, CA); typedShift(kb, Z, CZ);
  buildSave(); renderFind(); popIn($("ecFind").querySelectorAll(".sf-card"));
  const nm = q => { const xi = echoByName(q.echo); return xi ? xi.n : "the echoes"; }, who = k => { try { return buildInfoFor(k, BUILDS[k]).name; } catch (er) { return k; } };
  undoBar(`Swapped ${nm(qa)} and ${nm(qz)} between ${who(ka)} and ${who(kb)}`, () => {
    const a2 = BUILDS[ka], z2 = BUILDS[kb]; if (!a2 || !z2) return;
    a2.echoes[ia] = JSON.parse(was.a); z2.echoes[ib] = JSON.parse(was.z);
    const sa = JSON.parse(was.sa), sz = JSON.parse(was.sz); if (sa) a2.stats = sa; if (sz) z2.stats = sz;
    buildSave(); if (state.view === "echoes" && ecTab.t === "find") { renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); }
  });
});
$("ecFind").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sfall]")) { e.preventDefault(); e.target.click(); } });

// ---------- Transducer: the best echo to reroll right now, and its odds. A Transducer rerolls the unlocked substats of a
// fully tuned 5-star echo (new stats and values, as when tuning; never one it already has locked); locking 2 or fewer costs
// 1, 3 costs 2, 4 costs 3, and the old substats can be kept, so an echo never gets worse. The odds are exact: a grade is
// the sum of what each substat is worth to its wearer, so every possible reroll is counted, not sampled.
const TD_COST = k => k <= 2 ? 1 : k - 1;                     // Transducers for k locked substats
const TD_CORAL = n => n <= 2 ? 30 * n : 60 + 60 * (n - 2);   // Afterglow Coral for n, the version's 2 discounted ones first
const td = { who: "", all: false };
// pulls per 5-star on average, from the pity model (the Planner's odds)
const avgPulls5 = (() => { let s = 1, e = 0; for (let n = 1; n <= HARD5; n++) { const p = rate5(n); e += n * s * p; s *= 1 - p; if (s < 1e-9) break; } return e; })();
// what each substat is worth to a resonator: T[k][i] = the grade points of value ROLLS[k][i] on its own
function tdTable(x) {
  const ks = Object.keys(ROLLS), list = [];
  ks.forEach(k => ROLLS[k].forEach((v, i) => list.push({ k, i, q: { cost: 1, lv: 25, main: "", mainV: "", set: "", echo: "", subs: [{ k, v: String(v) }, { k: "", v: "" }, { k: "", v: "" }, { k: "", v: "" }, { k: "", v: "" }] } })));
  const T = {}; ks.forEach(k => { T[k] = ROLLS[k].map(() => 0); });
  try {
    const fit = adviseEchoes(x.I.name, Object.assign({}, x.b, { echoes: list.map(y => y.q), real: x.b.echoes }), x.kit, x.P);
    list.forEach((y, n) => { const f = fit.find(z => z.i === n); T[y.k][y.i] = f && isFinite(f.score) ? f.score : 0; });
  } catch (e) { }
  return T;
}
// every lock choice for one echo (lock its best k substats, k = 0..4), with the exact odds of each
// the chance a reroll's result (P: odds per bin over the locked part's Ls) is worth x or more
function tdAt(P, Ls, x) { let s = 0; for (let b = 0; b < P.length; b++) if (P[b] && Math.min(1, Ls + b * 0.01) >= x - 1e-9) s += P[b]; return s; }
// how much a plan is worth: expected gain per Coral, times how much likelier it is than farming a fresh echo
const tdScore = p => p.eG / TD_CORAL(p.cost) * Math.min(50, Math.max(1, p.edge));
function tdPlans(q, T) {
  const BIN = 0.01, NB = 160, ks = Object.keys(ROLLS);
  const subs = q.subs.filter(s => s.k && ROLLS[s.k] && parseFloat(s.v) > 0).map(s => ({ k: s.k, v: s.v, c: T[s.k][rollIdx(s.k, parseFloat(s.v))] || 0 }));
  if (subs.length < 5) return [];
  subs.sort((a, b) => b.c - a.c);
  const S0 = Math.min(1, subs.reduce((a, s) => a + s.c, 0));
  const out = [];
  let fresh = null;   // locking nothing is the same as a freshly farmed echo: its odds are the yardstick
  for (let k = 0; k <= 4; k++) {
    const L = subs.slice(0, k), Ls = L.reduce((a, s) => a + s.c, 0), pool = ks.filter(t => !L.some(s => s.k === t)), m = 5 - k;
    // D[c][b]: chosen c of the pool so far, worth b bins (each set of stats counted once, values by their odds)
    let D = Array.from({ length: m + 1 }, () => new Float64Array(NB)); D[0][0] = 1;
    pool.forEach(t => {
      const o = rollOdds(t), tot = o.reduce((a, y) => a + y, 0), N = D.map(a => a.slice());
      for (let c = 0; c < m; c++) for (let b = 0; b < NB; b++) {
        const w = D[c][b]; if (!w) continue;
        T[t].forEach((val, i) => { const nb = Math.min(NB - 1, b + Math.round(val / BIN)); N[c + 1][nb] += w * o[i] / tot; });
      }
      D = N;
    });
    const all = nCk(pool.length, m), dist = D[m], P = Array.from(dist, x => x / all);
    if (k === 0) fresh = P;
    const cur = ECHO_GRADES.find(g => S0 >= g[0] - 1e-9), up = ECHO_GRADES.slice().reverse().find(g => g[0] > S0 + 1e-9);
    let pUp = 0, eG = 0, pGr = 0;
    for (let b = 0; b < NB; b++) {
      const p = dist[b] / all; if (!p) continue;
      const S = Math.min(1, Ls + b * BIN);
      if (S > S0 + 0.005) { pUp += p; eG += p * (S - S0); }
      if (up && S >= up[0] - 1e-9) pGr += p;
    }
    // vs farming: the typical result when it improves (target), how often this reroll gets there (pT) and how often a
    // fresh echo is that good (pF). edge = how many times likelier the Transducer is
    const target = pUp ? S0 + eG / pUp : S0, pT = pUp ? tdAt(P, Ls, target) : 0, pF = Math.max(1e-7, tdAt(fresh, 0, target));
    out.push({ k, lock: L, roll: subs.slice(k), cost: TD_COST(k), S0, pUp, eG, pGr, cur, up, P, Ls, target, pT, pF, edge: pUp ? pT / pF : 0 });
  }
  return out;
}
function tdSearch() {
  const out = [], B = buildCtx(), TT = {}, Tof = x => TT[x.key] || (TT[x.key] = tdTable(x));
  const full = q => echoLv(q) >= 25 && q.subs.filter(s => s.k && parseFloat(s.v) > 0).length === 5;
  // the best lock choice: the most gain per Afterglow Coral spent (fewer Transducers when it's close)
  const pick = plans => plans.slice().sort((a, c) => tdScore(c) - tdScore(a) || a.cost - c.cost)[0];
  Object.values(B).forEach(x => x.b.echoes.forEach((q, i) => {
    if (!full(q)) return;
    const plans = tdPlans(q, Tof(x)).filter(p => p.eG > 1e-6);
    if (plans.length) out.push({ key: x.key, i, q, I: x.I, g: x.GR[i], plans, best: pick(plans) });
  }));
  // bag echoes: graded for the resonator they suit best, as on the Bag tab (one whose recommended main stats include theirs, if any)
  const FB = BAG.some(full) ? bagFits(B) : [];
  BAG.forEach((q, n) => {
    const f = full(q) && FB[n] && FB[n][0]; if (!f) return;
    const plans = tdPlans(q, Tof(f.x)).filter(p => p.eG > 1e-6);
    if (plans.length) out.push({ bag: n, key: f.x.key, i: -1, q, I: f.x.I, g: gradeOf(f.s), plans, best: pick(plans) });
  });
  return out.sort((a, b) => tdScore(b.best) - tdScore(a.best));
}
function renderTd() {
  const box = $("ecTd"), all = tdSearch();
  const owners = [...new Map(all.map(x => [x.key, x.I])).entries()].sort((a, b) => a[1].name.localeCompare(b[1].name));
  if (td.who && !owners.some(([k]) => k === td.who)) td.who = "";
  const l = td.who ? all.filter(x => x.key === td.who) : all, shown = td.all ? l : l.slice(0, 10);
  const pc = v => gPct(v) + "%", p1 = v => v * 100 < 1 && v > 0 ? "<1%" : Math.round(v * 100) + "%";
  const pulls = c => +(c / AG_TIDE).toFixed(2), share = c => c / AG_TIDE / avgPulls5;
  const fv = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
  const chip = (s, lk) => `<span class="td-sub ${lk ? "lk" : "rr"}">${lk ? LOCK_SVG : ""}${esc(subLabel(s.k))} <b>${fv(s.k, s.v)}</b></span>`;
  const slot = q => { const xi = echoByName(q.echo), si = setIconSrc(q.set);
    return `<span class="bd-slot has"${echoTip(q)}>${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>`; };
  const en = q => { const xi = echoByName(q.echo); return esc(xi ? xi.n : "Cost " + q.cost + " echo"); };
  const planTip = x => x.plans.map(p => `Lock ${p.k}${p.k === x.best.k ? " (this one)" : ""}: ${p.cost} Transducer${p.cost > 1 ? "s" : ""}, ${p1(p.pUp)} chance it improves, +${(p.eG * 100).toFixed(1)}% on average`).join("\n");
  // vs farming: how many times likelier the reroll is to reach its typical result than a freshly farmed echo
  const edge = (x, p) => { const e = Math.round(p.edge), cls = e >= 20 ? "hi" : e >= 8 ? "mid" : "lo";
    return `<span class="td-edge ${cls}" data-tip="${esc(`${p.k ? "Keep " + p.lock.map(z => subLabel(z.k) + " " + (/F$/.test(z.k) ? fmt(Math.round(num(z.v))) : (+num(z.v).toFixed(1)) + "%")).join(" + ") + " and reroll the rest" : "Reroll all 5"}:
${p1(p.pUp)} chance it gets better at all
${p1(p.pT)} chance it gets really good (${gPct(p.target)}% or more for ${x.I.name})

Farm a brand new echo instead: really good only 1 in ${fmt(Math.round(1 / p.pF))} times.

${e > 1 ? "So the reroll is " + e + " times likelier to get you a really good echo. The rarer the rolls you keep, the more a Transducer is worth it." : "So rerolling is no better than farming: farm a new one and save the Coral."}`)}">${e > 1 ? e + "&times;" : "&asymp;"} vs farming</span>`; };
  const rows = shown.map((x, j) => { const p = x.best, c = TD_CORAL(p.cost), when = p.pUp ? p.eG / p.pUp : 0;
    return `<div class="td-row" role="button" tabindex="0" ${x.bag != null ? `data-tdb="${x.bag}" title="Open it in your bag"` : `data-tdk="${esc(x.key)}|${x.i}" title="Open ${esc(x.I.name)}'s build"`}>
      <span class="rk-n">${j + 1}</span>${slot(x.q)}
      <span class="td-nm"><b>${en(x.q)}</b>${x.bag != null ? `<span class="td-who"><span class="td-bag" data-tip="In your bag. Graded for ${esc(x.I.name)}, whom it suits best.">${BAG_SVG}</span>` : `<span class="td-who">`}${avatar(avName(x.I), x.I.q)}<span class="td-whon">${esc(x.I.name)}</span>${gradePill(x.g)}</span></span>
      <span class="td-plan"><span class="td-subs">${p.lock.map(s => chip(s, true)).join("")}${p.roll.map(s => chip(s, false)).join("")}</span>
        <small>${p.k ? "Lock " + p.k + ", reroll " + (5 - p.k) : "Reroll all 5"}${qi(planTip(x))}${edge(x, p)}</small></span>
      <span class="td-odds"><b>${p1(p.pUp)}</b><small>chance it improves</small></span>
      <span class="td-gain" data-tip="When the reroll improves it, its grade goes up by ${(when * 100).toFixed(1)}% on average (about ${(when * 20).toFixed(1)}% for ${esc(x.I.name)}'s whole build${x.bag != null ? " if they wore it" : ""}). ${p.up ? p1(p.pGr) + " of rerolls take it to " + p.up[1] + " or better." : ""}"><b>+${(when * 100).toFixed(1)}%</b><small>${p.up ? `${p1(p.pGr)} to reach ${p.up[1]}` : "when it does"}</small></span>
      <span class="td-cost" data-tip="${p.cost} Transducer${p.cost > 1 ? "s" : ""}: ${c} Afterglow Coral at this version's prices (the 2 discounted ones first), the same as ${pulls(c)} pulls, about ${p1(share(c))} of a 5-star on average. At full price: ${60 * p.cost} Coral, ${pulls(60 * p.cost)} pulls."><b class="td-n">${p.cost}${DATA && DATA.items && DATA.items.td ? `<img class="td-ic" src="${esc(DATA.items.td)}" alt="Transducer${p.cost > 1 ? "s" : ""}">` : "&times;"}</b><small>${c} Coral${DOT}${pulls(c)} pulls</small></span></div>`; }).join("");
  const more = l.length > shown.length ? `<button class="btn-sm rk-more" data-tdall>Show all ${l.length}</button>` : td.all && l.length > 10 ? `<button class="btn-sm rk-more" data-tdall>Show top 10</button>` : "";
  const filter = owners.length > 1 ? csel('id="tdWho"', [["", "All resonators"], ...owners.map(([k, I]) => [k, I.name])], td.who,
    { icon: k => k ? ICONS[avName(owners.find(o => o[0] === k)[1])] || "" : "", cls: "rk-who-sel" }) : "";
  const ag = invAg();
  const tile = (ic, v, s, tip) => `<span class="rk-st tdr-st"${tip ? ` data-tip="${esc(tip)}"` : ""}><b class="tdr-v"><i class="it" data-ico="${ic}"></i>${v}</b><small>${s}</small></span>`;
  const tiles = `<div class="rk-sum">${tile("ag", "30 Coral", "1 discounted = " + pulls(30) + " pulls", "Each version the shop sells 2 Transducers for 30 Afterglow Coral each, then up to 99 more for 60. Spent on pulls instead, " + AG_TIDE + " Coral buy a Tide.")}
    ${tile("ag", "60 Coral", "after that = " + pulls(60) + " pulls")}
    ${tile("rt", Math.round(avgPulls5) + " pulls", "per 5-star on average", "From the in-game Convene odds, as in the Planner: 30 Coral is about " + p1(share(30)) + " of a 5-star, 60 Coral about " + p1(share(60)) + ".")}
    ${ag != null ? tile("ag", fmt(ag) + " Coral", "you have = " + fmt(Math.floor(ag / AG_TIDE)) + " pulls", "Your Afterglow Coral from Inventory (Collection).") : ""}${filter ? `<span class="rk-fl">${filter}</span>` : ""}</div>`;
  const help = "Where a Transducer does the most good right now, and how likely it is to pay off.\n\nA Transducer rerolls the substats you don't lock on a fully tuned (+25) 5-star echo: each unlocked slot gets a new random stat and value, as when tuning. Locking 2 or fewer costs 1 Transducer, 3 costs 2, 4 costs 3, and you can keep the old substats if the new ones are worse, so the echo never loses (the Transducers are spent either way).\n\nFor every echo on your builds (and in your Bag, for whoever it suits best) the app tries locking its best 0 to 4 substats and counts every possible reroll with the game's odds (any stat is equally likely, values from the published roll odds). The chance is how often the echo comes out better for whoever wears it; the gain is how much its grade goes up on average when it does. The echoes are ranked by expected gain per Coral, weighted by how much likelier the reroll is to pay off than farming a fresh echo (the 'vs farming' tag): an echo with rare rolls to lock (high Crit Rate and Crit DMG, say) is hard to replace and worth a Transducer, while one you'd easily beat by farming ranks low even if a reroll would help it. Each shows its best lock choice: hover the ? for the others.\n\nThe Coral prices assume this version's 2 discounted Transducers are still there. Next to them is what the same Coral would buy in pulls (" + AG_TIDE + " Coral a Tide) and how much of a 5-star that is on average.";
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Transducer${qi(help)}</h2><span class="note">${l.length ? l.length + (l.length === 1 ? " echo" : " echoes") + " to reroll" : ""}</span></div>
    ${tiles}${l.length ? `<div class="tdr-list">${rows}</div>${more}` : `<div class="empty" style="text-align:center">No fully tuned echoes yet. Transducers only work on +25 5-star echoes: set your echoes' levels on their builds (or add them to your Bag) and they show up here.</div>`}`;
  itemIcons(box);
}
$("ecTd").addEventListener("change", e => { if (e.target.id === "tdWho") { td.who = e.target.value; td.all = false; renderTd(); popIn($("ecTd").querySelectorAll(".td-row")); } });
$("ecTd").addEventListener("click", e => {
  if (e.target.closest("[data-tdall]")) { td.all = !td.all; renderTd(); if (td.all) popIn($("ecTd").querySelectorAll(".td-row")); return; }
  if (e.target.closest(".qi, .dd")) return;
  const g = e.target.closest("[data-tdb]");
  if (g) { bag.sel = +g.dataset.tdb; ecTab.t = "bag"; store.set("wuwa.ecTab", "bag"); renderEchoPage(); popIn(document.querySelectorAll(EC_POP.bag)); return; }
  const c = e.target.closest("[data-tdk]"); if (!c) return;
  const [key, i] = c.dataset.tdk.split("|");
  bld.key = key; bld.b = null; bld.slot = +i; bld.flash = +i;
  location.hash = "#build/" + key;
});
$("ecTd").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-tdk], [data-tdb]")) { e.preventDefault(); e.target.click(); } });

// ---------- Bag: echoes you own but aren't wearing. Edited like a build's echo; the Swap Finder and Transducer check them too.
const bag = { sel: 0 };
// the game's echo bag icon: a backpack with side pockets, a strap and three sparkles
const BAG_SVG = '<svg viewBox="0 0 24 24" fill="currentColor" fill-rule="evenodd" aria-hidden="true"><path d="M4 8.9V3.1Q4 1.7 5.4 1.7H9.6V8.9ZM20 8.9V3.1Q20 1.7 18.6 1.7H14.4V8.9ZM10.2 8.9V1.5Q10.2 .6 11.1 .6H12.9Q13.8 .6 13.8 1.5V8.9ZM12 2.6Q12.42 6.6 12 8.3Q11.58 6.6 12 2.6ZM4 9.6H20V21.2Q20 22.6 18.6 22.6H5.4Q4 22.6 4 21.2ZM12 10.2Q12.45 12.75 13.9 13.2Q12.45 13.65 12 21.8Q11.55 13.65 10.1 13.2Q11.55 12.75 12 10.2ZM8 10.3Q8.36 12.84 9.85 13.2Q8.36 13.56 8 17.3Q7.64 13.56 6.15 13.2Q7.64 12.84 8 10.3ZM16 10.3Q16.36 12.84 17.85 13.2Q16.36 13.56 16 17.3Q15.64 13.56 14.15 13.2Q15.64 12.84 16 10.3ZM3.4 4.6L1.7 5.6Q1 6 1 6.8V17.5Q1 18.3 1.7 18.7L3.4 19.8ZM20.6 4.6L22.3 5.6Q23 6 23 6.8V17.5Q23 18.3 22.3 18.7L20.6 19.8Z"/></svg>';
$("ecBagBtn").querySelector(".ec-bag-i").innerHTML = BAG_SVG;
// the Echoes page tabs get the same icons as their menu entries (the Echo icon on Best Echoes)
const ecTabIc = () => $("ecTabs").querySelectorAll(".pill").forEach(b => { const k = b.dataset.t || b.dataset.ic, h = k === "rare" ? ECHO_I() : NAV_IC[k] ? NI(NAV_IC[k]) : "";
  let i = b.querySelector(".pill-ic"); if (!h) return; if (!i) { i = document.createElement("span"); i.className = "pill-ic"; b.prepend(i); } if (i.innerHTML !== h) i.innerHTML = h; });   // run once DATA is in (setData)
const bagBlank = q => !q || (!q.echo && !(q.subs || []).some(s => s.k));
// a slot any levelled echo improves: empty, or an echo below +5, which has no substats yet. (One at +5 or more with none
// entered is unknown, not worse)
const bagRaw = q => bagBlank(q) || (echoLv(q) < 5 && !(q.subs || []).some(s => s.k && parseFloat(s.v) > 0));
const gradeOf = s => { const g = ECHO_GRADES.find(t => s >= t[0] - 1e-9); return [g[1], g[2], s]; };
const gradeCut = n => ECHO_GRADES.find(t => t[1] === n)[0];
// a grade score as a whole %, rounded down so it always matches its grade (41.6% is Usable, so "41%", not "42%")
const gPct = v => Math.floor(v * 100 + 1e-9);
// ---------- an echo's full stats (main stats, substats coloured by how good the roll is, the ones the wearer doesn't use
// dimmed): the Swap Finder's open rows and the hover cards on Best Builds
const subTier = (k, v) => { const R = ROLLS[k]; if (!R || !(v > 0)) return 0; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return simTier({ k, i: bi, L: R.length }); };
const statLbl = k => { try { return k.indexOf("el:") === 0 ? k.slice(3) + " DMG" : subLabel(k); } catch (e) { return k; } };
function echoStatsHTML(q, want, top) {
  const lv = echoLv(q), cap = subCap(q), sec = SECOND[q.cost], W = want && Object.keys(want).length ? want : null;
  const mv = q.mainV !== "" && q.mainV != null ? q.mainV : q.main ? mainAt(q, q.main) : "";
  const fv = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
  const subs = (q.subs || []).filter(x => x.k && parseFloat(x.v) > 0);
  const row = (l, v, c) => `<div class="ecs-row${c ? " " + c : ""}"><span>${esc(l)}</span><b>${v}</b></div>`;
  return `<div class="ecs">${top ? `<div class="ecs-top">${esc(q.set || "No Sonata set")}${DOT}+${lv}</div>` : ""}
    ${q.main ? row(statLbl(q.main), mv === "" ? "-" : mv + "%", "main") : ""}${sec ? row(statLbl(sec[0]), fmt(+(q.secV || secAt(q))), "main sec") : ""}
    ${subs.length ? `<div class="ecs-subs">${subs.map(x => row(statLbl(x.k), fv(x.k, x.v), "t" + subTier(x.k, num(x.v)) + (W ? (W[x.k] ? " want" : " off") : ""))).join("")}</div>` : `<div class="ecs-note">No substats filled in</div>`}
    ${subs.length && subs.length < cap ? `<div class="ecs-note">${cap - subs.length} more not filled in</div>` : ""}${cap < 5 ? `<div class="ecs-note">${5 - cap} more unlock by +25</div>` : ""}</div>`;
}
function echoHeadHTML(q) {
  const xi = echoByName(q.echo), si = setIconSrc(q.set);
  return `<div class="ecs-head"><span class="bd-slot has">${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>
    <span class="ecs-nm"><b>${esc(xi ? xi.n : "Cost " + q.cost + " echo")}</b><small>${esc(q.set || "No Sonata set")}${DOT}+${echoLv(q)}</small></span></div>`;
}
// the floating card: above what you point at (below when there's no room), gone on scroll, click or leaving
const ecPop = (() => {
  const el = document.createElement("div"); el.className = "ecp"; el.setAttribute("aria-hidden", "true"); document.body.appendChild(el);
  let cur = null;
  const hide = () => { cur = null; el.classList.remove("on"); };
  // cls: the echo's glow, as on its Best Echoes card (my = Mythic / Divine, ur = Legendary / Godly)
  const show = (a, html, cls) => {
    if (cur === a) return; cur = a; el.innerHTML = html;
    el.className = "ecp" + (cls ? " " + cls : "") + (el.classList.contains("on") ? " on" : "");
    const r = a.getBoundingClientRect(), w = el.offsetWidth, h = el.offsetHeight;
    let y = r.top - h - 10; if (y < 8) y = r.bottom + 10;
    el.style.left = Math.max(8, Math.min(innerWidth - w - 8, r.left + r.width / 2 - w / 2)) + "px"; el.style.top = y + "px";
    el.classList.add("on");
  };
  window.addEventListener("scroll", hide, true); window.addEventListener("hashchange", hide); document.addEventListener("mousedown", hide, true);
  return { show, hide, get cur() { return cur; } };
})();
// every build once: who they are, their kit and stat parts, and their echo grades
function buildCtx() {
  const B = {};
  Object.keys(BUILDS).forEach(key => {
    const b = BUILDS[key];
    if (!b || !Array.isArray(b.echoes) || b.echoes.length < 2) return;
    try {
      const I = buildInfoFor(key, b), kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el });
      const P = bParts(I.name, b, kit, I.wr), GR = echoGrades(I, b);
      B[key] = { key, b, I, kit, P, GR, use: GR.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, rover: /^Rover \(/.test(I.name) };
    } catch (e) { }
  });
  return B;
}
// the builds with at least one graded or unlevelled echo: the Swap Finder's moves (and Home's) leave empty build cards alone
function gradedCtx() { const B0 = buildCtx(), B = {}; Object.keys(B0).forEach(k => { if (B0[k].GR.some(g => g) || B0[k].b.echoes.some(q => !bagBlank(q) && bagRaw(q))) B[k] = B0[k]; }); return B; }
// is an echo's main stat one recommended for them at its cost (no guide: any)
const mainFits = (x, q, out) => { const r = okMains(x.I.name, x.I.el, +q.cost, x.P, num(x.kit && x.kit.er, 0), out); return !r.length || r.includes(q.main); };
// a change keeps every Sonata bonus the build had (the same echo twice counts once)
const sfKeeps = (before, after) => { const S1 = setSummary(after); return setSummary(before).every(s => S1.some(t => t.n === s.n && t.on >= s.on)); };
// and doesn't put a second copy of an echo on it
const sfNoDup = (before, after) => { const d0 = dupEchoes(before); return dupEchoes(after).every(n => d0.includes(n)); };
// each bag echo graded for every resonator (one pass per build): F[n] = [{ x, s, ok }], the ones whose recommended
// main stats include its main stat (ok) first, then by grade
function bagFits(B) {
  const F = BAG.map(() => []);
  if (!BAG.length) return F;
  Object.values(B).forEach(x => {
    let fit = null;
    try { fit = adviseEchoes(x.I.name, Object.assign({}, x.b, { echoes: BAG, real: x.b.echoes }), x.kit, x.P); } catch (e) { }
    BAG.forEach((q, n) => {
      if (!q.subs.some(s => s.k && parseFloat(s.v) > 0)) return;
      const f = fit && fit.find(y => y.i === n); if (!f || !isFinite(f.score)) return;
      const main = mainFits(x, q), set = !q.set || setSummary(x.b.echoes).some(t => t.n === q.set) || !!recSets(x.I.name)[q.set];
      F[n].push({ x, s: f.score, main, set, ok: main && set });
    });
  });
  F.forEach(l => l.sort((a, b) => b.ok - a.ok || b.set - a.set || b.main - a.main || b.s - a.s));
  return F;
}
// bag echoes worth wearing: the best slot on each resonator where one does better than the echo there (same cost, not
// the main echo, a recommended main stat, a Sonata set they use, every set bonus kept, no second copy), graded again on
// the changed build
function bagMoves(B) {
  if (!BAG.length) return [];
  const F = bagFits(B), cand = [], out = [];
  BAG.forEach((q, n) => {
    const top = {};
    F[n].forEach(f => {
      if (!f.main || !f.set) return;
      const x = f.x;
      x.b.echoes.forEach((o, i) => {
        if (i === 0 || +o.cost !== +q.cost || !mainFits(x, q, o)) return;
        const g0 = x.GR[i]; if (!g0 && !bagRaw(o)) return;
        const est = (f.s - (g0 ? g0[2] : 0)) / 5; if (est <= 0.002) return;
        const nE = x.b.echoes.slice(); nE[i] = q;
        if (!sfKeeps(x.b.echoes, nE) || !sfNoDup(x.b.echoes, nE)) return;
        if (!top[x.key] || est > top[x.key].est) top[x.key] = { n, q, x, i, est, nE };
      });
    });
    Object.values(top).forEach(c => cand.push(c));
  });
  cand.sort((a, b) => b.est - a.est);
  cand.slice(0, 80).forEach(c => {
    try {
      const x = c.x, bN = Object.assign({}, x.b, { echoes: c.nE }), G = echoGrades(buildInfoFor(x.key, bN), bN);
      const u = G.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, d = u - x.use;
      if (d > 0.002) out.push({ bag: c.n, s: [{ X: x, i: c.i, give: x.b.echoes[c.i], get: c.q, g0: x.GR[c.i], g1: G[c.i], u, d }], tot: d });
    } catch (er) { }
  });
  return out;
}
// bag echoes with nowhere to go: fully levelled (+25, all five substats in, so nothing better can roll), not an upgrade for
// any build, not a better copy of an echo someone uses as their main echo, and below Good for everyone whose Sonata set
// and main stat it fits. In the game they're EXP material for levelling other echoes. Map: bag index -> { best fit }
function bagDiscards(B, moves, rer) {
  const out = new Map(); if (!BAG.length) return out;
  const TT = {};
  const F = bagFits(B), up = new Set(moves.map(m => m.bag)), cut = gradeCut("Good") - 1e-9;
  BAG.forEach((q, n) => {
    if (up.has(n) || !q.echo || echoLv(q) < 25 || q.subs.filter(x => x.k && parseFloat(x.v) > 0).length < 5) return;
    const best = F[n].find(f => f.ok) || null;
    if (best && best.s >= cut) return;
    if (F[n].some(f => f.main && f.x.b.echoes[0] && f.x.b.echoes[0].echo === q.echo && (!f.x.GR[0] || f.s > f.x.GR[0][2]))) return;
    // rare rolls worth keeping: locked and rerolled with a Transducer, it likely (50%+) beats the weakest echo of its cost on
    // the build it fits best, or a fair chance (15%+) of it that's 5+ times likelier than farming a fresh one that good
    if (best && rer) try {
      const plans = tdPlans(q, TT[best.x.key] || (TT[best.x.key] = tdTable(best.x))).filter(p => p.eG > 1e-6);
      const p = plans.sort((a, c) => tdScore(c) - tdScore(a))[0];
      const w = best.x.b.echoes.map((o, i) => ({ o, i, g: best.x.GR[i] })).filter(z => { if (!(z.i > 0 && +z.o.cost === +q.cost && z.g)) return false; const nE = best.x.b.echoes.slice(); nE[z.i] = q; return sfKeeps(best.x.b.echoes, nE) && sfNoDup(best.x.b.echoes, nE); }).sort((a, c) => a.g[2] - c.g[2])[0];
      const pB = p && w ? tdAt(p.P, p.Ls, w.g[2] + 0.005) : 0;
      if (p && w && pB >= .15 && (p.edge >= 5 || pB >= .5)) { rer.set(n, { best, p, w, pB }); return; }
    } catch (e) { }
    out.set(n, { best });
  });
  return out;
}
const RER_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 11a8 8 0 0 0-14.3-4.9L4 8"/><path d="M4 4v4h4"/><path d="M4 13a8 8 0 0 0 14.3 4.9L20 16"/><path d="M20 20v-4h-4"/></svg>';
const q0cost = q => "cost " + q.cost;
const DIS_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 7h16M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13"/></svg>';
// what the bag's echoes can do (upgrades for a build, and the ones with nowhere to go), worked out again only when the
// builds or the bag change
const bagMemo = { key: "", v: null };
function bagInfo() {
  const key = JSON.stringify([BUILDS, BAG, !!(G8() && G8().chars)]);
  if (bagMemo.key === key && bagMemo.v) return bagMemo.v;
  const v = { moves: [], dis: new Map(), rer: new Map() };
  try { const B = gradedCtx(); v.moves = bagMoves(B).sort((a, b) => b.tot - a.tot); v.dis = bagDiscards(B, v.moves, v.rer); } catch (e) { }
  bagMemo.key = key; bagMemo.v = v; return v;
}
// the same echo twice: its echo, cost, set, level, main stat and every substat alike (substats in any order). Only once
// it has an echo and a substat, so a half-filled one doesn't match another.
const echoSig = q => !q || !q.echo || !(q.subs || []).some(x => x.k && parseFloat(x.v) > 0) ? ""
  : [q.echo, +q.cost, q.set || "", echoLv(q), q.main, ...q.subs.filter(x => x.k).map(x => x.k + "=" + num(x.v)).sort()].join("|");
// where else this bag echo is: other bag echoes and echoes worn on builds
function bagDups(n) {
  const sig = echoSig(BAG[n]), out = [];
  if (!sig) return out;
  BAG.forEach((q, j) => { if (j !== n && echoSig(q) === sig) out.push({ bag: j }); });
  Object.keys(BUILDS).forEach(k => {
    const b = BUILDS[k];
    ((b && b.echoes) || []).forEach((q, i) => { if (echoSig(q) === sig) { let who = k; try { who = buildInfoFor(k, b).name; } catch (e) { } out.push({ who, i }); } });
  });
  return out;
}
const dupText = (D, x) => {
  const where = D.map(d => d.bag != null ? `echo ${d.bag + 1} in your bag` : `the one ${d.who} is wearing`);
  const list = where.length > 1 ? where.slice(0, -1).join(", ") + " and " + where[where.length - 1] : where[0];
  return `This ${x ? x.n : "echo"} is exactly the same as ${list}: same set, level, main stat and substats. If you added it twice by mistake, remove one; if you really own two, you can ignore this.`;
};
function renderBag() {
  const box = $("ecBag");
  const help = "Echoes you own but aren't wearing. Add them the same way as on a build, and the app checks them too: the Swap Finder shows when one would do better on a resonator than an echo they wear, and the Transducer counts them for whoever they'd suit best.\n\nThe grade under each echo is for the resonator it suits best (their picture), among the ones who use its Sonata set and its main stat. Equipping one from the Swap Finder puts the echo it replaces in here.\n\nWith a reroll badge: worth a Transducer. It isn't an upgrade yet, but it has rolls you'd rarely farm again (5+ times likelier than a fresh echo to get that good after a reroll) and a fair chance (15%+) of beating an echo on the build it suits best once you lock them and reroll the rest, so keep it.\n\nGreyed out, with a bin: nowhere to go. It's +25 with all five substats in, it isn't an upgrade for any of your builds, and it's below Good for everyone whose Sonata set and main stat it fits, and its rolls are easy to get again. In the game you can feed it to an echo you're levelling as EXP material, then remove it here (Remove those does them all at once, and Undo brings them back). Only resonators with a build card are checked.";
  const DIS = BAG.length ? bagInfo().dis : new Map(), RER = BAG.length ? bagInfo().rer : new Map();
  const head = `<div class="panel-head"><h2 class="hq">Bag${qi(help)}</h2><div class="ev-right"><span class="note">${BAG.length ? BAG.length + (BAG.length === 1 ? " echo" : " echoes") : ""}${RER.size ? `${DOT}<span class="bg-rern">${RER.size} worth a Transducer</span>` : ""}${DIS.size ? `${DOT}<span class="bg-disn">${DIS.size} with nowhere to go</span>` : ""}</span>${DIS.size ? `<button class="btn-sm" data-gdis data-tip="Once you've used ${DIS.size === 1 ? "it" : "them"} as EXP material in the game, take ${DIS.size === 1 ? "it" : "them"} out of here too. Undo brings ${DIS.size === 1 ? "it" : "them"} back.">Remove ${DIS.size === 1 ? "it" : "those " + DIS.size}</button>` : ""}<button class="btn-sm ei-open" data-eiopen="bag" data-tip="Paste, drop or pick screenshots of echoes from the game">${EI_CAM}From screenshot</button><button class="btn-sm go" data-gadd>Add echo</button></div></div>`;
  if (!BAG.length) { box.innerHTML = head + `<div class="empty" style="text-align:center">Echoes you own but aren't wearing go here. Add one, and the Swap Finder and Transducer check it too.</div>`; return; }
  bag.sel = Math.max(0, Math.min(BAG.length - 1, bag.sel | 0));
  const F = bagFits(buildCtx()), on = y => DOT + "best on " + esc(y.x.I.name);
  const slots = BAG.map((q, n) => {
    const xi = echoByName(q.echo), si = setIconSrc(q.set), f = F[n].find(y => y.set), sel = n === bag.sel;
    const done = q.echo && q.set && q.subs.slice(0, subCap(q)).every(s => s.k && s.v !== "" && s.v != null);
    const dis = DIS.has(n), rr = RER.has(n), dup = bagDups(n).length;
    return `<div class="bd-slotw ${sel ? "on" : ""}${dis ? " dis" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${sel ? "on" : ""}" data-gslot="${n}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo " + (n + 1)) + (q.set ? DOT + q.set : "") + (dis ? DOT + "nowhere to go" : ""))}">
      ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">+</span>`}<span class="cost">${q.cost}</span>
      ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}${done ? "" : `<i class="todo"></i>`}${dup ? `<i class="dupw" aria-label="Possible duplicate">!</i>` : dis ? `<i class="disw" aria-label="Nowhere to go">${DIS_SVG}</i>` : rr ? `<i class="rerw" aria-label="Worth a Transducer">${RER_SVG}</i>` : ""}</button>
      <span class="bg-on">${f ? avatar(avName(f.x.I), f.x.I.q, { title: "Suits " + f.x.I.name + " best" }) : ""}CV ${echoCV(q).toFixed(1)}</span>${f ? gradePill(gradeOf(f.s), on(f)) : `<span class="sim-grade sm none">-</span>`}</div>`;
  }).join("") + `<div class="bd-slotw"><button type="button" class="bd-slot bg-add" data-gadd title="Add an echo"><span class="plus">+</span></button><span>Add</span></div>`;
  const n = bag.sel, e = BAG[n], x = echoByName(e.echo), p = String(n), sec = SECOND[e.cost], f = F[n].find(y => y.set);
  const gSel = (path, options, val, opts) => csel(`data-g="${path}"`, options, val, opts);
  const setLabel = ([s, pc]) => [s, s + (pc === 3 ? " (3-piece)" : pc === 1 ? " (1-piece)" : "")];
  const setOpts = [["", "No set"], ...SONATAS.filter(([s]) => !x || !(x.s || []).length || x.s.includes(s) || s === e.set).map(setLabel)];
  const rar = f ? rarChipFor(e, echoWants(f.x.I, f.x.b), f.x.I.name) : echoRarity(e) ? rarChip(echoRarity(e)) : "";
  // against what they wear now: the same echo when they have it, otherwise an empty or unlevelled slot of that cost, then
  // the weakest echo of it (not the main echo, unless that slot is empty)
  const vsWorn = y => {
    if (!y.main) return "";
    const W = y.x.b.echoes, GR = y.x.GR, C = W.map((o, i) => ({ o, i, g: GR[i] })).filter(c => +c.o.cost === +e.cost);
    const rest = C.filter(c => c.i || bagBlank(c.o)), c = (e.echo && C.find(c => c.o.echo === e.echo)) || rest.find(c => bagBlank(c.o)) || rest.find(c => !c.g && bagRaw(c.o))
      || rest.filter(c => c.g).sort((p, q) => p.g[2] - q.g[2])[0] || rest[0];
    if (!c) return "";
    const up = t => `<span class="bg-vs up">${ICON_UP}<span>${t}</span></span>`, lv = echoLv(c.o), at = lv < 25 ? ", +" + lv : "", wn = `<b>${esc(c.o.echo || "echo")}</b>`;
    // a swap has to keep every Sonata bonus they have (like the Swap Finder): one piece of a 5-piece set they don't wear does nothing
    const nE = W.slice(); nE[c.i] = e, lost = setSummary(W).find(s => !setSummary(nE).some(t => t.n === s.n && t.on >= s.on));
    if (lost) return `<span class="bg-vs keep brk"><span>Swapping it for their ${wn} breaks their <b>${esc(lost.n)}</b> (${lost.on}-piece)</span></span>`;
    if (!sfNoDup(W, nE)) return `<span class="bg-vs keep brk"><span>They already wear a <b>${esc(e.echo)}</b></span></span>`;
    if (!c.g) return bagBlank(c.o) ? up(`Fills their empty ${e.cost}-cost slot`) : bagRaw(c.o) ? up(`Better than their ${wn} (not levelled, +${lv})`)
      : `<span class="bg-vs keep"><span>Their ${wn} has no substats entered, so it can't be compared</span></span>`;
    const d = y.s - c.g[2], gp = `${c.g[0]} ${gPct(c.g[2])}%${at}`;
    if (d > .01) return up(`Better than their ${wn} (${gp})`);
    return d < -.01 ? `<span class="bg-vs keep"><span>Their ${wn} is better${echoLv(e) < lv ? ` while this one is +${echoLv(e)}` : ""} (${gp})</span></span>` : `<span class="bg-vs"><span>About the same as their ${wn} (${gp})</span></span>`;
  };
  // who it suits, best first; one it would only fit by breaking their set goes below the rest, greyed like a wrong main stat
  const fits = F[n].filter(y => y.set).map(y => { const v = vsWorn(y); return { y, v, brk: v.includes(" brk") }; }).sort((a, b) => a.brk - b.brk).slice(0, 6).map(({ y, v, brk }) => `<div class="bg-fr${y.ok && !brk ? "" : " off"}"${!y.ok ? ` data-tip="${esc(`${STAT_LABEL[e.main] || "Its main stat"} isn't a main stat recommended for ${y.x.I.name} on a ${e.cost}-cost echo.`)}"` : brk ? ` data-tip="${esc(`${e.set ? e.set + " pieces only help " + y.x.I.name + " as a set: swapping this one in would lose a set bonus they have now." : "Swapping it in would lose a set bonus they have now."}`)}"` : ""}>${avatar(avName(y.x.I), y.x.I.q)}<span class="bg-fm"><b>${esc(y.x.I.name)}</b>${v}</span>${gradePill(gradeOf(y.s))}<small>${gPct(y.s)}%</small></div>`).join("");
  const D = bagDups(n);
  box.innerHTML = head + `<div class="bd-slots">${slots}</div>
    ${D.length ? `<p class="note warn bg-dup" style="margin:0 0 12px">${esc(dupText(D, x))}</p>` : ""}
    ${RER.has(n) ? (r => { const fv = x => subLabel(x.k) + " " + (/F$/.test(x.k) ? fmt(Math.round(num(x.v))) : (+num(x.v).toFixed(1)) + "%"), wo = echoByName(r.w.o.echo);
      return `<p class="note bg-rer">${RER_SVG}<span><b>Worth a Transducer, not the bin.</b> ${r.p.k ? `Its ${esc(r.p.lock.map(fv).join(" and "))} ${r.p.k === 1 ? "is a rare roll" : "are rare rolls"}: lock ${r.p.k === 1 ? "it" : "them"} and reroll the rest` : "Reroll it"}, and there's a ${Math.round(r.pB * 100)}% chance it beats ${esc(r.best.x.I.name)}'s ${esc(wo ? wo.n : "weakest " + q0cost(r.w.o) + " echo")} (${r.w.g[0]}, ${gPct(r.w.g[2])}%). That's ${Math.round(r.p.edge)} times likelier than farming a fresh echo that good. Its best plan is on the Transducer tab.</span></p>`; })(RER.get(n)) : ""}
    ${DIS.has(n) ? (b => `<p class="note bg-dis">${DIS_SVG}<span><b>Nowhere to go.</b> It isn't an upgrade for any of your builds${b ? `, and its best fit is ${esc(b.x.I.name)}, where it's only ${gradeOf(b.s)[0]} (${gPct(b.s)}%)` : ", and nobody you've built uses its Sonata set with this main stat"}. In the game you can feed it to an echo you're levelling as EXP material, then remove it here.</span></p>`)(DIS.get(n).best) : ""}
    <div class="bd-edit">
      <div class="bd-left">
        <button type="button" class="bd-pick ${x ? "has" : ""}" data-gpick="${n}" title="${x ? "Change echo" : "Select echo"}">${x && x.i ? `<img src="${esc(x.i)}" alt="">` : `<span class="plus">+</span>`}</button>
        <div class="bd-ename">${x ? esc(x.n) : "Select Echo"}</div>
        ${x ? `<span class="note">Cost ${e.cost}</span>` : `<div class="field"><span>Cost</span>${gSel(p + ".cost", [[4, "Cost 4"], [3, "Cost 3"], [1, "Cost 1"]], e.cost)}</div>`}
        <div class="field"><span class="hq">Level${qi("The echo's level in the game. A substat unlocks every 5 levels: +5, +10, +15, +20 and +25. The main stat values follow the level.")}</span>${gSel(p + ".lv", ECHO_LV_OPTS, String(echoLv(e)))}</div>
        <div class="field"><span>Sonata</span>${gSel(p + ".set", setOpts, e.set || "", { search: true, icon: setIconSrc })}</div>
        <button class="btn-sm" data-gdel="${n}" style="margin-top:8px">Remove from bag</button>
      </div>
      <div>
        <h3>Main stat</h3>
        <div class="erow">${gSel(p + ".main", MAINS[e.cost].map(([k]) => [k, STAT_LABEL[k]]), e.main, { search: true })}${mainBox(e)}</div>
        <div class="erow"><span class="fixed">${STAT_LABEL[sec[0]]}</span><span class="fixv" data-tip="Set by the echo's cost and level">${fmt(secAt(e))}</span></div>
        <h3 class="bd-subh" style="margin-top:16px">Substats${f ? gradePill(gradeOf(f.s), on(f)) : ""}${rar}</h3>
        ${e.subs.map((s, j) => j >= subCap(e) ? `<div class="erow"><div class="sub-lock">${LOCK_SVG}<span>Unlocks at +${(j + 1) * 5}</span></div></div>`
          : `<div class="erow">${gSel(`${p}.subs.${j}.k`, subOptsFor(e, j), s.k, { search: true })}${gSel(`${p}.subs.${j}.v`, rollOpts(s.k, s.v), s.v === "" || s.v == null ? "" : String(num(s.v)))}</div>`).join("")}
        ${fits ? `<h3 class="hq" style="margin-top:16px">Suits${qi("Who could wear this echo, best first: resonators whose build has a bonus of its Sonata set or whose build guide lists it, and whose recommended main stats at this cost include its main stat. The grade is how close its substats come to the best five substats for them. Next to it: the echo of the same cost they wear now (the same echo when they have it, otherwise an empty or unlevelled slot, then their weakest one), and which is better.\n\nResonators who don't use its Sonata set aren't listed. Dimmed (only when fewer than six fit): its main stat isn't one recommended for them.")}</h3><div class="bg-fits">${fits}</div>` : ""}
      </div>
    </div>`;
}
// redraw after an edit: changed grades bounce, and the field that was changed keeps the focus
function bagRedraw(path) {
  const box = $("ecBag"), G = () => [...box.querySelectorAll(".bd-slotw .sim-grade, .bd-subh .sim-grade")], old = G().map(g => g.textContent), hadDup = !!box.querySelector(".bg-dup");
  renderBag();
  G().forEach((g, j) => { if (old[j] != null && g.textContent !== old[j]) replayClass(g, "chg"); });
  if (!hadDup) { replayClass(box.querySelector(".bg-dup"), "in"); replayClass(box.querySelector(".bd-slot.on .dupw"), "in"); }
  const fb = path && box.querySelector(`[data-g="${path}"] .dd-btn`); if (fb) fb.focus({ preventScroll: true });
}
function onBagInput(ev) {
  const t = ev.target, path = t.dataset && t.dataset.g, m = path && /^(\d+)[.](.+)$/.exec(path);
  if (!m || !BAG[+m[1]]) return;
  const n = +m[1], f = m[2], ec = BAG[n], v = t.value;
  let k;
  if (f === "cost") { BAG[n] = fixVals(Object.assign(newEcho(+v), { lv: ec.lv, set: ec.set || "", echo: "", subs: ec.subs })); }
  else if (f === "set") { const x = echoByName(ec.echo); ec.set = v; if (v && x && !(x.s || []).includes(v)) ec.echo = ""; }
  else if (f === "main") setMain(ec, v);
  else if (f === "lv") {   // the values follow the new level; substats past its limit go (Undo brings them back)
    const old = JSON.stringify(ec);
    ec.lv = +v; fixVals(ec);
    const cap = subCap(ec), lost = ec.subs.filter((s, j) => j >= cap && s.k).length;
    lvClip(ec);
    if (lost) setTimeout(() => undoBar(`${lost === 1 ? "A substat was" : lost + " substats were"} removed: a +${ec.lv} echo has ${cap}`, () => {
      const at = BAG.indexOf(ec); if (at < 0) return; BAG[at] = JSON.parse(old); bagSave(); if (state.view === "echoes" && ecTab.t === "bag") renderBag();
    }), 0);
  }
  else if ((k = /^subs[.](\d)[.]k$/.exec(f))) {
    if (subTaken(ec, v, +k[1])) { renderBag(); return; }
    const s = ec.subs[k[1]]; s.k = v; if (!(ROLLS[v] || []).includes(num(s.v, NaN))) s.v = "";
  }
  else if ((k = /^subs[.](\d)[.]v$/.exec(f))) ec.subs[k[1]].v = v;
  else return;
  bagSave(); bagRedraw(path);
}
// the echo picker's choice for a bag echo: the echo decides the cost (a new cost resets the main stat, the substats stay)
function bagPick(name) {
  const i = ep.slot, old = BAG[i], x = echoByName(name);
  if (!old || !x) return;
  const e = x.c === +old.cost ? old : (BAG[i] = Object.assign(newEcho(x.c), { lv: old.lv, subs: old.subs }));
  e.echo = x.n; fixVals(e);
  const s = x.s || [];
  e.set = [ep.set, old.set].find(n => n && s.includes(n)) || s[0] || "";
  ep.fresh = false; bagSave();
  closeEchoPicker(); renderBag();
  const box = $("ecBag");
  replayClass(box.querySelector(`.bd-slot[data-gslot="${i}"]`), "ping");
  replayClass(box.querySelector(".bd-edit"), "swap");
}
$("ecBag").addEventListener("change", e => { if (e.target.classList && e.target.classList.contains("cs")) onBagInput(e); });
$("ecBag").addEventListener("click", e => {
  const box = $("ecBag");
  if (e.target.closest("[data-gadd]")) {   // a new echo, straight into the picker (closing it without a pick drops it again)
    BAG.push(Object.assign(newEcho(4), { set: "", echo: "" })); bag.sel = BAG.length - 1; bagSave(); renderBag();
    popIn(box.querySelectorAll(".bd-edit"));
    openEchoPicker(bag.sel, true); ep.fresh = true;
    return;
  }
  const s = e.target.closest("[data-gslot]");
  if (s) {
    const n = +s.dataset.gslot;
    if (n !== bag.sel) { bag.sel = n; renderBag(); replayClass(box.querySelector(".bd-edit"), "swap"); }
    replayClass(box.querySelector(`.bd-slot[data-gslot="${n}"]`), "ping");
    return;
  }
  const pk = e.target.closest("[data-gpick]");
  if (pk) { openEchoPicker(+pk.dataset.gpick, true); return; }
  if (e.target.closest("[data-gdis]")) {   // every echo with nowhere to go at once; Undo puts them all back where they were
    const idx = [...bagInfo().dis.keys()].sort((a, b) => a - b); if (!idx.length) return;
    const old = BAG.slice(), sel = bag.sel;
    for (let j = idx.length - 1; j >= 0; j--) BAG.splice(idx[j], 1);
    bag.sel = 0; bagSave(); renderBag(); popIn(box.querySelectorAll(".bd-slotw"));
    undoBar(`${idx.length} echo${idx.length === 1 ? "" : "es"} removed from the bag`, () => {
      BAG.splice(0, BAG.length, ...old); bag.sel = sel; bagSave();
      if (state.view === "echoes" && ecTab.t === "bag") renderBag();
    });
    return;
  }
  const d = e.target.closest("[data-gdel]");
  if (!d) return;   // goes at once; the bar at the bottom can bring it back
  const n = +d.dataset.gdel, old = BAG[n]; if (!old) return;
  BAG.splice(n, 1); bagSave(); renderBag(); popIn(box.querySelectorAll(".bd-edit"));
  const xi = echoByName(old.echo);
  undoBar(`${xi ? xi.n : "Echo"} removed from the bag`, () => {
    BAG.splice(Math.min(n, BAG.length), 0, old); bag.sel = n; bagSave();
    if (state.view === "echoes" && ecTab.t === "bag") renderBag();
  });
});

// ---------- best builds: each resonator's five echoes together. Usefulness is the average of their echo grades (an
// empty slot counts 0%); rarity is the typical echo's odds (the geometric mean of the five, a slot without substats counting 1 in 1)
const best = { by: store.get("wuwa.bbSort") === "rare" ? "rare" : "use", sc: store.get("wuwa.bbScope") === "for" ? "for" : "all" };
const avName = I => /^Rover \(/.test(I.name) ? "Rover" : I.name;
// rarity "Overall" or "For them" (Best Echoes and Best Builds, rarity view)
// a one-piece toggle: the highlight slides to the picked option. The lists re-render on a switch, so it's drawn where it
// was last time (SEG_AT) and segGo() then moves it to the new one.
const SEG_AT = {};
const segSw = (id, items, val, attr, cls) => {
  const i = Math.max(0, items.findIndex(([v]) => v === val)), f = id in SEG_AT ? SEG_AT[id] : i; SEG_AT[id] = i;
  return `<div class="seg${cls ? " " + cls : ""}" id="${id}" role="group" style="--n:${items.length};--i:${f}" data-to="${i}"><span class="seg-ind"></span>${items.map(([v, l], j) => `<button type="button" class="seg-b${j === i ? " on" : ""}" ${attr}="${v}" aria-pressed="${j === i}">${l}</button>`).join("")}</div>`;
};
const segGo = root => root.querySelectorAll(".seg[data-to]").forEach(el => { void el.offsetWidth; el.style.setProperty("--i", el.dataset.to); el.removeAttribute("data-to"); });
// off (the usefulness view): still there but invisible, so nothing beside it moves; it fades in when rarity is picked
const SC_OFF = {};
const scope = (p, v, off, px = "") => { const id = px + p + "Scope", was = SC_OFF[id]; SC_OFF[id] = !!off;
  return segSw(id, [["all", "Overall"], ["for", "For them"]], v === "for" ? "for" : "all", "data-" + p + "sc", "sc-pills" + (off ? " off" : was ? " in" : "")); };
// the filters above a ranking, on one bar, each with its name: Rank by, Rarity (only when ranking by rarity: hidden but
// keeping its place otherwise, and fading in when rarity is picked), and Show at the right end (when signed in)
const SC_TIP = "Overall: how rare it is counting every substat.\n\nFor them: counting only the substats the resonator wearing it wants.";
const rankSw = (id, v, attr) => segSw(id, [["use", "Usefulness"], ["rare", "Rarity"]], v, attr);
const scGroup = (p, v, off, px = "") => { const was = SC_OFF[px + p + "Scope"]; return ["Rarity", scope(p, v, off, px), SC_TIP, off ? "off" : was ? "in" : ""]; };
const fbar = groups => { const g = groups.filter(x => x && x[1]); return g.length ? `<div class="fbar">${g.map(([l, seg, tip, cls]) =>
  `<div class="fb-g${cls ? " " + cls : ""}"><span class="fb-l">${l}${tip ? qi(tip) : ""}</span>${seg}</div>`).join("")}</div>` : ""; };
// how well a build is put together, beside its substats: game8's Sonata set options (best, good, alternative) for them,
// the main echo that goes with the set, and a recommended main stat on each echo. f: 0-1 (half sets, a quarter each for
// the main echo and main stats); mult: what the echo score is multiplied by (1 when it's all right, 0.6 at worst), so a
// well-set-up build keeps its score and one with the wrong set or a broken set bonus ranks lower. null without a guide.
// pieces worn toward a set's bonus at pc pieces: that set's own, plus any set whose pc-piece bonus is the same one (Molten
// Rift's 2-piece is Flaming Clawprint's: Fusion DMG +10%), so a guide's 2pc set can be filled by its twin. dedupe: the same
// echo twice counts once. .own(n): that set's own pieces only (to say when a twin stands in)
const fxKey = t => String(t || "").toLowerCase().replace(/[^a-z0-9%+]/g, "");
function setHave(echoes, dedupe) {
  const cnt = {};
  (dedupe ? setPieces(echoes) : (echoes || []).filter(q => q && q.set).map(q => ({ n: q.set }))).forEach(x => { cnt[x.n] = (cnt[x.n] || 0) + 1; });
  const fxOf = n => { const k = nameKey(n), F = (DATA && DATA.setFx) || {}; return F[n] || F[Object.keys(F).find(x => nameKey(x) === k)] || null; };
  const own = n => Object.entries(cnt).reduce((a, [m, c]) => a + (nameKey(m) === nameKey(n) ? c : 0), 0);
  const have = (n, pc) => { const F = fxOf(n), want = F && F[pc] ? fxKey(F[pc]) : "";
    return Object.entries(cnt).reduce((a, [m, c]) => { if (nameKey(m) === nameKey(n)) return a + c; const G = want && fxOf(m); return G && G[pc] && fxKey(G[pc]) === want ? a + c : a; }, 0); };
  have.own = own;
  return have;
}
function buildSetup(I, b) {
  const name = I.name, GS = ((g8Char(name) || {}).sets || []).filter(o => (o.p || []).length).slice(0, 6);
  if (!GS.length || !b || !Array.isArray(b.echoes)) return null;
  const have = setHave(b.echoes, true);   // the same echo twice counts once; a twin set with the same bonus counts
  const pcTxt = o => o.p.map(([n, pc]) => `${pc}pc ${n}`).join(" + ");
  const has = o => o.p.every(([n, pc]) => have(n, pc) >= pc);
  // its place among the options: sets rated the same are equally good
  const place = o => new Set(GS.filter(x => (x.r || 0) > (o.r || 0)).map(x => x.r)).size;
  const RANK = [1, .9, .8], why = [];
  // an echo on the card without its set filled in: the set can't be judged (unknown isn't wrong), so it counts as fine
  const noSet = b.echoes.filter(q => q && (q.echo || (q.subs || []).some(x => x.k)) && !q.set).length;
  let sets, aim = GS.filter(has).sort((a, c) => place(a) - place(c))[0];
  if (noSet && !aim) { sets = 1; aim = GS[0]; }
  else if (aim) {
    sets = RANK[Math.min(2, place(aim))];
    if (sets < 1) why.push(`${pcTxt(aim)} is their ${place(aim) === 1 ? "2nd" : "3rd"} choice of sets (best: ${pcTxt(GS[0])})`);
  } else {
    // no option complete: credit for the pieces of the closest one, at most 60% (a set bonus missing is a big loss)
    let bestP = 0, bestO = GS[0];
    GS.forEach(o => { const need = o.p.reduce((a, [, pc]) => a + pc, 0), got = o.p.reduce((a, [n, pc]) => a + Math.min(pc, have(n, pc)), 0);
      const v = need ? got / need * RANK[Math.min(2, place(o))] : 0; if (v > bestP) { bestP = v; bestO = o; } });
    sets = .6 * bestP; aim = bestO;
    const got = aim.p.map(([n, pc]) => [n, pc, have(n, pc)]).filter(([, pc, c]) => c < pc);
    why.push(bestP > 0 ? `Not a full recommended set: ${got.map(([n, pc, c]) => `${c} of ${pc} ${n}`).join(", ")}` : `Not wearing a recommended set (best: ${pcTxt(GS[0])})`);
  }
  // the main echo: in the first slot (its Echo Skill is the one used), half credit anywhere else
  let me = 1;
  if (aim && aim.e) {
    const k = nameKey(aim.e), first = b.echoes[0] && nameKey(b.echoes[0].echo || "") === k, any = b.echoes.some(q => q && nameKey(q.echo || "") === k);
    me = first ? 1 : any ? .5 : 0;
    if (me < 1) why.push(any ? `${aim.e} (their main echo) isn't in the first slot` : `Main echo isn't ${aim.e}`);
  }
  // main stats: each echo with one the guide recommends for its cost
  let mains = 1;
  try {
    const kit = Object.assign({}, EC.kits[nameKey(name)] || defaultKit(name), { el: I.el }), P = bParts(name, b, kit, I.wr), er = num(kit.er, 0);
    const E = b.echoes.filter(q => q && q.main && q.cost), off = [];
    E.forEach(q => { const r = okMains(name, I.el, +q.cost, P, er, q); if (r.length && !r.includes(q.main)) off.push(q); });
    if (E.length) mains = 1 - off.length / E.length;
    if (off.length) why.push(`${off.length} echo${off.length === 1 ? " has a main stat" : "es have main stats"} the guide doesn't recommend`);
  } catch (e) { }
  const f = .5 * sets + .25 * me + .25 * mains;
  return { f, mult: .6 + .4 * f, sets, me, mains, why };
}
const BB_WARN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3.5 2.5 20h19L12 3.5Z"/><path d="M12 10v4.5M12 17.5h.01"/></svg>';
function buildScores(fr) {   // fr: friends' builds too (who = their profile; I = who wears it, as their PC sent it)
  const out = [];
  Object.keys(BUILDS).map(key => ({ key, b: BUILDS[key] })).concat(fr ? olFriendBuilds() : []).forEach(({ key, b, I: I0, who }) => {
    if (!b || !Array.isArray(b.echoes) || !b.echoes.some(q => (q.subs || []).some(x => x.k && parseFloat(x.v) > 0))) return;
    let I, want, GR = [];
    try { I = I0 || buildInfoFor(key, b); want = echoWants(I, b); } catch (e) { return; }
    try { GR = echoGrades(I, b); } catch (e) { }
    const per = b.echoes.map((q, i) => ({ q, g: GR[i], r: echoRarity(q, want), rf: echoForOdds(q, want, I.name) }));
    let su = null; try { su = buildSetup(I, b); } catch (e) { }
    const sub = per.reduce((a, x) => a + (x.g ? x.g[2] : 0), 0) / 5, use = sub * (su ? su.mult : 1);
    const L = per.reduce((a, x) => a + (x.r && x.r.n > 1 ? Math.log10(x.r.n) : 0), 0) / 5;
    const Lf = per.reduce((a, x) => a + (x.rf && x.rf.n > 1 ? Math.log10(x.rf.n) : 0), 0) / 5;
    const g = ECHO_GRADES.find(t => use >= t[0] - 1e-9);
    // their stats as on the Attributes screen: typed on the build, else worked out from it
    const ty = b.stats || {}, typed = k => ty[k] !== "" && ty[k] != null && isFinite(parseFloat(ty[k]));
    let C = {}; try { C = calcStats(I.name, b, I.wr, I.el); } catch (e) { }
    const st = {}; ["hp", "atk", "def", "er", "cr", "cd"].forEach(k => { st[k] = typed(k) ? { v: parseFloat(ty[k]), t: true } : C[k] !== "" && C[k] != null ? { v: parseFloat(C[k]), t: false } : null; });
    out.push({ key, who, b, I, want, per, use, sub, su, st, grade: [g[1], g[2], use], n: Math.pow(10, L), nf: Math.pow(10, Lf), done: per.filter(x => x.g).length,
      cv: b.echoes.reduce((a, q) => a + echoCV(q), 0) });
  });
  return out;
}
let bbEcp = [];   // the hover cards of the echo rings drawn last
function renderBest(id = "ecBest") {   // ecBest: your builds (Echoes page); lbBest: everyone's (Leaderboard)
  const LB = id !== "ecBest", px = LB ? "lb" : "", lw = LB ? lb.w : "mine";
  olFbWant(lw);
  const all = buildScores(lw !== "mine").filter(x => lw === "all" || (lw === "friends") === !!x.who), box = $(id);
  bbEcp = [];
  const bar = [["Rank by", rankSw(px + "bbSort", best.by, "data-by")], scGroup("bb", best.sc, best.by !== "rare", px), LB && lbShow("bb")];   // the same bar with an empty list, so nothing moves
  if (!all.length) { box.innerHTML = `<div class="panel-head fb-head"><h2>Best builds</h2></div>${fbar(LB && olLbOn() ? bar : [])}<div class="empty" style="text-align:center">${lw === "friends" ? olLbEmpty() : "No builds with echo substats yet. Open a character from Collection and fill in their echoes: they show up here."}</div>`; segGo(box); return; }
  const FT = best.by === "rare" && best.sc === "for", NN = x => FT ? x.nf : x.n;
  const byUse = all.slice().sort((a, b) => b.use - a.use || b.n - a.n), byRare = all.slice().sort((a, b) => NN(b) - NN(a) || b.use - a.use);
  const l = best.by === "rare" ? byRare : byUse;
  const elIc = I => /^Rover \(/.test(I.name) && typeIcon(I.el) ? `<img class="bb-el" src="${esc(typeIcon(I.el))}" alt="" data-tip="${esc(I.el)}">` : "";
  const rTip = x => `About 1 in ${fmtOdds(NN(x))} for a typical echo of this build${FT ? ", counting only the substats " + esc(x.I.name) + " wants" : ""}: the geometric mean of its five echoes' odds (an echo without ${FT ? "wanted " : ""}substats counts as 1 in 1). Each echo's own odds are on the Best Echoes tab.`;
  const chip = x => rarChip({ n: NN(x) }, rTip(x)) || `<span class="ev-rar r0" style="--g:var(--fg-50)" data-tip="${esc(rTip(x))}"><span class="w">Common</span></span>`;
  const pill = x => gradePill(x.grade, `${DOT}the average of their five echo grades${x.done < 5 ? " (" + (5 - x.done) + " without substats count 0%)" : ""}${x.su && x.su.mult < .999 ? ", " + gPct(x.sub) + "%, less " + Math.round((1 - x.su.mult) * 100) + "% for how the build is set up" : ""}`);
  const suMark = x => x.su && x.su.mult < .999 ? `<i class="bb-su" data-tip="${esc("Setup: " + Math.round((1 - x.su.mult) * 100) + "% off the score\n\n" + x.su.why.map(w => "\u2022 " + w).join("\n") + "\n\nWithout this: " + gPct(x.sub) + "%")}">${BB_WARN}</i>` : "";
  const ST6 = [["hp", "HP"], ["atk", "ATK"], ["def", "DEF"], ["er", "Energy Regen", 1], ["cr", "Crit Rate", 1], ["cd", "Crit DMG", 1]];
  const stats = x => {
    const l = ST6.filter(([k]) => x.st[k]); if (!l.length) return "";
    const allT = l.every(([k]) => x.st[k].t), anyT = l.some(([k]) => x.st[k].t);
    const tip = allT ? "As typed on their build (the game's Attributes screen)." : (anyT ? "Some are worked out from their build" : "Worked out from their build") + ", so HP, ATK and DEF can be 1 or 2 off from the game. Type the game's numbers into the build's Stats for exact ones.";
    return `<div class="bb-stats" data-tip="${esc(tip)}">${l.map(([k, n, pc]) => `<span class="bb-st${x.st[k].t ? "" : " calc"}"><small>${n}</small><b>${pc ? (+x.st[k].v.toFixed(1)) + "%" : fmt(Math.round(x.st[k].v))}</b></span>`).join("")}</div>`;
  };
  // each echo's ring: its grade colour by usefulness, its rarity tier (Overall or For them) by rarity
  // pointing at a ring shows the whole echo: its grade (or rarity) for them, then its stats
  const card = (p, x) => {
    const r = FT ? p.rf : p.r, U = best.by !== "rare";
    // no "for <name>": the card opens from that resonator's own row, and Overall / For them is on the filter bar
    const sum = U ? (p.g ? `${gradePill(p.g)}<b>${gPct(p.g[2])}%</b>` : `<small>No substats yet</small>`)
      : `${rarChip(r) || `<span class="ev-rar r0" style="--g:var(--fg-50)"><span class="w">Common</span></span>`}${r ? `<b><small>1 in</small> ${fmtOdds(r.n)}</b>` : ""}`;
    return echoHeadHTML(p.q) + `<div class="ecs-g">${sum}</div>` + echoStatsHTML(p.q, U || FT ? x.want : null);
  };
  const ring = (p, x) => {
    const xi = echoByName(p.q.echo), img = xi && xi.i ? `<img src="${esc(xi.i)}" alt="">` : "", nm = xi ? xi.n : "Empty slot";
    const hov = bagBlank(p.q) ? `data-tip="${esc(nm)}"` : `data-tip="" data-ecp="${bbEcp.push(() => card(p, x)) - 1}"`;
    if (best.by !== "rare") return `<span class="bb-ec${p.g ? "" : " none"}${p.g && p.g[0] === "Divine" ? " my" : p.g && p.g[0] === "Godly" ? " ur" : ""}" style="--g:${p.g ? p.g[1] : "var(--input)"}" ${hov}>${img}</span>`;
    const r = FT ? p.rf : p.r, t = rarTier(r);
    return `<span class="bb-ec${r ? "" : " none"}${t && t.lvl >= 5 ? " my" : t && t.lvl >= 4 ? " ur" : ""}" style="--g:${t ? t.col : r ? "color-mix(in oklab,var(--fg) 22%,transparent)" : "var(--input)"}" ${hov}>${img}</span>`;
  };
  // the top 3 on a podium, by the sort picked (the same cards as Best Echoes), with their stats and five echoes
  const U = best.by !== "rare", MED = ["var(--five)", "var(--four)", "var(--three)"];
  const big = x => U ? `<span class="rk-odds" style="color:${x.grade[1]}">${gPct(x.use)}<small style="margin:0 0 0 1px">%</small>${suMark(x)}</span>`
    : `<span class="rk-odds"><small>1 in</small> ${fmtOdds(NN(x))}<small style="margin:0 0 0 3px">per echo</small></span>`;
  const pod = l.length >= 3 ? l.slice(0, 3) : [], mx = lbMixed(l);
  const podium = pod.length ? `<div class="rk-pod">${pod.map((x, j) => `<div class="rk-card bb-pc p${j + 1}${lbMine(x, mx)}" ${lbAct(x, `data-bb="${esc(x.key)}"`)} style="--m:${MED[j]}">
      <span class="rk-medal">${j + 1}</span>${avatar(avName(x.I), x.I.q)}
      <span class="bb-nm">${esc(x.I.name)}${elIc(x.I)}</span>${lbTag(x, mx)}
      ${big(x)}<span class="rk-tags">${U ? pill(x) : chip(x)}</span>
      <span class="bb-ecs">${x.per.map(p => ring(p, x)).join("")}</span>${stats(x)}</div>`).join("")}</div>` : "";
  // the rows under the podium: one column each for who, their echoes, the grade (or rarity), the score it's ranked by and CV
  const rows = l.slice(pod.length).map((x, j) => `<div class="bb-row${lbMine(x, mx)}" ${lbAct(x, `data-bb="${esc(x.key)}"`)}>
      <span class="rk-n">${j + pod.length + 1}</span>
      <span class="rk-who">${avatar(avName(x.I), x.I.q)}<span class="bb-whot"><span class="bb-wn"><span>${esc(x.I.name)}</span>${elIc(x.I)}</span>${lbTag(x, mx)}</span></span>
      <span class="bb-ecs">${x.per.map(p => ring(p, x)).join("")}</span>
      <span class="bb-tier">${U ? pill(x) : chip(x)}</span>
      ${U ? `<span class="bb-sc" style="color:${x.grade[1]}">${suMark(x)}${gPct(x.use)}<small>%</small></span>` : `<span class="bb-sc"><small>1 in</small> ${fmtOdds(NN(x))}</span>`}
      <span class="bb-cv" data-tip="Crit Value of the five echoes">${x.cv.toFixed(1)}</span></div>`).join("");
  const head = rows ? `<div class="bb-hd" aria-hidden="true"><span>#</span><span>Resonator</span><span class="bb-h-ecs">Echoes</span><span class="bb-h-tier">${U ? "Grade" : "Rarity"}</span>
      <span class="bb-h-sc" data-tip="${U ? "What they're ranked by: how useful their five echoes are for them, on average" : "What they're ranked by: how rare a typical echo of the build is"}">${U ? "Score" : "Odds per echo"}</span><span class="bb-h-cv" data-tip="Crit Value of the five echoes">CV</span></div>` : "";
  const help = "Each resonator's five echoes.\n\nUsefulness is judged for that resonator: the average of their five echo grades (Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder). An empty slot or one without substats counts as 0%, so a full build ranks above a half-done one.\n\nHow the build is set up counts too: a Sonata set their guide recommends (its 2nd or 3rd choice counts a little less, a missing or broken set bonus a lot), its main echo in the first slot and recommended main stats. Up to 40% comes off for those, shown by the warning sign beside the score.\n\nRarity is how lucky the echoes are: the odds of a typical echo of the build (the geometric mean of the five), with the same tiers and gems as single echoes. Overall counts how good all their substat rolls are, the same whoever wears them. For them counts only the substats that resonator wants: getting those exact ones, rolled this well.\n\nClick a resonator to open their build.";
  box.innerHTML = `<div class="panel-head fb-head"><h2 class="hq">Best builds${qi(help)}</h2></div>${fbar(bar)}
    ${podium}${rows ? `<div class="bb-list">${head}${rows}</div>` : ""}`;
  segGo(box);
}
["ecBest", "lbBest"].forEach(id => {
  $(id).addEventListener("click", e => {
    if (lbGo(e, () => renderBest(id), id, ".rk-card, .bb-row")) return;
    const sc = e.target.closest("[data-bbsc]");
    if (sc) { if (best.sc !== sc.dataset.bbsc) { best.sc = sc.dataset.bbsc; store.set("wuwa.bbScope", best.sc); renderBest(id); popIn($(id).querySelectorAll(".rk-card, .bb-row")); } return; }
    const s = e.target.closest("[data-by]");
    if (s) { if (best.by !== s.dataset.by) { best.by = s.dataset.by; store.set("wuwa.bbSort", best.by); renderBest(id); popIn($(id).querySelectorAll(".rk-card, .bb-row")); } return; }
    const c = e.target.closest("[data-bb]"); if (!c) return;
    bld.key = c.dataset.bb; bld.b = null; bld.slot = 0;
    location.hash = "#build/" + c.dataset.bb;
  });
  $(id).addEventListener("mouseover", e => {
    const a = e.target.closest("[data-ecp]"), f = a && bbEcp[+a.dataset.ecp];
    if (f) ecPop.show(a, f(), a.classList.contains("my") ? "my" : a.classList.contains("ur") ? "ur" : ""); else if (ecPop.cur) ecPop.hide();
  });
  $(id).addEventListener("mouseleave", () => ecPop.hide());
  $(id).addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-bb]")) { e.preventDefault(); e.target.click(); } });

});

// ---------- rarest echoes: every echo on every build, ranked by how lucky its substat rolls are (the same whoever wears it)
const rare = { who: "", all: false, by: store.get("wuwa.rkSort") === "rare" ? "rare" : "use", sc: store.get("wuwa.rkScope") === "for" ? "for" : "all" };
function buildInfoFor(key, b) {   // buildInfo() for any build, not only the open one
  const k0 = bld.key, b0 = bld.b;
  bld.key = key; bld.b = b;
  try { return buildInfo(); } finally { bld.key = k0; bld.b = b0; }
}
function rareEchoes(fr) {
  const out = [];
  Object.keys(BUILDS).map(key => ({ key, b: BUILDS[key] })).concat(fr ? olFriendBuilds() : []).forEach(({ key, b, I: I0, who }) => {
    if (!b || !Array.isArray(b.echoes) || !b.echoes.some(q => (q.subs || []).some(x => x.k && parseFloat(x.v) > 0))) return;
    let I, want, GR = [];
    try { I = I0 || buildInfoFor(key, b); want = echoWants(I, b); } catch (e) { return; }
    try { GR = echoGrades(I, b); } catch (e) { }
    b.echoes.forEach((q, i) => {
      const r = echoRarity(q, want);
      const rf = echoForOdds(q, want, I.name);
      if (r && isFinite(r.n)) out.push({ key, who, i, q, I, want, r, t: rarTier(r), g: GR[i], rf, tf: rarTier(rf) });
    });
  });
  return out.sort((a, b) => b.r.n - a.r.n);
}
function renderRare(id = "ecRare") {   // ecRare: your echoes (Echoes page); lbRare: everyone's (Leaderboard)
  const LB = id !== "ecRare", px = LB ? "lb" : "", lw = LB ? lb.w : "mine";
  olFbWant(lw);
  const all = rareEchoes(lw !== "mine").filter(x => lw === "all" || (lw === "friends") === !!x.who), box = $(id);
  const owners = [...new Map(all.map(x => [x.key, x.I])).entries()].sort((a, b) => a[1].name.localeCompare(b[1].name));
  if (rare.who && !owners.some(([k]) => k === rare.who)) rare.who = "";
  const U = rare.by === "use", FT = !U && rare.sc === "for", gs = x => x.g ? x.g[2] : -1;
  // the rarity shown: overall (the same whoever wears it) or for the one wearing it (only their wanted substats)
  const R = x => FT ? x.rf || { n: 1, k: 0, who: x.I.name } : x.r, T = x => FT ? x.tf : x.t;
  const l = (rare.who ? all.filter(x => x.key === rare.who) : all).slice().sort(U ? (a, b) => gs(b) - gs(a) || b.r.n - a.r.n : (a, b) => R(b).n - R(a).n || gs(b) - gs(a));
  const pic = I => /^Rover \(/.test(I.name) ? "Rover" : I.name;
  const help = (LB ? "Every echo on your and your friends' builds that has substats." : "Every echo on your builds that has substats.") + " Sort them two ways:\n\nBy usefulness: the grade it gets for whoever wears it (Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder), from how close its substats come to the best five for them.\n\nBy rarity: how lucky it is, about 1 in how many echoes is this lucky (from the game's published odds). Two ways:\nOverall: how good its substat rolls are, whichever stats they are, so it's the same whoever wears it.\nFor them: only the substats the one wearing it wants count: getting those exact ones, rolled this well. Stats they don't use are dimmed.\n\nA rare echo isn't always the best one: the grade badge is what it's worth to them. Click an echo to open that build.";
  const tally = {}; l.forEach(x => { const t = T(x); if (t) tally[t.lvl] = (tally[t.lvl] || 0) + 1; });
  const gTally = {}; l.forEach(x => { if (x.g) gTally[x.g[0]] = (gTally[x.g[0]] || 0) + 1; });
  // how many of each grade (usefulness) or rarity tier (rarity), as tiles under the head
  const sumL = U ? ECHO_GRADES.map(t => [gTally[t[1]] || 0, `<span class="sim-grade sm${t[1] === "Divine" ? " dv" : ""}" style="--g:${t[2]}">${t[1]}</span>`, t[1], t[2]])
    : [...RAR_TIERS.map((t, j) => [tally[j + 1] || 0, `<span class="ev-rar r${j + 1}" style="--g:${t[1]}"><span class="w">${t[0]}</span></span>`, t[0], t[1]]).reverse(),
       [l.filter(x => !T(x)).length, `<span class="ev-rar r0" style="--g:var(--fg-50)"><span class="w">Common</span></span>`, "Common", "var(--fg-50)"]];
  const sum = l.length ? `<span class="rk-tot"><b>${l.length}</b>${l.length === 1 ? "echo" : "echoes"}</span>${sumL.filter(([n]) => n).map(([n, chip, name, col], j) =>
    `<span class="rk-st" style="--d:${j * 40}ms;--gc:${col}" data-tip="${n} of ${l.length} (${Math.round(n / l.length * 100)}%) ${n === 1 ? "is" : "are"} ${name}${name === "Common" ? " (under 1 in 100)" : ""}${U || FT ? " for whoever wears them" : ""}">${chip}<b>${n}</b><i style="--w:${(n / l.length * 100).toFixed(1)}%"></i></span>`).join("")}` : "";
  const filter = owners.length > 1 ? csel(`id="${px}rkWho"`, [["", "All resonators"], ...owners.map(([k, I]) => { const w = (all.find(x => x.key === k) || {}).who; return [k, I.name + (w ? DOT + olName(w) : "")]; })], rare.who,
    { icon: k => k ? ICONS[pic(owners.find(o => o[0] === k)[1])] || "" : "", cls: "rk-who-sel" }) : "";
  const fvS = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
  const tierOf = (k, v) => { const R = ROLLS[k]; if (!R || !(v > 0)) return 0; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return simTier({ k, i: bi, L: R.length }); };
  const subs = x => `<span class="rk-subs">${x.q.subs.filter(s => s.k && parseFloat(s.v) > 0)
    .map(s => `<span class="rk-sub t${tierOf(s.k, num(s.v))}${FT && !x.want[s.k] ? " off" : ""}">${esc(subLabel(s.k))} <b>${fvS(s.k, s.v)}</b></span>`).join("")}</span>`;
  const slot = x => { const xi = echoByName(x.q.echo), si = setIconSrc(x.q.set);
    return `<span class="bd-slot ${xi ? "has" : ""}"${echoTip(x.q)}>${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${x.q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>`; };
  const ename = x => { const xi = echoByName(x.q.echo); return esc(xi ? xi.n : "Cost " + x.q.cost + " echo"); };
  const mx = lbMixed(l);
  const who = x => `<span class="rk-who">${avatar(pic(x.I), x.I.q)}<span>${esc(x.I.name)}</span>${lbTag(x, mx)}</span>`;
  const odds = x => `<span class="rk-odds"><small>1 in</small> ${fmtOdds(R(x).n)}</span>`;
  const pct = x => `<span class="rk-odds" style="color:${x.g ? x.g[1] : "var(--fg-50)"}">${x.g ? gPct(x.g[2]) : 0}<small style="margin:0 0 0 1px">%</small></span>`;
  const big = x => U ? pct(x) : odds(x);
  const glow = x => { if (U) return !x.g ? "" : x.g[0] === "Divine" ? " my" : x.g[0] === "Godly" ? " ur" : ""; const t = T(x); return t && t.lvl >= 5 ? " my" : t && t.lvl >= 4 ? " ur" : ""; };
  const MED = ["var(--five)", "var(--four)", "var(--three)"];
  const pod = l.length >= 3 ? l.slice(0, 3) : [];
  const podium = pod.length ? `<div class="rk-pod">${pod.map((x, j) => `<div class="rk-card p${j + 1}${glow(x)}${lbMine(x, mx)}" ${lbAct(x, `data-rk="${esc(x.key)}|${x.i}"`)} style="--m:${MED[j]}">
      <span class="rk-medal">${j + 1}</span>${slot(x)}
      <span class="rk-name"><b>${ename(x)}</b><span>${esc(x.q.set || "No Sonata set")}</span></span>${who(x)}
      ${big(x)}<span class="rk-tags">${U ? gradePill(x.g) : rarChip(R(x)) || `<span class="rk-none">Common</span>`}</span>${subs(x)}</div>`).join("")}</div>` : "";
  const rest = l.slice(pod.length), shown = rare.all ? rest : rest.slice(0, 17);
  const rows = shown.map((x, j) => `<div class="rk-row${glow(x)}${lbMine(x, mx)}" ${lbAct(x, `data-rk="${esc(x.key)}|${x.i}"`)}>
      <span class="rk-n">${j + pod.length + 1}</span>${slot(x)}
      <span class="rk-name"><b>${ename(x)}</b><span>${esc(x.q.set || "No Sonata set")}</span></span>${who(x)}${subs(x)}
      ${U ? `<span class="rk-g">${gradePill(x.g)}${x.g ? `<span class="rk-pct">${gPct(x.g[2])}%</span>` : ""}</span>`
        : `<span class="rk-rar">${rarChip(R(x)) || `<span class="rk-none">Common</span>`}${odds(x)}</span>`}</div>`).join("");
  const more = rest.length > shown.length ? `<button class="btn-sm rk-more" data-rkall>Show all ${l.length}</button>` : rare.all && rest.length > 17 ? `<button class="btn-sm rk-more" data-rkall>Show top 20</button>` : "";
  box.innerHTML = `<div class="panel-head fb-head"><h2 class="hq">Best echoes${qi(help)}</h2></div>${fbar([["Rank by", rankSw(px + "rkSort", rare.by, "data-rkby")], scGroup("rk", rare.sc, U, px), LB && lbShow("rk")])}
    ${sum || filter ? `<div class="rk-sum">${sum}${filter ? `<span class="rk-fl">${filter}</span>` : ""}</div>` : ""}${l.length ? podium + (rows ? `<div class="rk-list">${rows}</div>` : "") + more
      : `<div class="empty" style="text-align:center">${lw === "friends" ? olLbEmpty() : "No echoes with substats yet. Open a character from Collection and fill in their echoes: they show up here."}</div>`}`;
  segGo(box);
}
["ecRare", "lbRare"].forEach(id => {
  $(id).addEventListener("change", e => { if (/rkWho$/.test(e.target.id)) { rare.who = e.target.value; rare.all = false; renderRare(id); popIn($(id).querySelectorAll(".rk-card, .rk-row")); } });
  $(id).addEventListener("click", e => {
    if (lbGo(e, () => renderRare(id), id, ".rk-card, .rk-row")) return;
    const sc = e.target.closest("[data-rksc]");
    if (sc) { if (rare.sc !== sc.dataset.rksc) { rare.sc = sc.dataset.rksc; store.set("wuwa.rkScope", rare.sc); renderRare(id); popIn($(id).querySelectorAll(".rk-card, .rk-row")); } return; }
    const sb = e.target.closest("[data-rkby]");
    if (sb) { if (rare.by !== sb.dataset.rkby) { rare.by = sb.dataset.rkby; store.set("wuwa.rkSort", rare.by); renderRare(id); popIn($(id).querySelectorAll(".rk-card, .rk-row")); } return; }
    if (e.target.closest("[data-rkall]")) { rare.all = !rare.all; renderRare(id); if (rare.all) popIn($(id).querySelectorAll(".rk-row")); return; }
    const c = e.target.closest("[data-rk]"); if (!c) return;
    const [key, i] = c.dataset.rk.split("|");
    bld.key = key; bld.b = null; bld.slot = +i; bld.flash = +i;
    location.hash = "#build/" + key;
  });
  $(id).addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-rk]")) { e.preventDefault(); e.target.click(); } });
});
function setPath(obj, path, val) {
  const p = path.split(".");
  let o = obj;
  for (let i = 0; i < p.length - 1; i++) o = o[p[i]];
  o[p[p.length - 1]] = val;
}
function onEchoInput(e) {
  const t = e.target, path = t.dataset && t.dataset.p;
  if (!path) return;
  if (path === "cur") { EC.cur = t.value; ecSave(); renderEchoes(); return; }
  if (path.indexOf("kit.") === 0) {
    const k = ecKey();
    if (!EC.kits[k]) EC.kits[k] = Object.assign(defaultKit(EC.cur), { name: EC.cur });
    EC.kits[k][path.slice(4)] = t.value;
    EC.kits[k].known = true; EC.kits[k].sure = true;
  } else {
    const c = ecChar(), which = path[0];
    if (/^[AB][.]cost$/.test(path)) { c[which] = keepMain(fixVals(Object.assign(newEcho(+t.value), { lv: c[which].lv, subs: c[which].subs, set: c[which].set })), c[which].main); }
    else if (/^[AB][.]main$/.test(path)) { c[which].main = t.value; fixVals(c[which]); }
    else if (/^[AB][.]echo$/.test(path)) {
      const x = echoByName(t.value), o = c[which];
      if (x && +x.c !== +o.cost) c[which] = keepMain(fixVals(Object.assign(newEcho(x.c), { lv: o.lv, subs: o.subs, set: o.set, from: o.from })), o.main);
      c[which].echo = t.value;
      if (x && (x.s || []).length === 1) c[which].set = x.s[0];
    }
    else if (/^[AB][.]lv$/.test(path)) { c[which].lv = +t.value; fixVals(c[which]); lvClip(c[which]); }
    else if (/^[AB][.]subs[.]\d+[.]k$/.test(path)) {   // new substat type: keep the value only if that stat can roll it
      const j = +path.split(".")[2], s = c[which].subs[j];
      if (subTaken(c[which], t.value, j)) { renderEchoes(); return; }
      s.k = t.value;
      if (!(ROLLS[s.k] || []).includes(num(s.v, NaN))) s.v = "";
    }
    else setPath(c, path, t.value);
  }
  ecSave();
  if (t.dataset.re) renderEchoes(); else renderEchoOut();
}
$("ecSimBox").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-simtop]")) { e.preventDefault(); e.target.click(); } });
$("ecSimBox").addEventListener("click", e => {
  if (e.target.closest("[data-tune]")) { simTune(); return; }
  const stp = e.target.closest("[data-simtop]");
  if (stp) {
    const x = (SIM.stats.top10 || [])[+stp.dataset.simtop]; if (!x) return;
    SIM.last = simFromTop(x); renderSim();
    const sb = $("ecSim"); if (sb.getBoundingClientRect().top < 60) sb.scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "start" });
    popIn(sb.querySelectorAll(".sim-row")); const g = sb.querySelector(".sim-rk"); if (g) replayClass(g, "pop");
    return;
  }
  const sr = e.target.closest("[data-simreset]");
  if (sr) { if (armed(sr, "Click again to reset")) { SIM.stats = { n: 0, dc: 0, best: 0, top: 0 }; simSave(); renderSim(); } }
});
$("view-echoes").addEventListener("input", e => { if (e.target.tagName === "INPUT") onEchoInput(e); });
$("view-echoes").addEventListener("change", e => { if (e.target.classList && e.target.classList.contains("cs")) onEchoInput(e); });
$("view-echoes").addEventListener("click", e => {
  const cl = e.target.closest("[data-clear]");
  if (cl) {   // clears at once; the bar at the bottom can bring it back
    const c = ecChar(), w = cl.dataset.clear, key = ecKey(), old = JSON.stringify(c[w]);
    c[w] = newEcho(c[w].cost);   // same as a fresh card: cost kept, default main stat, no substats
    ecSave(); renderEchoCard(w); renderEchoOut();
    undoBar(w === "A" ? "Equipped Echo cleared" : "New Echo cleared", () => {
      if (!EC.chars[key]) return;
      EC.chars[key][w] = JSON.parse(old); ecSave();
      if (ecKey() === key) { renderEchoCard(w); renderEchoOut(); }
    });
    return;
  }
  const eq = e.target.closest("[data-equip]");
  if (eq) {   // New Echo goes on the build in place of the equipped one; the two cards trade places
    if (eq.disabled) return;
    const c = ecChar(), key = ecKey(), bb = BUILDS[key], i = c.A.from;
    if (!bb || i == null || !bb.echoes[i]) return;
    const was = { slot: JSON.stringify(bb.echoes[i]), stats: JSON.stringify(bb.stats || {}), A: JSON.stringify(c.A), B: JSON.stringify(c.B), S: JSON.stringify(c.S), bag: JSON.stringify(BAG) };
    // from the Bag (and not changed since): it leaves the Bag, and the echo it replaces takes its place there
    const bn = c.B.bag != null && BAG[c.B.bag] && echoSig(BAG[c.B.bag]) && echoSig(BAG[c.B.bag]) === echoSig(c.B) ? c.B.bag : null;
    const pick = o => fixVals({ cost: o.cost, lv: o.lv, main: o.main, mainV: o.mainV, secV: o.secV, set: o.set || "", echo: o.echo || "", subs: JSON.parse(JSON.stringify(o.subs)) });
    const kit = ecKit(), C0 = buildCalcFor(key, bb);
    bb.echoes[i] = pick(c.B);
    // numbers read in the game wearing the old echo move by what the swap changes (stats, Sonata bonuses and all)
    const C1 = buildCalcFor(key, bb), d = k => { const a = parseFloat(C0[k]), b = parseFloat(C1[k]); return isFinite(a) && isFinite(b) ? b - a : 0; };
    const moved = (v, dv, flat) => { const x = parseFloat(v); return v === "" || v == null || !isFinite(x) ? v : String(flat ? Math.round(x + dv) : +(x + dv).toFixed(1)); };
    const st = bb.stats || {};
    ["hp", "atk", "def"].forEach(k => { st[k] = moved(st[k], d(k), true); });
    ["er", "cr", "cd", "elem", "heal", "skillD", "basicD", "heavyD", "libD"].forEach(k => { st[k] = moved(st[k], d(k)); });
    buildSave();
    const SK = { total: kit.stat, cr: "cr", cd: "cd", elem: "elem", heal: "heal", er: "er", basic: "basicD", heavy: "heavyD", skill: "skillD", lib: "libD" };
    Object.entries(SK).forEach(([k, b]) => { c.S[k] = moved(c.S[k], d(b), k === "total"); });
    const cnt = setCounts(setPieces(bb.echoes));
    c.S.sets = Object.entries(cnt).sort((a, b) => b[1] - a[1]).map(([n, k]) => ({ n, c: String(k) }));
    c.A = Object.assign(pick(bb.echoes[i]), { from: i });
    c.B = pick(JSON.parse(was.slot));
    if (bn != null) { BAG[bn] = JSON.parse(was.slot); bagSave(); c.B.bag = bn; }
    ecSave(); renderEchoes();
    popIn([$("ecA"), $("ecB")]);
    undoBar(`Equipped on ${EC.cur}'s build${bn != null ? ", the old one is in your Bag" : ""}`, () => {
      const b2 = BUILDS[key], c2 = EC.chars[key]; if (!b2 || !c2) return;
      b2.echoes[i] = JSON.parse(was.slot); b2.stats = JSON.parse(was.stats); buildSave();
      c2.A = JSON.parse(was.A); c2.B = JSON.parse(was.B); c2.S = JSON.parse(was.S); ecSave();
      if (bn != null) { BAG.splice(0, BAG.length, ...JSON.parse(was.bag)); bagSave(); }
      if (ecKey() === key && state.view === "echoes") renderEchoes();
    });
    return;
  }
  const ba = e.target.closest("[data-ecbagall]");
  if (ba) { ecBagAll.on = ba.dataset.ecbagall === "all"; renderEchoCard("B"); segGo($("ecB")); popIn($("ecB").querySelectorAll(".ec-frbag .bd-slotw")); return; }
  const fbg = e.target.closest("[data-frombag]");
  if (fbg) {   // a Bag echo into New Echo
    const n = +fbg.dataset.frombag, q = BAG[n]; if (!q) return;
    const c = ecChar();
    c.B = JSON.parse(JSON.stringify({ cost: q.cost, lv: q.lv, main: q.main, mainV: q.mainV, secV: q.secV, set: q.set || "", echo: q.echo || "", subs: q.subs }));
    c.B.bag = n;
    ecSave(); renderEchoCard("B"); renderEchoOut();
    replayClass($("ecB").querySelector(`.bd-slot[data-frombag="${n}"]`), "ping");
    return;
  }
  const fr = e.target.closest("[data-from]");
  if (fr) {   // load one of the build card's echoes into Equipped Echo
    const i = +fr.dataset.from, q = (BUILDS[ecKey()] || { echoes: [] }).echoes[i];
    if (!q) return;
    const c = ecChar();
    c.A = JSON.parse(JSON.stringify({ cost: q.cost, lv: q.lv, main: q.main, mainV: q.mainV, secV: q.secV, set: q.set || "", echo: q.echo || "", subs: q.subs }));
    c.A.from = i;
    ecSave(); renderEchoCard("A"); renderEchoCard("B"); segGo($("ecB")); renderEchoOut();   // B: its Bag row follows the cost
    replayClass($("ecA").querySelector(`.bd-slot[data-from="${i}"]`), "ping");
    popIn([...$("ecA").children].slice(3));
    return;
  }
  const fb = e.target.closest("[data-fillb]");
  if (fb) {   // two clicks, since it overwrites what's typed in
    if (!fb.dataset.armed) {
      fb.dataset.armed = "1"; fb.textContent = "Click again to replace"; fb.classList.add("warn");
      setTimeout(() => { if (fb.isConnected) { delete fb.dataset.armed; fb.textContent = "Fill from build"; fb.classList.remove("warn"); } }, 3000);
      return;
    }
    const bb = BUILDS[ecKey()];
    if (bb) { fillFromBuild(ecChar().S, ecKit(), bb); ecSave(); renderEchoStats(); renderEchoOut(); playMotion($("ecStats"), null); }
    return;
  }
  const b = e.target.closest(".sw[data-sw]"); if (!b) return;
  ecChar().S.sig = b.getAttribute("aria-checked") !== "true";
  ecSave(); renderEchoStats(); renderEchoOut();
});

