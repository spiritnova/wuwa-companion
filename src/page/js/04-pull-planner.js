// ================================================================== pull planner
// 5-star odds per pull. Official (the in-game Convene rules, the same for every featured banner): 0.8% base, 1.8% on average
// counting the guarantee, a 5-star by pull 80. A flat 0.8% up to 80 would average only 1.69%, so the odds climb before 80;
// the game doesn't say how. This climb (+4% a pull from pull 68) is fitted to give the official 1.8% average (1.80%).
const BASE5 = 0.008, SOFT_START = 68, SOFT_STEP = 0.04, HARD5 = 80;
const rate5 = n => n >= HARD5 ? 1 : n < SOFT_START ? BASE5 : Math.min(1, BASE5 + SOFT_STEP * (n - SOFT_START + 1));
// P[N] = chance of having >= target featured copies after N more pulls
function planCurve(pity, guar, weapon, target, maxN) {
  const K = HARD5, idx = (k, g, c) => (c * 2 + g) * K + k;
  let d = new Float64Array(K * 2 * target);
  d[idx(pity, guar ? 1 : 0, 0)] = 1;
  let done = 0;
  const out = [0];
  for (let n = 1; n <= maxN; n++) {
    const nd = new Float64Array(d.length);
    for (let c = 0; c < target; c++) for (let g = 0; g < 2; g++) for (let k = 0; k < K; k++) {
      const m = d[idx(k, g, c)];
      if (!m) continue;
      const p = rate5(k + 1);
      if (p < 1) nd[idx(k + 1, g, c)] += m * (1 - p);
      const win = weapon || g ? p : p / 2;          // featured 5-star
      if (c + 1 >= target) done += m * win; else nd[idx(0, 0, c + 1)] += m * win;
      if (!weapon && !g) nd[idx(0, 1, c)] += m * p / 2;   // lost the 50/50 -> next one guaranteed
    }
    d = nd;
    out.push(Math.min(1, done));
  }
  return out;
}
// ---------- luck against other players: out of everyone who made the same n pulls (from the same pity), the share who got
// fewer than your c wanted 5-stars (the featured one on the Featured Resonator banner, any 5-star elsewhere); ties count half.
// Exact, from the same official odds as the Planner. null for banners with other rules (beginner and selector ones).
const _luck = {};
// pulls between 5-stars: their average and spread (from the official odds), for long runs where the exact sum gets slow
const luckMoments = () => luckMoments.v || (luckMoments.v = (() => { let sv = 1, mu = 0, m2 = 0; for (let p = 1; p <= HARD5; p++) { const r = rate5(p), pr = sv * r; mu += p * pr; m2 += p * p * pr; sv *= 1 - r; } return [mu, m2 - mu * mu]; })());
const normCdf = z => { const t = 1 / (1 + .3275911 * Math.abs(z) / Math.SQRT2), y = 1 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - .284496736) * t + .254829592) * t * Math.exp(-z * z / 2); return z >= 0 ? (1 + y) / 2 : (1 - y) / 2; };
function luckPct(n, c, weapon, pity0 = 0, guar0 = false, fast = false) {
  if (!(n > 0)) return null;
  if (fast && n > 1000) {   // past 500 pulls the count of 5-stars is as good as a bell curve: same answer, instantly
    const [mu, v5] = luckMoments(), m = weapon ? mu : 1.5 * mu, v = weapon ? v5 : 1.5 * v5 + .25 * mu * mu;
    const N = n + pity0 + (guar0 && !weapon ? .5 * mu : 0), E = N / m + (v - m * m) / (2 * m * m), sd = Math.sqrt(N * v / (m * m * m));
    return Math.max(0, Math.min(1, normCdf((c - E) / sd)));
  }
  const key = [n, c, weapon ? 1 : 0, pity0, guar0 ? 1 : 0].join(":");
  if (_luck[key] == null) {
    const A = c > 0 ? planCurve(pity0, guar0, weapon, c, n)[n] : 1, B = planCurve(pity0, guar0, weapon, c + 1, n)[n];
    _luck[key] = Math.max(0, Math.min(1, (1 - A) + .5 * (A - B)));
  }
  return _luck[key];
}
const LUCK_POOLS = [1, 2, 3, 4];
const wantedFives = p => p.type === FEATURED_RES ? p.fives.filter(f => f.status !== "lost").length : p.fives.length;
const poolLuck = p => p && LUCK_POOLS.includes(p.type) ? luckPct(p.total, wantedFives(p), p.type !== FEATURED_RES) : null;
const luckWord = v => v >= .9 ? "Blessed" : v >= .7 ? "Lucky" : v >= .4 ? "Average" : v >= .15 ? "Unlucky" : "Cursed";
// wGoal: on the resonator banner, how many copies of their signature weapon you also want (0 = none)
const plan = Object.assign({ b: 1, ast: "", lun: "", tides: "", tidesW: "", days: "", play: true, goal: 1, wGoal: 0, oscB: {}, subEnd: 0, renew: true, agUse: true }, JSON.parse(store.get("wuwa.plan") || "{}"));
plan.pity = 0; plan.pityW = 0; plan.guar = false; plan.mine = true;   // pity follows your history until you edit it
function planFromHistory() {
  const p = pools.find(x => x.type === plan.b), w = pools.find(x => x.type === 2);
  plan.pity = p ? p.p5 : 0; plan.guar = !!(p && p.guaranteed && plan.b === FEATURED_RES); plan.mine = true;
  plan.pityW = w ? w.p5 : 0;   // the weapon banner's own pity, for a resonator + signature weapon plan
}
const goalLabel = (w, g) => w ? "R" + g : g === 1 ? "Featured 5" + STAR : "S" + (g - 1);
const tideKey = () => plan.b === 2 ? "tidesW" : "tides";   // Forging Tides (weapon) and Radiant Tides are separate
const num = (v, d = 0) => { const x = parseFloat(v); return isFinite(x) ? x : d; };
// ---------- redemption codes: the ones that work right now, and which of them this profile has used
const rcUsed = new Set(JSON.parse(store.get("wuwa.codes") || "[]"));
function rcList() {
  return [].concat((DATA && DATA.codes) || []).filter(x => x && x.c).map(x => ({ c: String(x.c), ast: +x.ast || 0,
    r: !Array.isArray(x.r) ? [] : x.r.length && !Array.isArray(x.r[0]) ? [x.r] : x.r }));
}
const rcUnclaimed = () => rcList().filter(x => !rcUsed.has(x.c)).reduce((a, x) => a + x.ast, 0);
const COPY_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>';
const TICK_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"/></svg>';
// is this box already showing that HTML? Compares with what was set, since the browser rewrites innerHTML (entities, svg tags)
const sameH = (box, html) => box._h === html && !!box.firstChild;
const setH = (box, html) => { box.innerHTML = html; box._h = html; };
function renderCodes() {
  const box = $("rcPanel"); if (!box) return;
  const L = rcList(), left = rcUnclaimed(), open = L.filter(x => !rcUsed.has(x.c)).length;
  const help = "Codes that work right now. Redeem them in the game: pause, Settings, Other Settings, Redemption Code. The rewards arrive in your mail, which deletes them after two weeks."
    + "\n\nMark the ones you've used. The Astrites from the rest count toward your pulls above. New codes (like the ones from livestreams) show up here once a day when the tracker runs.";
  const rew = x => x.r.map(([n, q]) => { const a = /^Astrite$/.test(n), p = a && DATA && DATA.items && DATA.items.ast; return `<span class="${a ? "rc-ast" : ""}">${p ? `<img class="it-in" src="${esc(p)}" alt="">` : ""}${esc(n)} <b>&times;${fmt(q)}</b></span>`; }).join("");
  const html = `<div class="panel-head"><h2 class="hq">Redemption codes${qi(help)}</h2>
      ${L.length ? `<span class="rc-sum${left ? "" : " done"}">${left ? `<b>${fmt(left)}</b> Astrites to claim` : open ? `${open} to redeem` : "All redeemed"}</span>` : ""}</div>
    ${L.length ? `<div class="rc-list">${L.map(x => { const used = rcUsed.has(x.c); return `<div class="rc-row${used ? " used" : ""}">
      <button type="button" class="rc-code" data-copy="${esc(x.c)}" aria-label="Copy ${esc(x.c)}"><span>${esc(x.c)}</span><i>${COPY_SVG}</i></button>
      <div class="rc-rew">${rew(x)}</div>
      <button type="button" class="sw" role="switch" aria-checked="${used}" data-code="${esc(x.c)}"><i></i><span>Used</span></button></div>`; }).join("")}</div>`
      : `<p class="note" style="margin:0">No codes are active right now. New ones usually come with the livestream before each version update.</p>`}`;
  if (!sameH(box, html)) { const fresh = !box.dataset.on; setH(box, html); box.dataset.on = "1"; if (fresh) popIn(box.querySelectorAll(".rc-row")); }
}
document.addEventListener("click", e => {
  const cp = e.target.closest("#rcPanel [data-copy]");
  if (cp) {
    const t = cp.dataset.copy, done = () => {
      cp.classList.add("ok"); cp.querySelector("i").innerHTML = TICK_SVG; cp.querySelector("span").textContent = "Copied";
      clearTimeout(cp._t); cp._t = setTimeout(() => { cp.classList.remove("ok"); cp.querySelector("i").innerHTML = COPY_SVG; cp.querySelector("span").textContent = t; }, 1400);
    };
    const fallback = () => { const a = document.createElement("textarea"); a.value = t; a.style.cssText = "position:fixed;opacity:0"; document.body.appendChild(a); a.select(); try { document.execCommand("copy"); } catch (x) { } a.remove(); done(); };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(t).then(done, fallback); else fallback();
    return;
  }
  const sw = e.target.closest("#rcPanel [data-code]");
  if (sw) {
    const c = sw.dataset.code;
    if (rcUsed.has(c)) rcUsed.delete(c); else rcUsed.add(c);
    store.set("wuwa.codes", JSON.stringify([...rcUsed]));
    renderPlanner();
  }
});
// ---------- Next copies, ranked: every limited resonator you own, by how much more damage their next copy does, with the
// banner they're on, the pulls a copy takes from your featured pity and the guide's rating of the node
const resCopies = n => { const it = collItems().find(x => !x.weapon && nameKey(x.name) === nameKey(n)); return it ? it.count : 0; };
const resHave = n => ownedRes().has(nameKey(n)) ? Math.min(6, Math.max(1, resCopies(n)) - 1) : -1;   // S level, -1 = not yours
// limited 5-stars you own, short of S6, with damage numbers (copies of standard and 4-star ones can't be aimed for)
function resHaveAll() {
  const own = ownedRes(), cnt = {};
  collItems().forEach(x => { if (!x.weapon) cnt[nameKey(x.name)] = x.count; });
  return n => { const k = nameKey(n); return own.has(k) ? Math.min(6, Math.max(1, cnt[k] || 0) - 1) : -1; };
}
// everyone counts, with or without damage numbers: a resonator too new to have them is listed apart, not left out
const cmpNames = (H = resHaveAll()) => Object.keys(KITS).filter(n => !/^Rover/.test(n) && !STANDARD_5.includes(n) && !FOUR_STAR_RES.includes(n) && H(n) >= 0 && H(n) < 6).sort();
// where to get them: on a banner now, back on an announced one, or waiting for a rerun
function cmpWhere(n) {
  const k = nameKey(n), now = liveBanners(FEATURED_RES).find(b => arr(b.five).some(x => nameKey(x) === k));
  if (now) return { on: 1, t: "On now, until " + fmtSrv(now.end).replace(/, .*/, "") };
  const at = srvNow().slice(0, 16), up = arr(DATA && DATA.official && DATA.official.banners).filter(b => String(b.start).slice(0, 16) > at && b.item === "resonator" && arr(b.five).some(x => nameKey(x) === k)).sort((a, b) => String(a.start).localeCompare(String(b.start)))[0];
  return up ? { t: "Back from " + fmtSrv(up.start).replace(/, .*/, "") } : { t: "Not on now: waits for a rerun" };
}
// average pulls for c featured copies from your featured pity, and the chance with the pulls you have now
const _cmpP = {};
function cmpPulls(c) {
  const p1 = pools.find(p => p.type === FEATURED_RES), pity = p1 ? Math.min(HARD5 - 1, p1.p5) : 0, guar = !!(p1 && p1.guaranteed), key = [pity, guar, c].join(":");
  if (!_cmpP[key]) { const worst = (HARD5 - pity) + (guar ? 0 : HARD5) + (c - 1) * 2 * HARD5, P = planCurve(pity, guar, false, c, worst);
    let avg = 0; for (let n = 0; n < worst; n++) avg += 1 - P[n]; _cmpP[key] = { avg, worst, P }; }
  const R = _cmpP[key], have = pullsNow(1).n;
  return { avg: R.avg, chance: have >= R.worst ? 1 : R.P[have], have };
}
let _rkKey = "";
function renderCompare() {
  const box = $("cmpPanel"); if (!box || !DATA) return;
  const H = resHaveAll(), p1 = pools.find(p => p.type === FEATURED_RES);
  const key = JSON.stringify([collItems().filter(x => !x.weapon).map(x => x.name + ":" + x.count), p1 && p1.p5, p1 && p1.guaranteed, pullsNow(1).n, srvNow().slice(0, 13), !!(G8() && G8().chars)]);
  if (key === _rkKey && box.dataset.on) return;   // nothing it shows has changed
  _rkKey = key;
  const rows = cmpNames(H).map(n => { const h = H(n), role = g8Role(n);
    const sup = /support|heal/i.test(role), nd = chainNode(n, h);
    return { n, h, role, sup, g: sup ? null : simGain(n, h, h + 1), nd, kind: nd ? chainKind(nd[1]) : null, r: chainRate(n, h), where: cmpWhere(n) }; });
  // a support's copy: what it does for the team, best rated first (team buffs before the rest when the rating is the same)
  const KIND_O = { "team-el": 0, team: 0, energy: 1, heal: 2, self: 3, other: 3 };
  const dd = rows.filter(x => !x.sup && x.g != null).sort((a, b) => b.g - a.g);
  const ns = rows.filter(x => !x.sup && x.g == null).sort((a, b) => ((b.r && b.r[0]) || 0) - ((a.r && a.r[0]) || 0));   // no damage numbers yet
  const sp = rows.filter(x => x.sup).sort((a, b) => ((b.r && b.r[0]) || 0) - ((a.r && a.r[0]) || 0) || (KIND_O[(a.kind || ["other"])[0]] - KIND_O[(b.kind || ["other"])[0]]));
  const gMax = Math.max(.01, ...dd.map(x => x.g)), pl = cmpPulls(1);
  const kindTxt = k => !k ? "Not known yet" : k[0] === "team-el" ? `Team ${k[1]} DMG${k[2] ? " +" + k[2] : ""}` : k[0] === "team" ? "Buffs the team" : k[0] === "heal" ? "More healing" : k[0] === "energy" ? "More energy" : k[0] === "self" ? "Their own damage" : "Utility";
  const help = "Every limited 5" + STAR + " resonator you own, ranked by how much more damage their next copy does. The numbers come from a simulation of each one's rotation on one target (hover a % for the details), so they compare well between resonators as a %, not as raw damage."
    + "\n\nEvery copy costs the same: on average ~" + fmt(Math.round(pl.avg)) + " pulls from your featured pity, counting 50/50s. You can only pull for the ones on a banner now; the rest wait for a rerun."
    + "\n\nSupports are listed apart and judged by what their next copy does for the team (a team buff, more healing or energy, or only their own damage) and how the build guide rates it, not by their own damage."
    + "\n\nThese are version " + DPS_SIM_V + " numbers (newer resonators' from their launch), copied once: they don't update by themselves. Anyone too new to have numbers is listed at the bottom, rated by their build guide.";
  const pic = n => { const p = ICONS[n] || resPic(n); return p ? `<img src="${esc(p)}" alt="">` : ""; };
  const stars = r => "&#9733;".repeat(r[0]) + "&#9734;".repeat(5 - r[0]);
  const row = (x, i) => `<div class="nx-row${x.where.on ? " on" : ""}${x.sup || x.g == null ? " sup" : ""}">
      <span class="nx-n">${x.sup || x.g == null ? "" : i + 1}</span><span class="pn-pic xs">${pic(x.n)}</span>
      <span class="nx-nm"><b>${esc(x.n)}</b><small>${x.nd ? `<span class="pn-node" data-tip="${esc("S" + (x.h + 1) + " " + x.nd[0] + ": " + x.nd[1])}">S${x.h} to S${x.h + 1}</span>` : "S" + x.h + " to S" + (x.h + 1)}${DOT}<span class="${x.where.on ? "t-good" : ""}">${esc(x.where.t)}</span></small></span>
      ${x.g == null && !x.sup ? `<span class="nx-kind">${esc(x.r ? "Rated " + x.r[1] : "Not rated yet")}</span>`
        : x.sup ? `<span class="nx-kind${x.kind && /^team/.test(x.kind[0]) ? " team" : ""}">${esc(kindTxt(x.kind))}</span>`
        : `<span class="nx-bar"><span class="track"><i style="width:${Math.max(2, x.g / gMax * 100)}%"></i></span></span>
      <b class="nx-g pn-node" data-tip="${esc(simTip(x.n, x.h, x.h + 1))}">${gainTxt(x.g)}</b>`}
      <span class="nx-rt">${x.r ? `<span class="pn-node cm-st" data-tip="${esc(x.r[1] + (x.r[2] ? ": " + x.r[2] : ""))}">${stars(x.r)}</span>` : ""}</span></div>`;
  const top = dd[0], nowB = dd.find(x => x.where.on);
  let sum = "";
  if (top && !top.where.on) sum = nowB ? `<b>${esc(top.n)} S${top.h + 1}</b> does the most (${gainTxt(top.g)}), but ${esc(top.n)} isn't on a banner now. The best one on now is <b>${esc(nowB.n)} S${nowB.h + 1}</b>, #${dd.indexOf(nowB) + 1} with ${gainTxt(nowB.g)}.`
    : `<b>${esc(top.n)} S${top.h + 1}</b> does the most (${gainTxt(top.g)}), but none of these is on a banner now.`;
  else if (top) sum = `<b>${esc(top.n)} S${top.h + 1}</b> does the most (${gainTxt(top.g)}), and they're on a banner now.`;
  const html = `<div class="panel-head"><h2 class="hq">Your next copies, ranked${qi(help)}</h2><span class="nx-each" data-tip="${esc(`From your featured pity, counting 50/50s. With the ${pl.have} pulls you have now: ${planPct(pl.chance)} chance of one.`)}">~${fmt(Math.round(pl.avg))} pulls a copy on average</span></div>
    ${rows.length ? `${sum ? `<p class="cm-sum nx-sum">${sum}</p>` : ""}<div class="nx-list">${dd.map(row).join("")}</div>
      ${sp.length ? `<h3 class="pn-h nx-h">Supports<small>what the copy does for the team</small></h3><div class="nx-list">${sp.map(row).join("")}</div>` : ""}
      ${ns.length ? `<h3 class="pn-h nx-h">No damage numbers yet<small>too new: rated by their build guide for now</small></h3><div class="nx-list">${ns.map(row).join("")}</div>` : ""}`
      : `<p class="note" style="margin:0">None of your limited 5${STAR} resonators has damage numbers yet, or they're all at S6.</p>`}`;
  if (sameH(box, html)) return;
  const fresh = !box.dataset.on, m = snapMotion(box);
  setH(box, html); box.dataset.on = "1";
  if (fresh) popIn(box.querySelectorAll(".nx-row")); else playMotion(box, m);
}
const AG_TIDE = 8, AG_WAVEBAND = 360;   // Afterglow Coral store prices
// currency pictures on labels: <i class="it" data-ico="ast|lun|rt|ft|osc|ag">
function itemIcons(root) {
  const I = (DATA && DATA.items) || {};
  (root || document).querySelectorAll("i.it[data-ico]").forEach(i => {
    const p = I[i.dataset.ico] || "";
    if (i.dataset.on === p) return;
    i.dataset.on = p; i.innerHTML = p ? `<img src="${esc(p)}" alt="">` : ""; i.hidden = !p;
  });
}
const planPct = x => x >= 1 ? "100%" : x >= .9995 ? ">99.9%" : x > 0 && x < .001 ? "<0.1%" : (x * 100).toFixed(1) + "%";
// the planner's maths for the banner picked there (Home shows the same chance)
// when you'd pull after saving D days: the D-th daily reset (04:00 server time) from now; 0 days = now
function pullMoment(D) {
  const off = srvHours * 36e5, now = Date.now(), srv = new Date(now + off);
  let r = Date.UTC(srv.getUTCFullYear(), srv.getUTCMonth(), srv.getUTCDate(), 4) - off;
  if (r <= now) r += 864e5;
  return D > 0 ? r + (D - 1) * 864e5 : now;
}
// the most days you can save and still pull before a banner ends (the daily resets before its end)
const daysBefore = endB => endB ? Math.max(0, Math.floor((srvToMs(endB) - pullMoment(1)) / 864e5) + 1) : -1;
const DAILY_AST = 60;   // what a day's Activity gives, the same for everyone
function planCalc() {
  const W = plan.b === 2;
  const live = liveBanners(plan.b), endB = live.length ? live.map(b => b.end).sort()[0] : "";
  const daysLeft = daysBefore(endB);
  const pity = Math.max(0, Math.min(HARD5 - 1, Math.floor(num(plan.pity)))), guar = !W && plan.guar, goal = Math.max(1, Math.min(W ? 5 : 7, plan.goal | 0));
  const wGoal = W ? 0 : Math.max(0, Math.min(5, plan.wGoal | 0)), pityW = Math.max(0, Math.min(HARD5 - 1, Math.floor(num(plan.pityW))));
  // Lunite Subscription: 90 Astrites a day for 30 days, plus 300 Lunite per purchase (traded 1:1 for Astrites)
  const D = Math.max(0, Math.floor(num(plan.days)));
  if (plan.subEnd && plan.renew) while (plan.subEnd <= Date.now()) plan.subEnd += 30 * 864e5;   // renewed when it ran out
  const subLeft = plan.subEnd ? Math.max(0, Math.ceil((plan.subEnd - Date.now()) / 864e5)) : 0;
  const renewals = plan.subEnd && plan.renew && D > subLeft ? Math.ceil((D - subLeft) / 30) : 0;
  const subAst = plan.subEnd ? 90 * (plan.renew ? D : Math.min(D, subLeft)) + 300 * renewals : 0;
  const codeAst = rcUnclaimed();   // codes not redeemed yet
  const ast = Math.max(0, num(plan.ast)) + Math.max(0, num(plan.lun)) + (plan.play !== false ? DAILY_AST * D : 0) + subAst + codeAst;
  // with a signature weapon too, both kinds of Tides are in the plan (each only for its own banner)
  const tidesR = Math.max(0, Math.floor(num(plan.tides))), tidesW = wGoal ? Math.max(0, Math.floor(num(plan.tidesW))) : 0;
  const fromAst = Math.floor(ast / 160), base = (W ? Math.max(0, Math.floor(num(plan.tidesW))) : tidesR + tidesW) + fromAst;
  // Oscillated Coral: 70 per Tide, 7 per version (the limit resets with each version update);
  // every pull earns some back (15 per 3-star weapon), so count what the pulls themselves pay for too
  const pullsAll = pools.reduce((a, p) => a + p.total, 0), threes = allRows.filter(r => r.q === 3).length;
  const oscPer = 15 * (pullsAll > 100 ? threes / pullsAll : .86);
  const at = pullMoment(D), endMs = endB ? srvToMs(endB) : 0;   // a version update between now and then restocks the store
  const resets = endMs && at > endMs ? 1 + Math.floor((at - endMs) / (42 * 864e5)) : 0;
  const capOf = b => Math.max(0, 7 - (plan.oscB[b] || 0)) + 7 * resets;
  const oscCap = capOf(plan.b) + (wGoal ? capOf(2) : 0);   // 7 Radiant and 7 Forging Tides a version
  const oscHave = invOsc() || 0;
  // Afterglow Coral: 8 per Tide in its store, no limit. Pulls earn it back too (4-star and 5-star drops, lost 50/50s),
  // at the rate your own history shows. Off when you're saving it for a Waveband.
  const agUse = plan.agUse !== false, agHave = agUse ? invAg() || 0 : 0;
  const agPer = !agUse ? 0 : pullsAll > 100 ? coralEarned().ag / pullsAll : .8;
  let fromOsc = 0, fromAg = 0;
  for (let it = 0; it < 60; it++) {
    const tot = base + fromOsc + fromAg;
    const ko = Math.min(oscCap, Math.floor((oscHave + oscPer * tot) / 70)), ka = Math.floor((agHave + agPer * tot) / AG_TIDE);
    if (ko === fromOsc && ka === fromAg) break;
    fromOsc = ko; fromAg = ka;
  }
  const have = base + fromOsc + fromAg;
  const worstR = (HARD5 - pity) + (W || guar ? 0 : HARD5) + (goal - 1) * (W ? HARD5 : 2 * HARD5);
  const PR = planCurve(pity, guar, W, goal, worstR);
  let avgR = 0; for (let n = 0; n < worstR; n++) avgR += 1 - PR[n];
  let worst = worstR, P = PR, avg = avgR, chance = have >= worstR ? 1 : PR[have], rHave = have, chR = chance, chW = 0, worstW = 0;
  if (wGoal) {
    // resonator first: Radiant Tides, then the shared pulls (Astrites, Coral); what's left of those goes to the weapon with
    // the Forging Tides. Both = the chance over every way the resonator part can go.
    worstW = (HARD5 - pityW) + (wGoal - 1) * HARD5;
    const PW = planCurve(pityW, false, true, wGoal, worstW), pw = n => n >= worstW ? 1 : n <= 0 ? 0 : PW[n];
    let aW = 0; for (let n = 0; n < worstW; n++) aW += 1 - PW[n];
    const shared = Math.max(0, have - tidesR - tidesW); rHave = tidesR + shared;
    const fR = n => PR[Math.min(n, worstR)] - PR[Math.min(n - 1, worstR)];
    chance = 0; for (let n = 1; n <= Math.min(worstR, rHave); n++) chance += fR(n) * pw(tidesW + shared - Math.max(0, n - tidesR));
    chR = rHave >= worstR ? 1 : PR[rHave]; chW = pw(tidesW + shared);
    // milestones and the average count pulls of either kind: the chance both are done within N pulls in all
    worst = worstR + worstW; avg = avgR + aW;
    P = new Float64Array(worst + 1);
    for (let N = 1; N <= worst; N++) { let c = 0; for (let n = 1; n <= Math.min(N, worstR); n++) c += fR(n) * pw(N - n); P[N] = Math.min(1, c); }
    if (have >= worst) chance = 1;
  }
  const need = Math.max(0, worst - have);
  return { W, live, endB, daysLeft, pity, guar, goal, wGoal, pityW, D, subLeft, subAst, codeAst, ast, fromAst, fromOsc, fromAg, agUse, agHave, have, rHave, tidesR, tidesW, worst, worstR, worstW, P, chance, chR, chW, avg, need };
}
function renderPlanner() {
  renderCodes(); renderCompare();
  const W = plan.b === 2;
  plan.goal = Math.max(1, Math.min(W ? 5 : 7, plan.goal | 0));
  $("plBanner").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", +x.dataset.b === plan.b));
  $("plGuarF").style.display = W ? "none" : "";
  const setv = (id, v) => { if (document.activeElement !== $(id)) $(id).value = v; };
  setv("plDays", plan.days);
  setv("plPity", plan.pity);
  // "save until the banner ends" shortcut, from the official end date
  const live = liveBanners(plan.b), endB = live.length ? live.map(b => b.end).sort()[0] : "";
  const daysLeft = daysBefore(endB);
  $("plDaysH").innerHTML = daysLeft >= 0 ? `<button class="lnk" id="plEnd">Until this banner ends (${daysLeft}d)</button>` : "";
  if ($("plEnd")) $("plEnd").onclick = e => { e.preventDefault(); plan.days = String(daysLeft); renderPlanner(); };
  const ver = live.length && live[0].version ? " (Version " + live[0].version + ")" : "";
  const endNote = endB ? `The current banners${ver} end ${fmtSrv(endB)} server time.\n\n` : "";
  $("plGuarBox").innerHTML = csel('id="plGuar"', [["0", "50/50"], ["1", "Guaranteed featured"]], plan.guar ? "1" : "0");
  $("plGoalBox").innerHTML = csel('id="plGoal"', Array.from({ length: W ? 5 : 7 }, (_, i) => i + 1)
    .map(g => [g, goalLabel(W, g) + (g > 1 ? " (" + g + " copies)" : "")]), plan.goal);
  $("plWGoalF").hidden = W;
  if (!W) $("plWGoalBox").innerHTML = csel('id="plWGoal"', [[0, "None"], ...Array.from({ length: 5 }, (_, i) => [i + 1, "R" + (i + 1) + (i ? " (" + (i + 1) + " copies)" : "")])], plan.wGoal | 0);
  $("plPityWF").hidden = W || !(plan.wGoal > 0);
  setv("plPityW", plan.pityW);
  $("plPityWQ").dataset.tip = !pools.length ? "No pull history loaded: enter the weapon banner's pity by hand." : "Filled in from your weapon banner history. The weapon banner has no 50/50: its 5" + STAR + " is always the featured weapon.";
  $("plPityWH").innerHTML = "";
  $("plPityQ").dataset.tip = !pools.length ? "No pull history loaded: enter your pity by hand." : "Filled in from your pull history. Change it to try other numbers.";
  $("plPityH").innerHTML = !pools.length || plan.mine ? ""
    : `<button class="lnk" id="plMine">Use my pull history</button>`;
  if ($("plMine")) $("plMine").onclick = e => { e.preventDefault(); planFromHistory(); renderPlanner(); };

  const { pity, guar, goal, wGoal, D, subLeft, subAst, codeAst, ast, fromAst, fromOsc, fromAg, agUse, agHave, have, rHave, tidesR, tidesW, worst, worstR, worstW, P, chance, chR, chW, avg, need } = planCalc();
  $("plAgUse").setAttribute("aria-checked", String(agUse));
  $("plPlay").setAttribute("aria-checked", String(plan.play !== false));
  $("plPlayH").textContent = plan.play === false ? "Dailies not counted" : D ? "+" + fmt(DAILY_AST * D) + " Astrites" : "";
  renderPlHave(W, subLeft, subAst);
  itemIcons($("view-planner").querySelector(".form"));   // the pictures on the form's labels (Astrites, Afterglow Coral)
  const agNow = invAg() || 0;
  $("plAgH").textContent = !agUse ? "Saving it" + (agNow ? DOT + fmt(agNow) + " of " + AG_WAVEBAND + " for a Waveband" : "") : fromAg ? "+" + fromAg + " Tide" + (fromAg === 1 ? "" : "s") : agNow ? "" : "None in your Inventory";
  $("plAgQ").dataset.tip = `Your Afterglow Coral comes from your Inventory. ${AG_TIDE} buys one ${W ? "Forging" : "Radiant"} Tide there, with no limit, and every 4${STAR} and 5${STAR} you pull gives more, so the pulls you plan pay for some Tides too.\n\nA Waveband costs ${AG_WAVEBAND}. Turn off Spend on Tides if you're saving for one.`;
  const at = x => { const i = P.findIndex(v => v >= x); return i < 0 ? worst : i; };
  const pct = planPct;
  const cls = chance >= .9 ? "t-good" : chance >= .5 ? "t-mid" : "t-bad";
  const what = goalLabel(W, goal) + (W ? " featured weapon" : goal > 1 ? " featured resonator" : "") + (wGoal ? " + R" + wGoal + " signature weapon" : "");
  const planHelp = endNote + (W
    ? "The featured weapon banner always gives the featured weapon, so 80 pulls is the worst case per copy. "
    : "The 5" + STAR + " is guaranteed by pull 80. On the featured resonator banner that 5" + STAR + " is a 50/50: if it's a standard character, the next 5" + STAR + " is guaranteed to be the featured one, so 160 pulls is the worst case. ")
    + (wGoal ? "The weapon banner has no 50/50, so each copy of the weapon is at most 80 pulls. Both together: pull the resonator first, then the weapon with what's left. Pulls below count both kinds of Tides. " : "")
    + "Official odds: 0.8% a pull, 1.8% on average counting the guarantee. The average means the odds climb before pull 80 (soft pity), but the game doesn't publish the climb, so the Planner uses one that matches that 1.8%: from about pull 68.";
  $("plTitle").innerHTML = esc("Chance for " + what) + qi(planHelp);

  let html = `<div class="tiles">
    <div class="tile hero"><span class="l">Your chance</span><span class="v ${cls}">${pct(chance)}</span><span class="s">with ${fmt(have)} pulls</span></div>
    <div class="tile"><span class="l">Pulls you'll have</span><span class="v">${fmt(have)}</span>
      <span class="s">${wGoal ? fmt(tidesR) + " Radiant + " + fmt(tidesW) + " Forging Tides" : fmt(Math.floor(num(plan[tideKey()]))) + " Tides"} + ${fmt(fromAst)} from ${fmt(ast)} Astrites${num(plan.lun) > 0 ? " &amp; Lunite" : ""}${codeAst ? " (" + fmt(codeAst) + " from codes)" : ""}${fromOsc + fromAg ? " + " + (fromOsc + fromAg) + " bought with Coral" : ""}</span></div>
    <div class="tile"><span class="l">100% guaranteed after</span><span class="v">${fmt(worst)} pulls</span>
      <span class="s ${need ? "" : "t-good"}">${need ? fmt(need) + " more &middot; " + fmt(need * 160 - (ast % 160)) + " Astrites" : "You're covered"}</span></div>
    <div class="tile"><span class="l">On average it takes</span><span class="v">~${fmt(Math.round(avg))} pulls</span>
      <span class="s">with normal luck</span></div>
  </div><h3>Milestones</h3>`;
  [[.5, "50% chance"], [.9, "90% chance"], [1, "Guaranteed"]].forEach(([x, l]) => {
    const n = x >= 1 ? worst : at(x), ok = have >= n;
    html += meter(l, fmt(n) + " pulls", n ? have / n * 100 : 100,
      ok ? "You have enough" : `${fmt(n - have)} more pulls (${fmt((n - have) * 160)} Astrites)`, !ok);
  });
  if (wGoal) {
    // each part on its own: the resonator with every pull it can use, the weapon if it got them all
    html += `<h3 style="margin-top:24px" class="hq">Each on its own${qi("The resonator with all the pulls it can use (Radiant Tides, Astrites, Coral), and the weapon if it got all the pulls it can use (Forging Tides, Astrites, Coral). Getting both needs more than either one, so your chance above is lower than both of these.")}</h3>`;
    html += meter(goalLabel(false, goal) + (goal > 1 ? " resonator" : " resonator"), pct(chR), chR * 100, fmt(rHave) + " pulls" + DOT + "at most " + fmt(worstR));
    html += meter("R" + wGoal + " weapon", pct(chW), chW * 100, fmt(have - tidesR) + " pulls" + DOT + "at most " + fmt(worstW));
  }
  if (goal > 1) {
    const hv = wGoal ? rHave : have;
    html += `<h3 style="margin-top:24px">Chance per copy with ${fmt(hv)} pulls</h3>`;
    for (let g = 1; g <= goal; g++) {
      const wg = (HARD5 - pity) + (W || guar ? 0 : HARD5) + (g - 1) * (W ? HARD5 : 2 * HARD5);
      const c = hv >= wg ? 1 : planCurve(pity, guar, W, g, hv)[hv];
      html += meter(goalLabel(W, g), pct(c), c * 100, "");
    }
  }
  const mP = snapMotion($("plOut"));
  $("plOut").innerHTML = html;
  playMotion($("plOut"), mP);

  store.set("wuwa.plan", JSON.stringify({ b: plan.b, ast: plan.ast, lun: plan.lun, tides: plan.tides, tidesW: plan.tidesW, days: plan.days, play: plan.play, goal: plan.goal, wGoal: plan.wGoal, oscB: plan.oscB, subEnd: plan.subEnd, renew: plan.renew, agUse: plan.agUse }));
}
$("plBanner").querySelectorAll(".pill").forEach(b => b.onclick = () => { plan.b = +b.dataset.b; planFromHistory(); renderPlanner(); });
// typing stays instant: the Planner works it out once you pause
let _plT = 0;
const planSoon = () => { clearTimeout(_plT); _plT = setTimeout(renderPlanner, 180); };
$("plDays").addEventListener("input", e => { plan.days = e.target.value; planSoon(); });
$("plPity").addEventListener("input", e => { plan.pity = e.target.value; plan.mine = false; planSoon(); });
$("plPityW").addEventListener("input", e => { plan.pityW = e.target.value; plan.mine = false; planSoon(); });
$("plPlay").onclick = () => { plan.play = plan.play === false; renderPlanner(); };
$("plAgUse").onclick = () => { plan.agUse = plan.agUse === false; renderPlanner(); };
// days left -> the end date (at a daily reset), so the count goes down by itself
function setSubDays(v) {
  if (v === "") plan.subEnd = 0;
  else {
    const off = srvHours * 36e5, now = Date.now(), srv = new Date(now + off);
    let reset = Date.UTC(srv.getUTCFullYear(), srv.getUTCMonth(), srv.getUTCDate(), 4) - off;
    if (reset <= now) reset += 864e5;
    plan.subEnd = reset + (Math.max(0, Math.floor(num(v))) - 1) * 864e5;
  }
}
$("view-planner").addEventListener("change", e => {
  if (e.target.id === "plGuar") { plan.guar = e.target.value === "1"; plan.mine = false; renderPlanner(); }
  else if (e.target.id === "plGoal") { plan.goal = +e.target.value; renderPlanner(); }
  else if (e.target.id === "plWGoal") { plan.wGoal = +e.target.value; renderPlanner(); }
});

