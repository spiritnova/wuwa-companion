// ================================================================== collection
// Rarity for characters you haven't pulled (pulled ones use the rarity from your history). Add new 4-stars here.
const FOUR_STAR_RES = ["Aalto", "Baizhi", "Buling", "Chixia", "Danjin", "Lumi", "Mortefi", "Sanhua", "Taoqi", "Yangyang", "Yuanwu", "Youhu"];
const NOT_UNITS = /stay tuned|powershell/i;
const coll = { kind: "res", unowned: false, edit: false, q: "", el: "", wt: "", qf: 0, adj: JSON.parse(store.get("wuwa.collection") || "{}"), wr: JSON.parse(store.get("wuwa.wrank") || "{}") };
// Rover used to have one count for every element: each element gets it once, then they're set apart
if (coll.adj.rover != null) {
  ["spectro", "havoc", "aero", "electro"].forEach(e => { if (coll.adj["rover" + e] == null) coll.adj["rover" + e] = coll.adj.rover; });
  delete coll.adj.rover; store.set("wuwa.collection", JSON.stringify(coll.adj));
}
// In game Rover starts as Spectro and unlocks the other elements in the story, so only Spectro is free now. A profile
// from before that (a Collection edit or a build saved) keeps the elements it had: their count moves into its edits.
if (!store.get("wuwa.roverEls")) {
  if (store.get("wuwa.collection") || store.get("wuwa.builds")) {
    ["havoc", "aero", "electro"].forEach(e => { coll.adj["rover" + e] = (coll.adj["rover" + e] || 0) + 1; if (!coll.adj["rover" + e]) delete coll.adj["rover" + e]; });
    store.set("wuwa.collection", JSON.stringify(coll.adj));
  }
  store.set("wuwa.roverEls", "1");
}
// Weapons: every pull is its own copy (each R1) until you refine one with the others, as in the game.
// coll.wr[key] = the rank you refined your main copy to; the copies it took are used up, the rest stay spare.
const wRank = x => Math.max(1, Math.min(5, x.count, +coll.wr[x.k] || 1));
const wSpare = x => Math.max(0, x.count - wRank(x));
// Corals: what you have now, and Wavebands bought with Afterglow Coral (key -> count; they add to the Collection)
const coral = Object.assign({ have: "", osc: "", wb: {} }, JSON.parse(store.get("wuwa.coral") || "{}"));
const coralSave = () => store.set("wuwa.coral", JSON.stringify({ have: coral.have, osc: coral.osc, at: coral.at, wb: coral.wb }));
// ---------- Inventory: what you own. Astrites, Lunite and Radiant/Forging Tides are what you typed (plan.ast, .lun,
// .tides, .tidesW; inv.at = when). Coral is what you typed (coral.have, .osc at coral.at) plus what pulls since then
// earned, so it keeps up by itself until you spend some.
const inv = Object.assign({ at: 0, lt: "" }, JSON.parse(store.get("wuwa.inv") || "{}"));
const invSave = () => store.set("wuwa.inv", JSON.stringify({ at: inv.at, lt: inv.lt }));
if (!inv.at && [plan.ast, plan.lun, plan.tides, plan.tidesW].some(v => v !== "" && v != null)) { inv.at = Date.now(); invSave(); }   // typed before the Inventory existed
if (!coral.at && (coral.have !== "" || coral.osc !== "")) { coral.at = Date.now(); coralSave(); }
let coralMemo = null;
function coralSince() {
  const key = coral.at + ":" + allRows.length + ":" + JSON.stringify(coll.adj).length;
  if (!coralMemo || coralMemo.key !== key) coralMemo = { key, v: coral.at ? coralEarned(coral.at) : { ag: 0, osc: 0 } };
  return coralMemo.v;
}
const invAg = () => coral.have === "" || coral.have == null ? null : Math.max(0, Math.floor(num(coral.have))) + coralSince().ag;
const invOsc = () => coral.osc === "" || coral.osc == null ? null : Math.max(0, Math.floor(num(coral.osc))) + coralSince().osc;
const pullsSince = ms => ms ? allRows.filter(r => srvToMs(r.t) > ms).length : 0;
const invAgo = ms => { const d = Date.now() - ms; return d < 6e4 ? "just now" : d < 36e5 ? Math.floor(d / 6e4) + " min ago" : d < 864e5 ? Math.floor(d / 36e5) + " h ago" : Math.floor(d / 864e5) + " day" + (Math.floor(d / 864e5) === 1 ? "" : "s") + " ago"; };
const invEmpty = () => !inv.at && invAg() == null && invOsc() == null;
const subDaysLeft = () => plan.subEnd ? Math.max(0, Math.ceil((plan.subEnd - Date.now()) / 864e5)) : 0;
// the Planner's "what you have" strip
// pulls you could make right now on a banner (1 = character, 2 = weapon, 3 = the Standard ones, with Lustrous Tides): its Tides, plus Astrites and Lunite at 160 a pull.
// Coral that could buy Tides today is only mentioned: you may be saving it.
function pullsNow(b) {
  const tides = Math.max(0, Math.floor(num(b === 3 ? inv.lt : plan[b === 2 ? "tidesW" : "tides"]))), ast = Math.max(0, num(plan.ast)), lun = Math.max(0, num(plan.lun));
  const fromAst = Math.floor((ast + lun) / 160);
  const ag = b === 3 ? 0 : Math.floor((invAg() || 0) / AG_TIDE), osc = b === 3 ? 0 : Math.min(Math.max(0, 7 - (plan.oscB[b] || 0)), Math.floor((invOsc() || 0) / 70));
  return { n: tides + fromAst, tides, fromAst, ast, lun, ag, osc };
}
function pullsNowTip(b, both) {
  const one = b => { const p = pullsNow(b); return `${b === 3 ? "Standard banners" : b === 2 ? "Weapon banner" : "Character banner"}: ${fmt(p.n)} pulls\n${fmt(p.tides)} ${b === 3 ? "Lustrous" : b === 2 ? "Forging" : "Radiant"} Tides + ${fmt(p.fromAst)} from Astrites and Lunite`; };
  const p = pullsNow(b), n = pullsSince(inv.at);
  return (both ? one(1) + "\n\n" + one(2) + "\n\n" + one(3) : one(b))
    + "\n\nAstrites and Lunite count 160 a pull" + (both ? ", on one banner only: they're shared." : ".")
    + (p.ag + p.osc ? ` Trading Coral for Tides would add ${fmt(p.ag + p.osc)} more.` : "")
    + (n ? `\n\n${n} pull${n === 1 ? "" : "s"} since you last updated your Inventory, so it may be lower.` : "");
}
function renderPlHave(W, subLeft, subAst) {
  const ag = invAg(), osc = invOsc(), n = pullsSince(inv.at);
  const chip = (ico, v, l) => `<span class="pl-hv"><i class="it" data-ico="${ico}"></i><b>${v}</b><span>${l}</span></span>`;
  const subTip = plan.subEnd ? (plan.renew && subLeft ? "Renews " : subLeft ? "Ends " : "Ended ") + new Date(plan.subEnd).toLocaleDateString("en-US", { month: "short", day: "numeric" }) + (subAst ? DOT + "+" + fmt(subAst) + " Astrites while you save" : "") : "";
  $("plHave").innerHTML = `<div class="pl-hv-head"><h3 class="hq">What you have${qi("From your Inventory (a tab in Collection). Edit it there or here: the Planner always uses what's in it.")}</h3>
      <button class="btn-sm" type="button" data-inv>Edit inventory</button></div>
    <div class="pl-hv-row"><span class="pl-hv now" data-tip="${esc(pullsNowTip(W ? 2 : 1))}"><i class="it" data-ico="${W ? "ft" : "rt"}"></i><b>${fmt(pullsNow(W ? 2 : 1).n)}</b><span>pulls now</span></span>${chip("ast", fmt(Math.max(0, num(plan.ast))), "Astrites")}${chip("lun", fmt(Math.max(0, num(plan.lun))), "Lunite")}${chip(W ? "ft" : "rt", fmt(Math.max(0, num(plan[tideKey()]))), W ? "Forging Tides" : "Radiant Tides")}${chip("ag", ag == null ? "-" : fmt(ag), "Afterglow")}${chip("osc", osc == null ? "-" : fmt(osc), "Oscillated")}${plan.subEnd ? `<span class="pl-hv" data-tip="${esc(subTip)}">${((DATA && DATA.items) || {}).sub ? `<i class="it" data-ico="sub"></i>` : hmSvg(HM_P.moon, 15)}<b>${subLeft}</b><span>day${subLeft === 1 ? "" : "s"} of Subscription</span></span>` : ""}</div>
    ${n ? `<p class="pl-hv-at t-mid">${n} pull${n === 1 ? "" : "s"} since you last updated your Astrites and Tides</p>` : inv.at ? `<p class="pl-hv-at">Updated ${invAgo(inv.at)}</p>` : `<p class="pl-hv-at">Nothing in your Inventory yet</p>`}`;
  itemIcons($("plHave"));
}
// Home: Astrites and Lunite as small pills at the top; they open the Inventory tab
function homeWallet() {
  const n = pullsSince(inv.at), when = n ? n + " pull" + (n === 1 ? "" : "s") + " since you last updated it" : inv.at ? "Updated " + invAgo(inv.at) : "";
  const pill = (ico, v, l) => `<a class="hm-wal" href="#collection/inv" data-tip="${l} in your Inventory${when ? DOT + when : ""}. Click to update it."><i class="it" data-ico="${ico}"></i><b>${v}</b><small>${l}</small></a>`;
  if (!inv.at && plan.ast === "" && plan.lun === "") return `<a class="hm-wal add" href="#collection/inv"><i class="it" data-ico="ast"></i><small>Add your Astrites</small></a>`;
  const pn = `<a class="hm-wal pulls" href="#planner" data-tip="${esc(pullsNowTip(1, true) + "\n\nClick to plan with them.")}"><i class="it" data-ico="rt"></i><b>${fmt(pullsNow(1).n)}</b><small>pulls</small></a>`;
  return pill("ast", fmt(Math.max(0, num(plan.ast))), "Astrites") + pill("lun", fmt(Math.max(0, num(plan.lun))), "Lunite") + pn + (n ? `<span class="hm-wal-n" data-tip="${esc(when)}"></span>` : "");
}
// the form: big tiles you type into, then the subscription and the Oscillated Coral shop
function invTile(k, ico, label, val, tip) {
  return `<label class="inv-tile"><i class="it" data-ico="${ico}"></i><span class="inv-tl"><small>${label}${tip ? qi(tip) : ""}</small><input class="inv-in" type="number" min="0" step="1" data-inv-k="${k}" value="${esc(val == null ? "" : val)}" placeholder="0"></span></label>`;
}
function invFormHtml(inModal) {
  const ag = invAg(), osc = invOsc(), sl = subDaysLeft();
  const ob = b => csel(`data-oscb="${b}"`, Array.from({ length: 8 }, (_, i) => [String(i), i + " of 7"]), String(plan.oscB[b] || 0));
  return `<div class="inv-tiles">${invTile("ast", "ast", "Astrites", plan.ast)}${invTile("lun", "lun", "Lunite", plan.lun, "It trades 1:1 for Astrites, so the Planner counts it the same way.")}${invTile("tides", "rt", "Radiant Tides", plan.tides)}${invTile("tidesW", "ft", "Forging Tides", plan.tidesW)}${invTile("lt", "lt", "Lustrous Tides", inv.lt, "For the standard banners. The Planner doesn't use them.")}${invTile("ag", "ag", "Afterglow Coral", ag, "The number at the top of the Afterglow Coral store. " + AG_TIDE + " buys a Tide (no limit) and a Waveband costs " + AG_WAVEBAND + ".\n\nIt keeps up by itself: the Coral your new pulls earn is added for you.")}${invTile("osc", "osc", "Oscillated Coral", osc, "The number at the top of the Oscillated Coral store. 70 buys a Tide, up to 7 Radiant and 7 Forging Tides per version update. Every 3" + STAR + " weapon you pull gives 15.\n\nIt keeps up by itself: the Coral your new pulls earn is added for you.")}</div>
    <div class="inv-more">
      <div><h3 class="hq"><i class="it" data-ico="sub"></i>Lunite Subscription${qi("It gives 90 Astrites a day for 30 days. Each renewal also gives 300 Lunite, counted as 300 Astrites since you can trade them 1:1.\n\nEnter the days left shown in the game once: it counts down on its own after that. Leave it empty if you don't have one.")}</h3>
        <div class="field"><span>Days left</span><input class="inp" type="number" min="0" step="1" data-inv-k="sub" value="${plan.subEnd ? sl : ""}" placeholder="No subscription">
        <button type="button" class="sw inv-renew" role="switch" aria-checked="${!!plan.renew}"><i></i><span>Renew when it ends<small class="inv-subh"></small></span></button></div></div>
      <div><h3 class="hq">Bought with Oscillated Coral this version${qi("The Oscillated Coral store sells 7 Radiant and 7 Forging Tides per version update, so the Planner only counts the ones still left.")}</h3>
        <div class="inv-ob"><div class="field"><span class="hq"><i class="it" data-ico="rt"></i><b>Radiant Tides</b></span>${ob(1)}</div><div class="field"><span class="hq"><i class="it" data-ico="ft"></i><b>Forging Tides</b></span>${ob(2)}</div></div></div>
    </div>
    <div class="inv-saved"><span class="inv-at"></span>${inModal ? `<button class="btn-sm" type="button" data-close>Done</button>` : ""}</div>`;
}
function invStatus() {
  const sl = subDaysLeft(), C = planCalc(), n = pullsSince(inv.at);
  const sub = !plan.subEnd ? "" : (plan.renew && sl ? "Renews " : sl ? "Ends " : "Ended ") + new Date(plan.subEnd).toLocaleDateString("en-US", { month: "short", day: "numeric" }) + (C.subAst ? DOT + "+" + fmt(C.subAst) + " Astrites while you save" : "");
  document.querySelectorAll(".inv-subh").forEach(x => x.textContent = sub);
  document.querySelectorAll(".inv-renew").forEach(x => x.setAttribute("aria-checked", String(!!plan.renew)));
  // a green tick and "Saved"; amber with a clock once pulls were made after the last update
  const sv = n ? n + " pull" + (n === 1 ? "" : "s") + " since you last updated your Astrites and Tides" : inv.at ? "updated " + invAgo(inv.at) : "";
  const ic = n ? '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/></svg>'
              : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"><path d="m5.5 12.5 4.2 4.2 8.8-9.4"/></svg>';
  document.querySelectorAll(".inv-at").forEach(x => {
    x.innerHTML = `<i class="inv-ck">${ic}</i><b>Saved</b>${sv ? `<span>${DOT}${esc(sv)}</span>` : ""}`;
    x.classList.toggle("stale", !!n); x.dataset.tip = "Changes save as you type";
  });
}
// the window, for editing it from the Planner without leaving
function openInventory() {
  $("invHead").innerHTML = "Inventory" + qi("What you own right now, as the game shows it. It's also a tab in Collection.");
  $("invBody").innerHTML = invFormHtml(true);
  itemIcons($("invBody")); invStatus();
  const m = $("invModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  popIn(m.querySelectorAll(".inv-tile"));
  const f = m.querySelector("[data-inv-k]"); if (f) setTimeout(() => f.focus(), 60);
}
function closeInventory() {
  const m = $("invModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
// everything that shows the Inventory (not the form you're typing in)
function invChanged() {
  renderPlanner();
  if ($("crTiles")) renderCoral();
  if (DATA && $("hmWallet")) { $("hmWallet").innerHTML = homeWallet(); itemIcons($("hmWallet")); }
  invStatus();
  // the tick gives a small bounce each time something is saved
  document.querySelectorAll(".inv-at:not(.stale) .inv-ck").forEach(x => { x.classList.remove("hit"); void x.offsetWidth; x.classList.add("hit"); });
}
function bindInv(el) {
  el.addEventListener("input", e => {
    const k = e.target.dataset.invK; if (!k) return;
    const v = e.target.value;
    if (k === "ag" || k === "osc") {   // both start counting again from now
      const a = invAg(), o = invOsc();
      coral.have = a == null ? "" : String(a); coral.osc = o == null ? "" : String(o); coral.at = Date.now();
      coral[k === "ag" ? "have" : "osc"] = v; coralSave();
    } else if (k === "sub") setSubDays(v);
    else if (k === "lt") { inv.lt = v; inv.at = Date.now(); invSave(); }
    else { plan[k] = v; inv.at = Date.now(); invSave(); }
    invChanged();
  });
  el.addEventListener("change", e => { const b = e.target.dataset && e.target.dataset.oscb; if (!b) return; plan.oscB[b] = +e.target.value; invChanged(); });
  el.addEventListener("click", e => { if (e.target.closest(".inv-renew")) { plan.renew = !plan.renew; invChanged(); } });
}
bindInv($("invBody")); bindInv($("coInv"));
$("invModal").addEventListener("click", e => { if (e.target === $("invModal") || e.target.closest("[data-close]")) closeInventory(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("invModal").hidden) closeInventory(); });
document.addEventListener("click", e => { if (e.target.closest("[data-inv]")) openInventory(); });
function collItems() {
  const m = {};
  pools.forEach(p => p.rows.forEach(r => {
    if (r.q < 4) return;
    const k = nameKey(r.n);
    (m[k] = m[k] || { k, name: r.n, q: r.q, weapon: !/resonator/i.test(r.k), pulled: 0 }).pulled++;
  }));
  Object.entries((DATA && DATA.roster) || {}).forEach(([k, v]) => {
    if (v.weapon || m[k] || NOT_UNITS.test(v.name) || /rover/i.test(v.name)) return;
    m[k] = { k, name: v.name, q: FOUR_STAR_RES.includes(v.name) ? 4 : 5, weapon: false, pulled: 0 };
  });
  // Rover, one card per element (both looks on it). Everyone starts with Spectro; the other elements unlock in the story
  // and are added in Edit. Each element has its own Resonance Chain, from the story and events, also set in Edit.
  roverEls().forEach(e => m[roverKey(e)] = { k: roverKey(e), name: "Rover (" + e + ")", el: e, q: 5, weapon: false, pulled: e === "Spectro" ? 1 : 0, free: true });
  // every 4- and 5-star weapon too, so ones from the story, events or the shop can be added by hand
  Object.entries(weaponTable()).forEach(([k, v]) => {
    if (m[k] || v.q < 4) return;
    m[k] = { k, name: v.n, q: v.q, weapon: true, pulled: 0 };
  });
  return Object.values(m).map(x => Object.assign(x, { wb: coral.wb[x.k] || 0, count: Math.max(0, x.pulled + (coral.wb[x.k] || 0) + (coll.adj[x.k] || 0)) }));
}
// owned first, most copies first, then by name (re-sorted when you leave Edit)
const collOrder = (a, b) => (b.count > 0) - (a.count > 0) || b.count - a.count || a.name.localeCompare(b.name);
function renderCollection() {
  const items = collItems(), W = coll.kind === "wp", q = coll.q.toLowerCase();
  $("coKind").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", x.dataset.k === coll.kind));
  $("coUnowned").classList.toggle("on", coll.unowned);
  $("coEdit").classList.toggle("on", coll.edit);
  $("coEdit").querySelector("span").textContent = coll.edit ? "Done" : "Edit";
  $("coEdit").querySelector("path").setAttribute("d", coll.edit ? "M4.5 12.5 9.5 17.5 19.5 6.5" : "M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z");   // tick while editing, pencil otherwise
  $("coReset").style.display = coll.edit ? "" : "none";
  const res = items.filter(x => !x.weapon), wps = items.filter(x => x.weapon);
  const own = l => l.filter(x => x.count > 0 && !(x.free && x.k !== roverKey(roverEls()[0])));   // Rover counts once
  const mC = snapMotion($("coChips"));
  $("coChips").innerHTML = [
    [own(res.filter(x => x.q === 5)).length, "5" + STAR + " Resonators", "g"],
    [own(res.filter(x => x.q === 4)).length, "4" + STAR + " Resonators", ""],
    [own(wps.filter(x => x.q === 5)).length, "5" + STAR + " Weapons", "g"],
  ].map(([b, s, c]) => `<div class="chip ${c}"><b>${b}</b><small>${s}</small></div>`).join("");
  // Inventory tab: what you own, then the Corals and the Wavebands bought with them
  const IV = coll.kind === "inv";
  $("coPanel").classList.toggle("inv-mode", IV); $("coList").hidden = IV; $("coFilt").hidden = IV; $("coInv").hidden = !IV; $("coInvRow").hidden = !IV;
  if (IV) {
    playMotion($("coChips"), mC);
    if (coll.sig !== "inv" || !$("coInv").innerHTML) { $("coInv").innerHTML = invFormHtml(false); itemIcons($("coInv")); invStatus(); popIn($("coInv").querySelectorAll(".inv-tile")); }
    coll.sig = "inv";
    renderCoral(); renderWavebands(); itemIcons($("crPanel"));
    return;
  }
  $("coInv").innerHTML = "";
  // filters: element (resonators only) and 5 / 4 stars
  const cfP = (at, v, on, html, tip) => `<button class="pill${on ? " on" : ""}" type="button" ${at}="${v}"${tip ? ` aria-label="${tip}"` : ""}>${html}</button>`;
  const mF = snapMotion($("coFilt"));
  const WT = W ? weaponTable() : {}, wType = x => (WT[x.k] || {}).t || "";
  $("coFilt").innerHTML = (W ? `<div class="cf-g"><span class="cf-l">Type</span><div class="pills">${cfP("data-cft", "", !coll.wt, "All")}${CO_WTS.map(t => cfP("data-cft", t, coll.wt === t, `${typeIcon(t) ? `<img class="wt" src="${esc(typeIcon(t))}" alt="">` : ""}${t}`)).join("")}</div></div>` : `<div class="cf-g"><span class="cf-l">Element</span><div class="pills">${cfP("data-cfe", "", !coll.el, "All")}${CO_ELS.map(e => cfP("data-cfe", e, coll.el === e, `${typeIcon(e) ? `<span class="cf-ic" style="--m:url(&quot;${esc(typeIcon(e))}&quot;)"><img src="${esc(typeIcon(e))}" alt=""></span>` : ""}${e}`)).join("")}</div></div>`) +
    `<div class="cf-g"><span class="cf-l">Quality</span><div class="pills">${cfP("data-cfq", 0, !coll.qf, "All")}${[5, 4].map(n => cfP("data-cfq", n, coll.qf === n, `<span class="cf-st q${n}">${STAR.repeat(n)}</span>`, n + " stars")).join("")}</div></div>`;
  playMotion($("coFilt"), mF);
  const list = (W ? wps : res).filter(x => (x.count > 0 || coll.unowned) && (!q || x.name.toLowerCase().includes(q)) && (W ? !coll.wt || wType(x) === coll.wt : !coll.el || (x.el || elOf(x.name)) === coll.el) && (!coll.qf || x.q === coll.qf));
  const max = W ? 5 : 7;
  // big portrait card, S-level up top, one pip per chain / rank (in Edit, a click opens its chain / rank window)
  const big = x => {
    const rank = x.count ? (W ? "R" + wRank(x) : "S" + Math.min(6, x.count - 1)) : "";
    const lit = W ? (x.count ? wRank(x) : 0) : Math.max(0, Math.min(6, x.count - 1));
    const extra = W ? 0 : Math.max(0, x.count - max), spare = W && x.count ? wSpare(x) : 0;
    const art = ART[x.name], icon = ICONS[x.name], th = a => esc((DATA.thumbs && DATA.thumbs[a]) || a);
    const duo = x.free ? [ART["Male Rover"], ART["Female Rover"]] : null;
    const pic = duo && duo[0] && duo[1] ? `<img class="pic rv-l" src="${th(duo[0])}" alt="" loading="lazy" decoding="async"><img class="pic rv-r" src="${th(duo[1])}" alt="" loading="lazy" decoding="async">`
      : art ? `<img class="pic ${W ? "wp" : ""}" src="${esc((DATA.thumbs && DATA.thumbs[art]) || art)}" alt="" loading="lazy" decoding="async">`
      : icon ? `<img class="pic ${W ? "wp" : "ic"}" src="${esc(icon)}" alt="" loading="lazy">`
      : `<span class="ini">${esc(x.name.slice(0, 1))}</span>`;
    const tip = W && !x.count ? `${x.name} - not owned` : W ? `${x.name} - ${x.count === 1 ? "1 copy" : x.count + " copies"}: ${rank}${spare ? " and " + spare + " more at R1" : ""}. Set the rank you refined it to in Edit.`
      : `${x.name}${rank ? " - " + rank : " - not owned"}${x.count ? " (" + x.count + (x.count === 1 ? " copy" : " copies") + ")" : ""}`;
    const ed = coll.edit, pen = `<span class="ci-pen" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg></span>`;
    const bdAttr = ed ? ` role="button" tabindex="0" data-cho="${esc(x.k)}"` : W ? "" : ` data-build="${esc(x.k)}"`, bdTag = !W && BUILDS[x.k] ? (buildStatusOf(x.k) || {}).all ? `<span class="cv-bd ok" data-tip="Build finished: best Sonata sets, best weapon, skills maxed, every echo Good or better, Lv 90">${CK_SVG}Build</span>` : `<span class="cv-bd">Build</span>` : "";
    const elI = x.el && typeIcon(x.el) ? `<img class="cv-el" src="${esc(typeIcon(x.el))}" alt="${esc(x.el)}">` : "";
    return `<div class="cv q${x.q} ${x.count ? "" : "off"}" data-tip="${esc(ed ? tip + DOT + "click to set its " + (W ? "rank" : "Resonance Chain") : W ? tip : tip + DOT + "click to edit their build")}"${bdAttr}>${pic}${ed ? pen : bdTag}
      ${rank ? `<span class="cv-rank ${(W ? wRank(x) >= 5 : x.count >= max) ? "max" : ""}">${rank}</span>` : ""}
      <div class="cv-foot"><div class="cv-name">${elI}${esc(x.name)}</div>
        <div class="pips">${Array.from({ length: W ? 5 : 6 }, (_, i) => `<i class="${i < lit ? "on" : ""}"></i>`).join("")}</div>
        ${extra ? `<div class="cv-x">+${extra} extra ${extra === 1 ? "copy" : "copies"}</div>` : ""}${spare ? `<div class="cv-x">+${spare} more ${spare === 1 ? "copy" : "copies"} at R1</div>` : ""}</div>
    </div>`;
  };
  const sec = (q5) => {
    // while editing, cards keep the places they had when Edit was pressed, so the one you're changing doesn't run away
    const at = x => coll.edit && coll.ord && x.k in coll.ord ? coll.ord[x.k] : 1e9;
    const l = list.filter(x => x.q === q5).sort((a, b) => at(a) - at(b) || collOrder(a, b));
    if (!l.length) return "";
    const got = own(l).length;
    return `<div class="coll-sec"><h3>${q5}${STAR} ${W ? "Weapons" : "Resonators"} &middot; ${got}${coll.unowned ? " / " + l.length : ""}</h3>
      <div class="coll big">${l.map(big).join("")}</div></div>`;
  };
  $("coList").innerHTML = sec(5) + sec(4) || `<div class="empty" style="text-align:center">Nothing to show.</div>`;
  playMotion($("coChips"), mC);
  // cards animate in when the tab, the unowned filter or edit mode changes (not on every +/- or search letter)
  const sig = coll.kind + "|" + coll.unowned + "|" + coll.edit;
  if (coll.sig && sig !== coll.sig) popIn($("coList").querySelectorAll(".cv, .ci"));
  coll.sig = sig;
  renderCoral(); renderWavebands();
}
$("coList").addEventListener("click", e => {   // view mode: a resonator card opens their build
  const c = !coll.edit && e.target.closest(".cv[data-build]");
  if (c) location.hash = "#build/" + c.dataset.build;
});
$("coList").addEventListener("click", e => {   // Edit: a card opens its Resonance Chain / rank window
  const c = coll.edit && e.target.closest("[data-cho]"); if (c) chOpen(c.dataset.cho);
});
$("coList").addEventListener("keydown", e => {
  const c = coll.edit && (e.key === "Enter" || e.key === " ") && e.target.closest("[data-cho]"); if (c) { e.preventDefault(); chOpen(c.dataset.cho); }
});
$("coKind").querySelectorAll(".pill").forEach(b => b.onclick = () => { coll.kind = b.dataset.k; renderCollection(); });
$("coUnowned").onclick = () => { coll.unowned = !coll.unowned; renderCollection(); };
// Edit keeps a copy of the counts as they were; Done keeps the changes, Cancel puts that copy back.
// Either way a bar at the bottom can undo it for a few seconds.
const collSnap = () => JSON.stringify({ adj: coll.adj, wr: coll.wr });
const collChanged = () => coll.snap != null && collSnap() !== coll.snap;
const collLoad = snap => { const o = JSON.parse(snap); coll.adj = o.adj; coll.wr = o.wr; store.set("wuwa.collection", JSON.stringify(coll.adj)); store.set("wuwa.wrank", JSON.stringify(coll.wr)); };
$("coEdit").onclick = () => {
  if (!coll.edit) { coll.snap = collSnap(); coll.ord = {}; collItems().sort(collOrder).forEach((x, i) => coll.ord[x.k] = i); coll.edit = true; renderCollection(); return; }
  const before = coll.snap, changed = collChanged();
  coll.edit = false; coll.snap = null; renderCollection();
  if (changed) undoBar("Collection changes saved", () => { collLoad(before); renderCollection(); });
};
$("coReset").onclick = () => {
  if (!coll.edit) return;
  if (!collChanged()) { coll.edit = false; coll.snap = null; renderCollection(); return; }   // nothing to drop
  const before = coll.snap, edited = collSnap();
  collLoad(before); coll.edit = false; coll.snap = null; renderCollection();
  undoBar("Changes discarded", () => { collLoad(edited); renderCollection(); });
};
// ---------- Resonance Chains and weapon ranks: set the level itself (like the game's Resonance Chain screen) instead
// of counting copies. Collection's Edit opens a window per resonator / weapon; the build page has a strip of the same steps.
// Copies are worked out from the level: S4 = 5 copies, R3 = 3. A level your pulls already show keeps the pulls as they are
// (extra copies past S6 included); any other level becomes an edit on top of the pulls.
const chItem = k => collItems().find(x => x.k === k);
const chLvl = x => x && x.count > 0 ? Math.min(6, x.count - 1) : -1;                    // -1 = not owned
const chPullLvl = x => x.pulled + x.wb > 0 ? Math.min(6, x.pulled + x.wb - 1) : -1;     // what the pulls alone show
function chSet(k, L) {
  const x = chItem(k); if (!x || x.weapon) return;
  if (x.free && x.pulled && L < 0) return;                                             // everyone has Rover (Spectro)
  const base = x.pulled + x.wb, a = L === chPullLvl(x) ? 0 : L + 1 - base;
  if (a) coll.adj[k] = a; else delete coll.adj[k];
  store.set("wuwa.collection", JSON.stringify(coll.adj));
}
function chSetRank(k, R) {
  const x = chItem(k); if (!x || !x.weapon) return;
  const base = x.pulled + x.wb;
  if (R <= 0) { if (base) coll.adj[k] = -base; else delete coll.adj[k]; delete coll.wr[k]; }
  else {
    if (x.count < R) { const a = R - base; if (a) coll.adj[k] = a; else delete coll.adj[k]; }
    if (R > 1) coll.wr[k] = R; else delete coll.wr[k];
  }
  store.set("wuwa.collection", JSON.stringify(coll.adj)); store.set("wuwa.wrank", JSON.stringify(coll.wr));
}
function chSpare(k, d) {   // a spare weapon copy more or less (kept at R1, for refining later)
  const x = chItem(k); if (!x || !x.weapon || !x.count) return;
  if (d < 0 && wSpare(x) <= 0) return;
  const a = (coll.adj[k] || 0) + d;
  if (a) coll.adj[k] = a; else delete coll.adj[k];
  store.set("wuwa.collection", JSON.stringify(coll.adj));
}
// the steps: Not owned, S0, S1..S6 (each chain's name and effect on hover); sm = the build page's smaller strip
function chSteps(x, sm) {
  const L = chLvl(x), P = chPullLvl(x), C = (DATA && DATA.chains && DATA.chains[x.k]) || [];
  const tip = i => i < 0 ? (x.free && x.pulled ? "" : "You don't have them") : i === 0 ? "Owned, no Resonance Chain yet"
    : C[i - 1] ? `S${i} ${C[i - 1][0]}\n\n${C[i - 1][1]}` : "Resonance Chain " + i;
  const steps = [];
  steps.push(-1);   // (Rover (Spectro) gets a blank there: everyone has it)
  for (let i = 0; i <= 6; i++) steps.push(i);
  return `<div class="ch-seg${sm ? " sm" : ""}" role="radiogroup" aria-label="${esc(x.name)}'s Resonance Chain">${steps.map(i => i < 0 && x.free && x.pulled ? `<span class="ch-s no ch-gap" aria-hidden="true"></span>` : `<button type="button" role="radio" aria-checked="${i === L}"
    class="ch-s${i < 0 ? " no" : ""}${i === L ? " on" : i >= 0 && i < L ? " lit" : ""}${i >= 0 && i <= P ? " pull" : ""}" data-chs="${esc(x.k)}|${i}"
    data-tip="${esc(tip(i) + (i >= 0 && i <= P ? (tip(i) ? "\n\n" : "") + "Your pulls already show this" : ""))}">${i < 0 ? "Not owned" : "S" + i}</button>`).join("")}</div>`;
}
function chRanks(x) {
  const R = x.count ? wRank(x) : 0;
  return `<div class="ch-seg" role="radiogroup" aria-label="${esc(x.name)}'s rank">${[0, 1, 2, 3, 4, 5].map(i => `<button type="button" role="radio" aria-checked="${i === R}"
    class="ch-s${i ? "" : " no"}${i === R ? " on" : i && i < R ? " lit" : ""}" data-chr="${esc(x.k)}|${i}"
    data-tip="${i ? "Refined to Rank " + i + (i > 1 ? " (uses " + (i - 1) + " more " + (i === 2 ? "copy" : "copies") + ")" : "") : "You don't have it"}">${i ? "R" + i : "Not owned"}</button>`).join("")}</div>`;
}
const ch = { k: null };
function chBody() {
  const x = chItem(ch.k); if (!x) return "";
  if (x.free) {   // Rover: every element in one window
    const R = collItems().filter(y => y.free);
    return `<p class="ch-note">Everyone starts as Spectro. The other elements unlock in the story: set the ones you have.</p>
      <div class="ch-els">${R.map(y => { const i = typeIcon(y.el); return `<div class="ch-el"><span class="ch-eln">${i ? `<img src="${esc(i)}" alt="">` : ""}${esc(y.el)}</span>${chSteps(y)}</div>`; }).join("")}</div>`;
  }
  if (x.weapon) {
    const sp = x.count ? wSpare(x) : 0;
    return `${chRanks(x)}
      ${x.count ? `<div class="ch-sp"><span>Spare copies${qi("Copies you keep at R1 to refine it later. They count toward its rank in the pull advice.")}</span><div class="adj"><button type="button" data-chsp="${esc(x.k)}|-1" aria-label="One less" ${sp ? "" : "disabled"}>&minus;</button><span>${sp}</span><button type="button" data-chsp="${esc(x.k)}|1" aria-label="One more">+</button></div></div>` : ""}`;
  }
  const L = chLvl(x), C = (DATA && DATA.chains && DATA.chains[x.k]) || [];
  return `${chSteps(x)}
    ${C.length ? `<div class="ch-list">${C.map((c, i) => `<button type="button" class="ch-r${i < L ? " lit" : ""}" data-chs="${esc(x.k)}|${i + 1}" data-tip="${esc(`S${i + 1} ${c[0]}\n\n${c[1]}`)}">${(p => p ? `<i class="ic"><img class="fi" src="${esc(p)}" alt="" draggable="false"></i><b>${esc(c[0])}</b><small>S${i + 1}</small>` : `<i>${i + 1}</i><b>${esc(c[0])}</b>`)(chainSrc(x.name, i))}</button>`).join("")}</div>` : ""}`;
}
function chHead() {
  const x = chItem(ch.k); if (!x) return "";
  const L = x.weapon ? (x.count ? wRank(x) : 0) : chLvl(x), extra = x.weapon ? 0 : Math.max(0, x.count - 7);
  const st = x.free ? "Resonance Chain for each element" : x.weapon ? (L ? "R" + L + (wSpare(x) ? DOT + wSpare(x) + " spare" : "") : "Not owned")
    : (L < 0 ? "Not owned" : "S" + L) + (extra ? DOT + extra + " extra " + (extra === 1 ? "copy" : "copies") + " from pulls" : "");
  return `${avatar(x.free ? "Rover" : x.name, x.q)}<span class="ch-t"><b>${esc(x.free ? "Rover" : x.name)}</b><small>${esc(st)}</small></span>`;
}
function chDraw(first) {
  $("chHead").innerHTML = chHead();
  const body = $("chBody"), mB = first ? null : snapMotion(body);
  body.innerHTML = chBody();
  if (first) popIn(body.querySelectorAll(".ch-s, .ch-r, .ch-el")); else playMotion(body, mB);
}
function chOpen(k) {
  ch.k = k; chDraw(true);
  const m = $("chModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  const f = m.querySelector(".ch-s.on") || m.querySelector(".ch-s"); if (f) setTimeout(() => f.focus(), 60);
}
function chClose() {
  const m = $("chModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll"); ch.k = null;
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
// a step anywhere (the window or the build page's strip): set it, then redraw what's showing
document.addEventListener("click", e => {
  const s = e.target.closest("[data-chs], [data-chr], [data-chsp]"); if (!s) return;
  const [k, v] = (s.dataset.chs || s.dataset.chr || s.dataset.chsp).split("|");
  if (s.dataset.chs != null) chSet(k, +v); else if (s.dataset.chr != null) chSetRank(k, +v); else chSpare(k, +v);
  if (!$("chModal").hidden) chDraw();
  if (state.view === "collection") renderCollection();
  if (state.view === "build") { renderBuild(); replayClass(document.querySelector(`#bdChain [data-chs="${k}|${v}"]`), "pop"); }
});
$("chModal").addEventListener("click", e => { if (e.target === $("chModal") || e.target.closest("[data-close]")) chClose(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("chModal").hidden) chClose(); });
// arrow keys move along a row of steps, like a radio group
document.addEventListener("keydown", e => {
  const s = e.target.closest && e.target.closest(".ch-s"); if (!s || !/^Arrow(Left|Right)$/.test(e.key)) return;
  const all = [...s.parentNode.querySelectorAll(".ch-s")], n = all[all.indexOf(s) + (e.key === "ArrowRight" ? 1 : -1)];
  if (n) { e.preventDefault(); n.click(); const k = n.dataset.chs || n.dataset.chr; setTimeout(() => { const m = document.querySelector(`[data-chs="${k}"], [data-chr="${k}"]`); if (m) m.focus(); }, 0); }
});
const CO_ELS = ["Glacio", "Fusion", "Electro", "Aero", "Spectro", "Havoc"], CO_WTS = ["Broadblade", "Sword", "Pistols", "Gauntlets", "Rectifier"];
$("coFilt").addEventListener("click", e => {
  const b = e.target.closest("button[data-cfe], button[data-cft], button[data-cfq]"); if (!b) return;
  if (b.dataset.cfe !== undefined) coll.el = b.dataset.cfe; else if (b.dataset.cft !== undefined) coll.wt = b.dataset.cft; else coll.qf = +b.dataset.cfq;
  renderCollection();
});
$("coSearch").addEventListener("input", e => { coll.q = e.target.value.trim(); renderCollection(); });

// ---------- Corals, with the official rules ("Convene Details"):
// 5-star resonator 15 Afterglow (40 from the 8th copy), 4-star resonator 3 (8 from the 8th), 5-star weapon 15,
// 4-star weapon 3, +30 when a featured-banner 5-star isn't the featured one; 3-star weapon 15 Oscillated.
function coralEarned(since) {   // since: only pulls after this time (ms) count
  const copies = {}; let ag = 0, osc = 0;
  Object.entries(coll.adj).forEach(([k, a]) => { if (a > 0) copies[k] = a; });   // copies you added by hand count as owned
  [...allRows].reverse().forEach(r => {                                          // oldest first
    const on = !since || srvToMs(r.t) > since;
    if (r.q === 3) { if (on) osc += 15; return; }
    if (!/resonator/i.test(r.k)) { if (on) ag += r.q === 5 ? 15 : r.q === 4 ? 3 : 0; return; }
    const k = nameKey(r.n), n = copies[k] = (copies[k] || 0) + 1;
    if (!on) return;
    ag += r.q === 5 ? (n <= 7 ? 15 : 40) : r.q === 4 ? (n <= 7 ? 3 : 8) : 0;
    if (r.status === "lost") ag += 30;
  });
  return { ag, osc };
}
function renderCoral() {
  if (!$("crTiles")) {
    $("crPanel").innerHTML = `<div class="panel-head"><h2 class="hq">Corals${qi("Earned is worked out from your pulls with the official rules: 15 per 5" + STAR + " resonator (40 from the 8th copy), 3 per 4" + STAR + " resonator (8 from the 8th), 15 per 5" + STAR + " weapon, 3 per 4" + STAR + " weapon, and 30 extra for each lost 50/50. Oscillated: 15 per 3" + STAR + " weapon.\n\nAdd the Afterglow you have to your Inventory to see how much you've spent. Afterglow buys Radiant, Forging and Lustrous Tides (8 each, no limit) and Wavebands (360 each).\n\nOscillated Coral buys Radiant, Forging and Lustrous Tides: 70 each, up to 7 of each per version update. The Planner counts them in.")}</h2></div><div id="crTiles"></div>`;
  }
  const oh = invOsc();
  const { ag, osc } = coralEarned(), have = invAg(), spent = have == null ? null : ag - have;
  const mT = snapMotion($("crTiles"));
  $("crTiles").innerHTML = `<div class="tiles t3">
    <div class="tile"><span class="l">Afterglow earned</span><span class="v g">${fmt(ag)}</span><span class="s">${have == null ? "from your pulls" : "you have " + fmt(have)}</span></div>
    <div class="tile"><span class="l">Afterglow spent</span><span class="v">${spent == null ? "?" : fmt(Math.max(0, spent))}</span><span class="s">${spent == null ? "add yours to the Inventory" : spent < 0 ? "more than pulls gave" : "so far"}</span></div>
    <div class="tile"><span class="l">Oscillated earned</span><span class="v">${fmt(osc)}</span><span class="s">${oh == null ? "from your pulls" : `you have ${fmt(oh)}: ${Math.floor(oh / 70)} ${Math.floor(oh / 70) === 1 ? "Tide" : "Tides"}`}</span></div>
  </div>`;
  playMotion($("crTiles"), mT);
}
function renderWavebands() {
  const items = collItems(), byK = {};
  items.forEach(x => byK[x.k] = x);
  const rows = Object.keys(coral.wb).filter(k => coral.wb[k] > 0 && byK[k]).sort((a, b) => byK[a].name.localeCompare(byK[b].name));
  const opts = items.filter(x => !x.weapon && x.q === 5 && !STANDARD_5.includes(x.name) && !/rover/i.test(x.name) && !coral.wb[x.k])
    .sort((a, b) => a.name.localeCompare(b.name)).map(x => [x.k, x.name]);
  $("wbPanel").innerHTML = `<div class="panel-head"><h2 class="hq">Wavebands bought with Corals${qi("Your pull history can't see Wavebands bought in the Afterglow Coral store, so add them here: each one counts as a copy in your Collection.\n\nThe Afterglow Coral store sells up to 2 Wavebands of each featured 5" + STAR + " while their banner runs, for 360 each.")}</h2></div>
    ${rows.length ? `<div class="wb-list">${rows.map(k => `<div class="wb-row">${avatar(byK[k].name, 5)}<span class="nm">${esc(byK[k].name)}</span>
      <div class="adj"><button data-wb="${esc(k)}" data-d="-1" title="One less">&minus;</button><span>&times;${coral.wb[k]}</span><button data-wb="${esc(k)}" data-d="1" title="One more">+</button></div></div>`).join("")}</div>`
      : `<p class="note" style="margin:0 0 16px">None yet.</p>`}
    <div class="field"><span>Add a resonator</span>${csel('id="wbPick"', [["", "Pick a resonator"], ...opts], "")}</div>`;
}
$("wbPanel").addEventListener("click", e => {
  const b = e.target.closest("button[data-wb]"); if (!b) return;
  const n = (coral.wb[b.dataset.wb] || 0) + +b.dataset.d;
  if (n > 0) coral.wb[b.dataset.wb] = n; else delete coral.wb[b.dataset.wb];
  coralSave(); renderCollection();
});
$("wbPanel").addEventListener("change", e => {
  if (e.target.id !== "wbPick" || !e.target.value) return;
  coral.wb[e.target.value] = 1; coralSave(); renderCollection();
});

const DOT = " " + String.fromCharCode(183) + " ";
// help icon: the text shows in the tooltip on hover / tap
const qi = (text, id) => `<i class="qi" tabindex="0" role="img" aria-label="Help"${id ? ` id="${id}"` : ""} data-tip="${esc(text)}">?</i>`;
const labelQ = (label, text, id) => `<span class="hq"><b title="${esc(label)}">${label}</b>${qi(text, id)}</span>`;
