// ================================================================== Home: what's on now, what to do next, the account at a glance
const AVG5 = (() => { let s = 0, surv = 1; for (let n = 1; n <= HARD5; n++) { s += surv; surv *= 1 - rate5(n); } return s; })();   // average pulls per 5-star
const verN = v => (String(v || "").match(/\d+/g) || []).slice(0, 3).reduce((a, x, i) => a + (+x) * [1e6, 1e3, 1][i], 0);
const fmtDay = t => { const m = /(\d{4})-(\d\d)-(\d\d)/.exec(t || ""); return m ? MON[+m[2] - 1] + " " + (+m[3]) : ""; };
const hmSvg = (p, s) => `<svg width="${s || 18}" height="${s || 18}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
const HM_P = {
  code: '<path d="M3 7.5A1.5 1.5 0 0 1 4.5 6h15A1.5 1.5 0 0 1 21 7.5V10a2 2 0 0 0 0 4v2.5a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 16.5V14a2 2 0 0 0 0-4Z"/><path d="M15 6.5v2M15 11v2M15 15.5v2"/>',
  coral: '<path d="M12 3c3.5 4 6 7.2 6 10.2A6 6 0 0 1 6 13.2C6 10.2 8.5 7 12 3Z"/><path d="M9.5 14.5a2.5 2.5 0 0 0 2.5 2.5"/>',
  moon: '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5Z"/>',
  pulls: '<path d="M12 3c.6 4.6 3.4 7.4 8 8-4.6.6-7.4 3.4-8 8-.6-4.6-3.4-7.4-8-8 4.6-.6 7.4-3.4 8-8Z"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  cal: '<rect x="3" y="4.5" width="18" height="16" rx="2"/><path d="M3 9.5h18M8 2.5v4M16 2.5v4"/>',
  go: '<path d="m9 6 6 6-6 6"/>',
  bag: '<path d="M5 8h14l-1.2 12.1a1 1 0 0 1-1 .9H7.2a1 1 0 0 1-1-.9L5 8z"/><path d="M9 8V6.5a3 3 0 0 1 6 0V8"/>',
  dl: '<path d="M12 3v12M7 10l5 5 5-5"/><path d="M4 17v2.5A1.5 1.5 0 0 0 5.5 21h13a1.5 1.5 0 0 0 1.5-1.5V17"/>',
};
const home = { allTodo: false };
// someone or something announced or teased but not out yet: what's known about it (picture, guide page), and its picture;
// a weapon without one yet gets its type's icon (tag: what the official notice says about it, e.g. "Fusion/Rectifier")
const teaserOf = n => { const LK = (DATA && DATA.leaks) || {}; return [...arr(LK.chars), ...arr(LK.wpns)].find(y => y && nameKey(y.name) === nameKey(n)) || {}; };
// a resonator's poster ("po", 9:16) and, for 5-stars, splash art ("sp"), released or not
const artsOf = n => arr(DATA && DATA.arts).find(y => y && nameKey(y.name) === nameKey(n)) || {};
// the biggest upright picture there is of someone: { src, c }, where c says how to crop it ("" poster, "pt" portrait, "sq" small square)
const bigArt = n => { const a = artsOf(n); if (a.po) return { src: a.po, c: "" }; const t = ART[n] || (/^Rover/.test(n) ? ART["Female Rover"] || ART["Male Rover"] : ""); return t ? { src: t, c: "pt" } : { src: soonPic(n), c: "sq" }; };
// how far down their face is in their splash art (% of its height), so a wide crop always shows it; most are around 37
const SP_FACE = { anna: 26, brant: 30, calcharo: 28, camellya: 52, chisa: 46, encore: 45, hiyuki: 52, jianxin: 32, denia: 33, lucielle: 44, lucy: 48, lupa: 46, luukherssen: 49, lynae: 28, phoebe: 47, rebecca: 54, hsin: 32, shorekeeper: 40, qiuyuan: 33 };
const spF = n => `--f:${SP_FACE[nameKey(n)] || 38}%`;
// a strip of them side by side, for a card's background: posters for resonators, the weapons' own pictures for weapons
const artStrip = (names, W) => `<span class="as${W ? " w" : ""}${names.length === 1 ? " n1" : ""}" aria-hidden="true">${names.map(n => { const p = W ? { src: ART[n] || soonPic(n), c: ART[n] ? "" : "ic" } : bigArt(n); return `<i>${p.src ? `<img class="${p.c}" src="${esc(p.src)}" alt="">` : ""}</i>`; }).join("")}</span>`;
const soonPic = n => ICONS[n] || resPic(n) || teaserOf(n).img || "";
const verStart = v => { const x = arr(DATA && DATA.official && DATA.official.upcoming).find(y => y && y.version === v && y.starts); return (x && x.starts) || ((DATA && DATA.leaks && DATA.leaks.rel) || {})[v] || ""; };
const tagWpn = t => String(t || "").split("/").pop().trim(), tagEl = t => /\//.test(t || "") ? String(t).split("/")[0].trim() : "";
function appUpdate() {
  const u = DATA && DATA.update, v = DATA && DATA.app && DATA.app.version;
  return u && u.tag && v && verN(u.tag) > verN(v) ? u : null;
}
const KIND_NAME = { featured: "Featured", collab: "Collab", reverb: "Reverb", anniversary: "Anniversary" };
function homeNow(C) {
  const rows = Object.keys(OFFICIAL_POOL).map(Number).map(type => {
    const live = liveBanners(type); if (!live.length) return null;
    const W = OFFICIAL_POOL[type][0] === "weapon";
    return { type, W, p: pools.find(x => x.type === type), feat: uniqNames(live.flatMap(b => arr(b.five))), end: live.map(b => b.end).sort()[0], kind: live[0].kind };
  }).filter(Boolean);
  const ban = r => {
    const pity = r.p ? r.p.p5 : 0, label = r.kind === "reverb" ? (r.W ? "Weapon" : "Resonator") + " Reverb Convene" : (KIND_NAME[r.kind] || "Featured") + (r.W ? " Weapon" : " Resonator") + " Convene";
    const g = r.type !== FEATURED_RES ? "" : r.p && r.p.guaranteed ? `<span class="tm-chip ok">Guaranteed</span>` : `<span class="tm-chip">50/50</span>`;
    return `<a class="hb" href="#tracker" data-pool="${r.type}">${artStrip(r.feat.slice(0, 4), r.W)}
      <span class="hb-t">${g}<span class="hb-left">${timeLeft(r.end, true)}</span></span>
      <span class="hb-b"><span class="hb-n"><small>${esc(label)}</small><b>${esc(r.feat.join(", "))}</b></span>
        <span class="hn-pity"><b>${pity}<small>/${HARD5}</small></b><span>5${STAR} pity</span></span></span></a>`;
  };
  const cls = C.chance >= .9 ? "t-good" : C.chance >= .5 ? "t-mid" : "t-bad";
  const what = goalLabel(C.W, C.goal) + (C.W ? " featured weapon" : C.goal > 1 ? " featured resonator" : "") + (C.wGoal ? " + R" + C.wGoal + " weapon" : "");
  const subPic = ((DATA && DATA.items) || {}).sub;
  // the Lunite Subscription: days left out of 30, and when it ends or renews; opens the Inventory, where it's set
  const sL = C.subLeft, sDay = plan.subEnd ? new Date(plan.subEnd).toLocaleDateString("en-US", { month: "short", day: "numeric" }) : "";
  const sub = !plan.subEnd ? "" : `<a class="hn-chance hn-sub${sL && sL > 3 || sL && plan.renew ? "" : " low"}" href="#collection/inv">
      <span class="hn-subp">${subPic ? `<img src="${esc(subPic)}" alt="">` : hmSvg(HM_P.moon, 24)}</span>
      <span class="hn-cm"><b>Lunite Subscription</b><span>${sL ? (plan.renew ? "Renews " : "Ends ") + sDay + DOT + "90 Astrites a day" : "Ended " + sDay + DOT + "set the days again after renewing"}</span>
        <span class="hn-subb" aria-hidden="true"><i style="width:${Math.min(100, sL / 30 * 100).toFixed(1)}%"></i></span></span>
      <span class="hn-subd">${sL ? `<b>${sL}</b><small>day${sL === 1 ? "" : "s"} left</small>` : "<b>Ended</b>"}</span></a>`;
  return `<div class="panel-head"><h2>Right now</h2></div>
    ${rows.length ? `<div class="hb-g">${rows.map(ban).join("")}</div>` : `<p class="note" style="margin:0">The banners on now show up once the tracker has run while online.</p>`}
    <a class="hn-chance" href="#planner"><span class="v ${cls}">${planPct(C.chance)}</span>
      <span class="hn-cm"><b>Chance for ${esc(what)}</b><span>with the ${fmt(C.have)} pulls you'll have${C.D ? " in " + C.D + " day" + (C.D === 1 ? "" : "s") : ""}</span></span>
      <span class="td-go">${hmSvg(HM_P.go, 16)}</span></a>
    ${sub}
    <h3 class="hm-sec hq">Coming next${qi("Banners that are announced but haven't started, then characters teased for later versions. New banners are usually announced a few days before the current ones end, and show up here once the tracker has run after that.")}</h3>
    ${homeUpcoming(C)}`;
}
// what's coming, soonest first: { kind, ver, phase, res: new resonators, wpn: new weapons, re: reruns with them, start, end, exp }.
// kind: "ban" (an official banner notice), "ann" (named in the version's notice; exp: the dates are expected, not official)
// or "tease" (no notice yet)
function upcomingItems() {
  const o = (DATA && DATA.official) || {}, now = srvNow().slice(0, 16), all = arr(o.banners), LK = (DATA && DATA.leaks) || {}, items = [], has = (L, n) => arr(L).some(x => nameKey(x) === nameKey(n));
  const soon = all.filter(b => String(b.start).slice(0, 16) > now), by = {};
  soon.forEach(b => { (by[b.start] = by[b.start] || []).push(b); });
  Object.keys(by).sort().forEach(st => {
    const L = by[st], fv = k => uniqNames(L.filter(b => b.item === k).flatMap(b => arr(b.five))), res = fv("resonator"), wp = fv("weapon"), isNew = n => !all.some(b => b.item === "resonator" && String(b.start).slice(0, 16) <= now && has(b.five, n));
    items.push({ kind: "ban", ver: L.map(b => b.version).find(Boolean) || "", res: res.filter(isNew), re: res.filter(n => !isNew(n)), wpn: wp.filter(n => teaserOf(n).img), wre: wp, start: st, end: L.map(b => b.end).sort()[0] });
  });
  // new 5-stars from a version's maintenance notice, before their banner notice is out: one per phase
  const maxV = Math.max(0, ...all.map(b => verN(b.version))), ann = {};
  arr(o.upcoming).filter(x => x && x.name && !soon.some(b => has(b.five, x.name))).forEach(x => { const k = x.version + "|" + (x.phase || 0); (ann[k] = ann[k] || []).push(x); });
  Object.values(ann).forEach(L => {
    const x = L[0], ph = arr(((DATA && DATA.phases) || {})[x.version]).find(p => p && p.n === x.phase) || {}, st = x.from || (x.phase > 1 ? "" : verStart(x.version));
    items.push({ kind: "ann", exp: 1, ver: x.version, phase: x.phase || 0, res: uniqNames(L.filter(y => y.item !== "weapon").map(y => y.name)), wpn: uniqNames(L.filter(y => y.item === "weapon").map(y => y.name)),
      re: arr(ph.res).filter(n => !L.some(y => nameKey(y.name) === nameKey(n)) && !soon.some(b => has(b.five, n))), start: st, end: x.to || "", tags: Object.fromEntries(L.map(y => [y.name, y.tag])) });
  });
  // teased for later versions, before any notice: grouped by version, with its start date when known
  const seen = new Set(items.flatMap(x => [...x.res, ...x.wpn, ...x.re]).map(nameKey)), lv = {};
  arr(LK.chars).filter(x => x && x.name && verN(x.ver) > maxV && !seen.has(nameKey(x.name)) && !ICONS[x.name]).forEach(x => { (lv[x.ver] = lv[x.ver] || []).push(x.name); });
  Object.keys(lv).forEach(v => items.push({ kind: "tease", ver: v, res: lv[v], wpn: [], re: [], start: verStart(v), end: "" }));
  return items.sort((a, b) => (a.kind === "tease") - (b.kind === "tease") || verN(a.ver) - verN(b.ver) || (a.phase || 0) - (b.phase || 0));
}
const upDay = t => fmtSrv(String(t).length > 10 ? t : t + " 00:00").replace(/, .*/, "");
const upIn = t => { const d = Math.ceil((srvToMs(String(t).length > 10 ? t : t + " 00:00") - Date.now()) / 864e5); return d > 0 ? "in " + d + " day" + (d === 1 ? "" : "s") : "today"; };
const upDates = x => x.start ? x.end ? upDay(x.start) + " \u2013 " + upDay(x.end) : "From " + upDay(x.start) : "Dates not out yet";
// a resonator's or weapon's element and weapon type, from the teasers or the notice
const upInfo = (x, n) => { const t = teaserOf(n), tg = (x.tags || {})[n]; return { el: t.el || tagEl(tg), wpn: String(t.wpn || tagWpn(tg) || "").replace(/^Pistol$/, "Pistols"), id: t.id, q: t.q }; };
const upTags = (i, noEl) => { const ico = (k, wp) => { const p = typeIcon(k); return p ? `<img class="up-ico${wp ? " wp" : ""}" src="${esc(p)}" alt="">` : ""; };
  return (i.el && !noEl ? `<span class="up-tag el" style="--ec:${EL_COLOR[i.el] || "var(--fg-50)"}">${ico(i.el) || `<i class="el-dot" style="background:var(--ec)"></i>`}${esc(i.el)}</span>` : "") + (i.wpn ? `<span class="up-tag">${ico(i.wpn, 1)}${esc(i.wpn)}</span>` : ""); };
// a weapon's picture, or its type's icon while there's none
const upWpnPic = (x, n) => { const p = soonPic(n), t = p ? "" : typeIcon(upInfo(x, n).wpn); return p ? `<i class="cnx-wp"><img src="${esc(p)}" alt=""></i>` : t ? `<i class="cnx-wp"><img class="up-ico wp" src="${esc(t)}" alt=""></i>` : ""; };
const upRe = x => x.re.length ? `<span class="cnx-re"><small>${x.exp ? "Expected reruns" : "Reruns"}</small><span>${x.re.slice(0, 4).map(n => { const p = ICONS[n] || resPic(n); return p ? `<img src="${esc(p)}" alt="${esc(n)}" data-tip="${esc(n)}">` : ""; }).join("")}</span></span>` : "";
const UP_EXP = "The official notice names who is new in this version, but not their banner dates. These are the expected ones: the official dates replace them as soon as they're out.";
function homeUpcoming(C) {
  const L = upcomingItems();
  if (!L.length) return `<div class="hn-none">Not announced yet${C.endB ? DOT + "these banners end " + esc(fmtSrv(C.endB)) : ""}</div>`;
  // a banner with someone new gets a card with their poster
  const card = x => { const n = x.res[0], a = artsOf(n), i = upInfo(x, n), p = a.po || soonPic(n);
    return `<button class="cnx" type="button" data-up="${esc(x.ver)}" style="--ec:${EL_COLOR[i.el] || "var(--primary)"}">
      ${artBack(x.res[0])}${p ? `<img class="cnx-art${a.po ? "" : " sq"}" src="${esc(p)}" alt="">` : ""}
      <span class="cnx-b"><span class="cnx-top">${x.ver ? "Version " + esc(x.ver) : "New banner"}${x.phase ? DOT + "Phase " + (x.phase > 1 ? "II" : "I") : ""}</span>
        <b class="cnx-n">${esc(nameList(x.res))}</b>
        <span class="up-tags">${upTags(i)}</span>
        <span class="cnx-d"><b>${esc(upDates(x))}</b><small>${x.start ? upIn(x.start) : ""}${x.exp && x.end ? (x.start ? DOT : "") + `<u data-tip="${esc(UP_EXP)}">expected</u>` : ""}</small></span>
        <span class="cnx-f">${x.wpn.slice(0, 2).map(w => `<span class="cnx-w">${upWpnPic(x, w)}<span>${esc(w)}</span></span>`).join("")}${upRe(x)}</span></span></button>`; };
  // only reruns, or only a weapon: a row
  const row = x => { const N = x.re.length ? x.re : x.wpn.length ? x.wpn : arr(x.wre);
    return `<div class="hn-up"><span class="hn-pics">${N.slice(0, 4).map(n => { const p = soonPic(n); return p ? `<img src="${esc(p)}" alt="" title="${esc(n)}">` : ""; }).join("")}</span>
      <span class="hn-mid"><b>${esc(N.join(", "))}</b><span>${x.ver ? "Version " + esc(x.ver) : ""}${x.phase ? DOT + "Phase " + (x.phase > 1 ? "II" : "I") : ""}</span></span>
      <span class="hn-when"><b>${x.start ? "Starts " + esc(String(x.start).length > 10 ? fmtSrv(x.start) : upDay(x.start)) : "Later"}</b><span>${x.start ? upIn(x.start) : "dates not out yet"}</span></span></div>`; };
  // teased: their posters side by side
  const strip = x => `<button class="cnx-tz" type="button" data-up="${esc(x.ver)}"><span class="cnx-th"><b>Version ${esc(x.ver)}</b><small>${x.start ? "Starts " + esc(upDay(x.start)) + DOT + upIn(x.start) : "Teased" + DOT + "dates not out yet"}</small>${hmSvg(HM_P.go, 16)}</span>
    <span class="cnx-ps">${x.res.slice(0, 6).map(n => { const a = artsOf(n), p = a.po || soonPic(n); return `<span class="cnx-p">${p ? `<img class="${a.po ? "" : "sq"}" src="${esc(p)}" alt="">` : ""}<b>${esc(n)}</b></span>`; }).join("")}</span></button>`;
  const big = L.filter(x => x.kind !== "tease" && x.res.length), rows = L.filter(x => x.kind !== "tease" && !x.res.length), tz = L.filter(x => x.kind === "tease");
  return `<div class="hn-list">${big.length ? `<div class="cnx-g">${big.map(card).join("")}</div>` : ""}${rows.map(row).join("")}${tz.map(strip).join("")}</div>`;
}
const hmEcho = { key: "", v: null };
function homeEchoes() {
  const key = JSON.stringify([BUILDS, BAG, !!(G8() && G8().chars)]);
  if (hmEcho.key === key && hmEcho.v) return hmEcho.v;
  const v = { moves: [], all: [] };
  v.moves = bagInfo().moves;
  try { v.all = rareEchoes(); } catch (e) { }
  hmEcho.key = key; hmEcho.v = v; return v;
}
// ---------- what to pull next: each banner's 5-star scored for your account: the teams it completes or improves, its place
// on the tier list, the copies you have, a weapon your resonators are missing
const STD_W = () => { const W = (DATA && DATA.wstats) || {}, T = weaponTable(); return Object.keys(W).filter(n => W[n] && !W[n].r && (T[nameKey(n)] || {}).q === 5); };
// a resonator's element, and their Resonance Chain node i (0-5) as [name, effect], when the game data has it
const elOf = n => { const k = nameKey(n), K = KITS[n] || KITS[Object.keys(KITS).find(x => nameKey(x) === k)]; return (K || [])[0] || ""; };   // team lists may drop punctuation (Yangyang Xuanling)
const chainNode = (n, i) => { const C = ((DATA && DATA.chains) || {})[nameKey(n)]; return Array.isArray(C) && C[i] ? C[i].map(x => String(x).replace(/\s+/g, " ").trim()) : null; };
// what a chain node does, roughly: [kind, element, %]. team-el: an element's DMG Bonus for the whole team; team: a buff for
// the whole team; heal; energy; self: more damage for them
function chainKind(t) {
  t = String(t || "");
  const el = t.match(/(Glacio|Fusion|Electro|Aero|Spectro|Havoc) DMG Bonus[^.]*?(all team members|all Resonators|the team|nearby Resonators|team members)/i)
    || t.match(/(all team members|all Resonators|the team|team members)[^.]*?(Glacio|Fusion|Electro|Aero|Spectro|Havoc) DMG/i);
  const pc = (t.match(/by (\d+(?:\.\d+)?%)/) || [])[1] || "";
  if (el) return ["team-el", /^(Glacio|Fusion|Electro|Aero|Spectro|Havoc)$/i.test(el[1]) ? el[1] : el[2], pc];
  if (/(all team members|all Resonators in the team|the whole team|team members'|nearby Resonators)[^.]*(ATK|DMG|Crit)/i.test(t)) return ["team", "", pc];
  if (/Heal|recover|Shield/i.test(t) && !/DMG|Crit/i.test(t)) return ["heal", "", pc];
  if (/Energy|Concerto|Cooldown/i.test(t) && !/DMG|Crit|ATK/i.test(t)) return ["energy", "", pc];
  if (/DMG|Crit|ATK|Multiplier|damage/i.test(t)) return ["self", "", pc];
  return ["other", "", pc];
}
// the guide's rating of Resonance Chain node i (0-5): [stars 1-5, label, why], or null
const chainRate = (n, i) => { const c = g8Char(n), q = c && arr(c.seq).find(x => +x[0] === i + 1); return q ? [+q[1], q[2], q[3]] : null; };
const RATE_W = { 5: 1.2, 4: 1, 3: .6, 2: .3, 1: .15 };
// Simulated damage at each Resonance Chain level, S0 to S6: one target, their own rotation, with two teammates' buffs.
// A fixed copy of version 3.8's numbers (newer resonators added at launch): it doesn't update by itself.
// key -> [rotation seconds, [DPS S0..S6], teammates]
const DPS_SIM_V = "3.8", DPS_SIM_NEW = { anna: "4.0" };   // newer ones, copied at their launch
const simVer = n => DPS_SIM_NEW[nameKey(n)] || DPS_SIM_V;
const DPS_SIM = {
  aalto: [5.5, [12903,12903,13763,16944,17730,18342,19612], ""],
  anna: [6.68, [67245,71384,71384,84554,88986,93688,148658], "Suoming+Mornye"],   // 4.0 launch, her Tune Concord rotation
  aemeath: [10.96, [146568,156675,191124,247491,261606,261606,465426], "Lynae+Mornye"],
  augusta: [12.51, [117278,137202,171642,202030,212882,212882,289208], "Iuno+The Shorekeeper"],
  brant: [7.67, [78893,91385,123328,151452,151452,157401,196223], "Lupa+Jingran"],
  calcharo: [13.4, [29219,29219,29311,31974,34451,34805,37994], ""],
  camellya: [15.5, [74249,81786,100572,112935,118199,126877,161059], "Lynae+Mornye"],
  cantarella: [7.06, [40355,47727,63137,74367,74367,75041,92336], "Phrolova+Qiuyuan"],
  carlotta: [13.3, [90807,100246,121103,152529,161685,167117,212136], "Lynae+Mornye"],
  cartethyia: [13.23, [107200,122853,161578,201993,213731,213731,263152], "Ciaccona+Chisa"],
  changli: [9.78, [68304,68498,80348,85102,91264,112413,141034], "Brant+Lupa"],
  chisa: [7.21, [31826,37678,50835,64347,64347,69410,89147], "Aemeath+Denia"],
  chixia: [8.83, [29162,30622,30622,31421,31421,34872,34872], ""],
  ciaccona: [4.5, [84287,94667,100525,102785,117711,123806,134816], "Cartethyia+Chisa"],
  danjin: [7.61, [16075,17697,19416,20157,20704,23349,25033], ""],
  denia: [5.63, [83102,88727,117285,168777,176688,180485,263568], "Aemeath+Chisa"],
  encore: [11.69, [31763,32960,34013,34013,36574,36919,39482], ""],
  galbrena: [12.2, [116333,125420,156697,188381,202250,205755,291763], "Lupa+Mornye"],
  hiyuki: [10.5, [162781,184523,221075,290851,306790,319535,423759], "Lucilla+Suisui"],
  hsin: [10.6, [215294,234405,276931,342552,362770,362770,579518], "Suoming+The Shorekeeper"],
  iuno: [13.36, [112013,126388,146978,174328,174328,184846,241705], "Lynae+Mornye"],
  jingran: [13.37, [167329,179776,241043,278255,293390,293390,470749], "Iuno+The Shorekeeper"],
  jinhsi: [10.2, [96558,111129,111129,128200,137615,158510,194439], "Hsin+The Shorekeeper"],
  jiyan: [12.17, [58922,58922,65466,80382,86054,100965,132430], "Iuno+Ciaccona"],
  lingyang: [12.7, [25234,25234,25234,26279,28345,29359,32339], ""],
  lucilla: [7.53, [91534,97324,114416,128958,129569,132141,196969], "Hiyuki+Suisui"],
  lucy: [11.83, [104445,110212,137101,186148,196251,196251,273857], "Rebecca+Mornye"],
  lumi: [12.41, [10762,10762,11100,11569,12231,12231,12552], ""],
  lupa: [7.18, [55225,64023,73910,95989,116146,120801,139400], "Aemeath+Mornye"],
  luukherssen: [12.4, [127869,145202,181097,225804,241357,247885,353878], "Denia+Mornye"],
  lynae: [6.84, [79761,85371,95476,114987,121451,131645,151415], "Aemeath+Mornye"],
  mortefi: [5.9, [29027,30541,30541,31647,41172,43657,47410], "Jingran+Lupa"],
  phoebe: [11.6, [93822,103808,121025,151499,168096,174802,187201], "Lynae"],
  phrolova: [9.78, [132778,143072,174702,231511,248237,248237,348688], "Lucilla+Qiuyuan"],
  qingxiao: [12.4, [169516,195156,225322,273146,290349,293229,395003], "Denia+Mornye"],
  qiuyuan: [6.35, [31079,35828,40431,49401,53577,58030,68121], "Sigrika+Ciaccona"],
  rebecca: [6.56, [71049,72521,83640,103998,113500,119662,151140], "Yangyang Xuanling+Suisui"],
  roccia: [6.65, [47605,49493,58178,68655,85055,89531,108901], "Phrolova+Cantarella"],
  roveraero: [5.96, [19408,19408,19408,21035,22130,22929,25269], ""],
  roverelectro: [7.69, [41311,41311,41311,44780,47029,49945,49945], "Hsin+Suisui"],
  roverhavoc: [11.3, [28228,28922,28922,28922,31534,32778,38428], ""],
  roverspectro: [5.56, [21732,23608,26016,26016,26016,27643,30546], ""],
  sanhua: [3.4, [32793,32793,32793,37014,40408,51666,56869], "Suoming+The Shorekeeper"],
  sigrika: [11.36, [153622,164589,213787,238022,255231,262283,418233], "Qiuyuan+Ciaccona"],
  suoming: [8.47, [68857,76501,86545,101775,109539,114020,140268], "Hsin+The Shorekeeper"],
  taoqi: [8.44, [7222,7222,7826,7826,7826,8376,8590], ""],
  xiangliyao: [13.3, [73383,84147,91457,100627,103916,131364,157151], "Lynae+Mornye"],
  yangyang: [5.03, [16094,16094,16094,16641,18003,21059,21495], ""],
  yangyangxuanling: [11.38, [198998,219891,254241,309507,328347,328347,545789], "Chisa+Suisui"],
  yinlin: [6.46, [58753,60759,63161,82369,87546,92183,103646], "The Shorekeeper"],
  yuanwu: [2.96, [26470,26470,26470,32779,32779,34827,38943], ""],
  zani: [12.64, [92760,112544,131727,144547,155455,159766,194597], "Phoebe+The Shorekeeper"],
  zhezhi: [7.02, [55428,60933,66871,76652,80999,101139,119679], "Carlotta+The Shorekeeper"]
};
const simDps = n => DPS_SIM[nameKey(n)] || null;
// how much more damage going from S a to S b does (0.295 = +29.5%), or null without numbers
const simGain = (n, a, b) => { const x = simDps(n); if (!x) return null; const p = x[1][Math.max(0, a)], q = x[1][b]; return p && q ? q / p - 1 : null; };
const gainTxt = g => (g >= 0 ? "+" : "") + (Math.abs(g) < .1 ? (g * 100).toFixed(1) : Math.round(g * 1000) / 10).toString().replace(/\.0$/, "") + "%";
const kDps = v => v >= 1e6 ? (v / 1e6).toFixed(2) + "M" : Math.round(v / 1e3) + "k";
function simTip(n, a, b) {
  const x = simDps(n); if (!x) return "";
  return `Simulated on one target: their own rotation (${x[0]}s), with ${x[2] ? x[2].replace(/\+/g, " and ") + " buffing them" : "no teammates"}.\n\nS${Math.max(0, a)}: ${kDps(x[1][Math.max(0, a)])} DPS\nS${b}: ${kDps(x[1][b])} DPS\n\nVersion ${simVer(n)} numbers: they don't update by themselves. Compare the % between resonators, not the DPS: each one is simulated with different teammates.`;
}
// the soonest new limited resonators (reruns don't count), from the same list as Coming next: { names, at, when: who comes
// when, if they don't all start together }
function nextNewRes() {
  const L = upcomingItems().filter(x => x.res.length); if (!L.length) return null;
  const S = L.filter(x => x.ver === L[0].ver), d = S.map(x => x.start ? (String(x.start).length > 10 ? x.start : x.start + " 00:00") : "");
  return { names: uniqNames(S.flatMap(x => x.res)), at: d.filter(Boolean).sort()[0] || "",
    when: S.length > 1 ? S.map((x, i) => nameList(x.res) + " " + (d[i] ? (x.exp && x.phase > 1 ? "around " : "from ") + upDay(d[i]) : "later")).join(", ") : "" };
}
// what's expected of a new resonator until the build guide has them: key -> [what they do, who they're expected to play with].
// Written by hand from pre-release guides that agree with each other, and only used while they're still coming
const COMING = { lucielle: ["a healer who buffs the whole team", ["Aemeath", "Anna"]] };
// how much an upgrade for this role moves your damage: a main DPS fully, a sub-DPS about 3/4, a support about half
const ROLE_W = r => /sub/i.test(r) ? .75 : /support|heal/i.test(r) ? .5 : /dps/i.test(r) ? 1 : .8;
// worked out again only when what it reads changes (it checks every limited resonator you are missing for reruns)
let _paMemo = null;
function pullAdvice() {
  const key = JSON.stringify([ownedRes().size, collItems().map(x => x.name + ":" + x.count), Object.keys(BUILDS).map(k => k + ":" + (BUILDS[k].wpn || "")), plan.tides, plan.tidesW, inv.lt, srvNow().slice(0, 13), !!(G8() && G8().chars), DATA && DATA.official && arr(DATA.official.banners).length]);
  if (_paMemo && _paMemo.key === key) return _paMemo.v;
  const v = pullAdvice0(); _paMemo = { key, v }; return v;
}
function pullAdvice0() {
  const g = G8(); if (!g || !g.chars) return null;
  const own = ownedRes(), teams = allTeams(), fit = o => teams.map(t => fitTeam(t, o)), T0 = fit(own);
  const ready0 = uniqTeams(T0.filter(t => !t.miss.length).sort((a, b) => a.subs - b.subs)), readyK = new Set(ready0.map(lineupKey));
  const items = collItems(), copies = n => { const it = items.find(x => !x.weapon && nameKey(x.name) === nameKey(n)); return it ? it.count : 0; };
  const inTeams = k => carriesWith(ready0, k).length;   // how many main DPS's teams they're in
  const res = name => {
    const k = nameKey(name), tier = g8Tier(name), tv = TIER_V[tier] || .4, n = own.has(k) ? Math.max(1, copies(name)) : 0, why = [];
    let sc, doneC = [];
    if (!n) {
      const o2 = new Map(own); o2.set(k, { k, name, q: 5, count: 1 });
      const T1 = fit(o2), done = uniqTeams(T1.filter((t, i) => !t.miss.length && T0[i].miss.length).sort((a, b) => a.subs - b.subs), readyK), better = T1.filter((t, i) => !t.miss.length && !T0[i].miss.length && t.subs < T0[i].subs);
      doneC = uniqNames(done.flatMap(teamCarries)); const betterC = uniqNames(better.flatMap(teamCarries));
      if (done.length) why.push(`New teams for ${esc(nameList(doneC.map(c => nameKey(c) === k ? "themselves" : c)))}: ${done.slice(0, 2).map(t => esc(teamLabel(t))).join(", ")}${done.length > 2 ? "&hellip;" : ""}`);
      if (better.length) why.push(`Takes over from a stand-in in ${esc(nameList(betterC))}'s team${betterC.length === 1 ? "" : "s"}`);
      if (!done.length && !better.length) why.push("Not in any recommended team you're close to making");
      sc = tv * (0.45 + 0.3 * Math.min(doneC.length, 6) + 0.12 * Math.min(betterC.length, 6)) * (.75 + .25 * ROLE_W(g8Role(name)));
    } else {
      const S = n - 1, C = carriesWith(ready0, k), used = C.length, withC = nameList(C.map(c => nameKey(c) === k ? "their own" : c + "'s"));
      if (S >= 6) return { name, k, sc: 0, why: ["You have their whole Resonance Chain (S6): nothing more to get"], have: S };
      const node = chainNode(name, S), role = g8Role(name), rate = chainRate(name, S);
      let helped = used, w = ROLE_W(role), what = used ? `a boost in ${esc(withC)} team${used === 1 ? "" : "s"}` : "but they're in none of the teams you can make";
      if (node) {
        const [kind, el, pc] = chainKind(node[1]), mine = ready0.filter(t => t.mem.some(m => nameKey(m.c) === k));
        if (kind === "team-el") {
          const H = uniqNames(mine.flatMap(t => t.mem.filter(m => nameKey(m.c) !== k && elOf(m.c) === el && !/support|heal/i.test(m.r || g8Role(m.c))).map(m => m.c)));
          helped = H.length; w = 1;
          what = `the team gets ${pc ? "+" + pc + " " : ""}${el} DMG Bonus: ${H.length ? `it helps ${esc(nameList(H))}, the ${el} damage dealer${H.length === 1 ? "" : "s"} they play with` : `but none of the damage dealers they play with are ${el}`}`;
        } else if (kind === "team") { w = 1; what = used ? `a buff for the whole team, in ${esc(withC)} team${used === 1 ? "" : "s"}` : "a buff for the whole team, but they're in none of the teams you can make"; }
        else if (kind === "self") what = `more damage for them${role ? " (" + esc(role) + ")" : ""}${used ? `, in ${esc(withC)} team${used === 1 ? "" : "s"}` : ", but they're in none of the teams you can make"}`;
        else if (kind === "heal") { w = .3; what = "more healing: nice to have, but no more damage"; }
        else if (kind === "energy") { w = .4; what = "more energy: smoother rotations, but little more damage"; }
        else { w = .5; what = "a small extra, not much more damage"; }
      }
      if (rate) w = RATE_W[rate[0]] * (node && chainKind(node[1])[0] === "team-el" && !helped ? .3 : 1);
      // simulated damage, for a damage dealer whose node isn't a team buff: +22% counts like a 4-star node
      const gain = /support|heal/i.test(role) ? null : simGain(name, S, S + 1), teamNode = node && /^team/.test(chainKind(node[1])[0]);
      if (gain != null && !teamNode) w = Math.max(.1, Math.min(1.4, gain / .22));
      const nm = node ? `<span class="pn-node" data-tip="${esc("S" + (S + 1) + " " + node[0] + ": " + node[1])}">S${S + 1} ${esc(node[0])}</span>` : `Resonance Chain node ${S + 1}`;
      if (gain != null && !teamNode) why.push(`Another copy unlocks ${nm}: <span class="pn-node" data-tip="${esc(simTip(name, S, S + 1))}">${gainTxt(gain).replace(/^[+]/, "")} more damage</span> for them`);
      else { why.push(`Another copy unlocks ${nm}, ${what}`);
        if (gain != null) why.push(`<span class="pn-node" data-tip="${esc(simTip(name, S, S + 1))}">${gainTxt(gain).replace(/^[+]/, "")} more damage</span> for them`); }
      if (rate) why.push(`<span class="pn-node" data-tip="${esc(rate[2])}">S${S + 1} is rated ${"&#9733;".repeat(rate[0])}${"&#9734;".repeat(5 - rate[0])} ${esc(rate[1])}</span>`);
      sc = tv * (0.2 + 0.14 * Math.min(helped, 4)) * (S === 0 ? 1 : .8) * w;
      return Object.assign({ name, k, sc, why, have: S, rate, gain: teamNode ? null : gain }, tier ? { why: why.concat([`${tier} on the tier list${role ? DOT + esc(role) : ""}`]) } : {});
    }
    if (tier) why.push(`${tier} on the tier list${g8Role(name) ? DOT + esc(g8Role(name)) : ""}`);
    return { name, k, sc, why, have: n ? n - 1 : -1, doneC };
  };
  const ownedW = items.filter(x => x.weapon && x.count > 0).map(x => nameKey(x.name));
  // soon: a resonator you're told to pull but don't have yet, so their weapon counts too
  const wpn = (name, soon) => {
    const k = nameKey(name), why = [], hits = [];
    [...own.values(), ...(soon ? [{ k: soon.k, name: soon.name }] : [])].forEach(x => {
      const G = g8Build(x.name); if (!G) return;
      const rank = [ownWeapon(x.name), ...G.wpn].filter(Boolean).map(nameKey).filter((v, i, a) => a.indexOf(v) === i);
      const r = rank.indexOf(k); if (r < 0 || r > 3) return;
      if (ownedW.includes(k) && (nameKey((BUILDS[x.k] || {}).wpn || "") === k || wFree(k, x.name))) return;   // they have it already
      const ob = rank.findIndex(w => w !== k && (w === nameKey(ownWeapon(x.name)) || nameKey((BUILDS[x.k] || {}).wpn || "") === w ? ownedW.includes(w) : ownedW.includes(w) && wFree(w, x.name)));
      const busy = rank.slice(0, ob < 0 ? rank.length : ob).filter(w => w !== k && ownedW.includes(w) && !wFree(w, x.name)).map(w => [(weaponTable()[w] || {}).n || w, wUsers(w, x.name)[0]]);
      if (ob >= 0 && ob <= r) return;   // they already have one at least as good
      const role = g8Role(x.name);
      let v = (TIER_V[g8Tier(x.name)] || .4) * (ob < 0 ? 1 : Math.min(1, (ob - r) / 3)) * (r === 0 ? 1 : .75) * (1 + .1 * Math.min(inTeams(x.k), 3)) * ROLE_W(role);
      if (/support|heal/i.test(role) && ob >= 0 && ob <= 2) v = Math.min(v, .3);   // their top-3 weapon already does the job
      hits.push({ x, r, ob, role, busy, best: ob >= 0 ? rank[ob] : "", v });
    });
    hits.sort((a, b) => b.v - a.v);
    hits.slice(0, 2).forEach(h => { const bn = h.best ? (weaponTable()[h.best] || {}).n || h.best : "";
      why.push(`${h.r === 0 ? "The top pick" : "The #" + (h.r + 1) + " pick"} for ${esc(h.x.name)}${h.role ? " (" + esc(h.role) + ")" : ""}: ${bn ? `your best for them now is ${esc(bn)}, the #${h.ob + 1}` : "you own none of their recommended weapons"}${h.busy.length ? ` (${esc(h.busy[0][0])} is on ${esc(h.busy[0][1])})` : ""}`);
      if (/support|heal/i.test(h.role) && h.ob >= 0 && h.ob <= 2) why.push(`A support's weapon mostly adds a little to the team, and ${esc(bn)} already does the job`); });
    if (hits.length > 2) why.push(`Also good for ${hits.slice(2, 5).map(h => esc(h.x.name)).join(", ")}`);
    const have = ownedW.includes(k), on = have ? wUsers(k, "")[0] || "" : "";
    if (!hits.length && on) why.push(`${esc(on)} already has it: another copy only raises its Rank`);
    else {
      if (!hits.length) why.push("None of your resonators needs it: they already have a weapon at least as good, or don't use it");
      if (have) why.push("You already own it: another copy only raises its Rank");
    }
    return { name, k, sigOf: (((DATA && DATA.wstats) || {})[name] || {}).r || "", haveW: have, on, first: soon && hits.length && hits[0].x.k === soon.k ? soon.name : "", sc: hits.reduce((a, h, i) => a + h.v * (i ? .35 : 1), 0) * (have ? .3 : 1), why, who: uniqNames(hits.map(h => h.x.name)) };
  };
  const live = t => uniqNames(liveBanners(t).flatMap(b => arr(b.five)));
  const now = srvNow().slice(0, 16), up = arr(DATA && DATA.official && DATA.official.banners).filter(b => String(b.start).slice(0, 16) > now && b.item === "resonator" && b.kind === "featured");
  const out = [], p1 = pools.find(p => p.type === FEATURED_RES);
  const upW = arr(DATA && DATA.official && DATA.official.banners).filter(b => String(b.start).slice(0, 16) > now && b.item === "weapon" && b.kind === "featured");
  const soonAll = [...uniqNames(up.flatMap(b => arr(b.five))).map(res), ...uniqNames(upW.flatMap(b => arr(b.five))).map(n => wpn(n))].sort((a, b) => b.sc - a.sc);
  const day = at => at ? " (from " + fmtSrv(at).replace(/, .*/, "") + ")" : "";
  const saveFor = x => { const soon = soonAll[0];
    if (soon && soon.sc > x.sc * 1.3 && soon.sc > .3) { const b = [...up, ...upW].find(y => arr(y.five).includes(soon.name)); x.save = { text: `${esc(soon.name)}${day(b && b.start)}: they'd do more for your teams`, names: [soon.name], at: b && b.start, sub: "they'd do more for your teams" }; } };
  // what's worth more than a weak pull now: the next new resonator, or a rerun of a limited one you're missing
  const LIMITED = Object.keys(KITS).filter(n => !STANDARD_5.includes(n) && !/^Rover/.test(n) && !own.has(nameKey(n)) && g8Char(n));
  const rerun = LIMITED.map(res).filter(r => r.doneC.length).sort((a, b) => b.sc - a.sc)[0];
  const saveText = W => { const nn = nextNewRes(), parts = [];
    if (nn) parts.push(`the new ${esc(nameList(nn.names))}${day(nn.at)}${W ? ", and their signature weapon" : ""}`);
    if (!W && rerun) parts.push(`a rerun of ${esc(rerun.name)}, who'd make new teams for ${esc(nameList(rerun.doneC.map(c => nameKey(c) === rerun.k ? "themselves" : c)))}`);
    return parts.length ? parts.join(", or ") : "a banner that does more for your teams"; };
  const rerunWhy = r => "new teams for " + nameList(r.doneC.map(c => nameKey(c) === r.k ? "themselves" : c));
  const saveInfo = W => { const nn = nextNewRes(), o = { text: saveText(W), W };
    if (nn) Object.assign(o, { names: nn.names, at: nn.at, split: nn.when, isNew: 1, rerun: !W && rerun ? { name: rerun.name, why: rerunWhy(rerun) } : null });
    else if (!W && rerun) Object.assign(o, { names: [rerun.name], sub: "when they're back: " + rerunWhy(rerun) });
    return o; };
  const nx = nextNewRes(), nxIn = nx && nx.at ? (Date.parse(nx.at.slice(0, 10)) - Date.parse(srvNow().slice(0, 10))) / 864e5 : NaN;
  const fresh = nxIn >= 0 && nxIn <= 42 && !nx.names.some(n => own.has(nameKey(n))) ? nx : null;
  const R = live(FEATURED_RES).map(res).sort((a, b) => b.sc - a.sc);
  if (R.length) {
    const best = R[0];
    if (p1 && p1.guaranteed) best.why.unshift(`Your next 5${STAR} on this banner is guaranteed to be the featured one`);
    saveFor(best);
    // someone new within six weeks beats another copy of someone you have, unless that copy is a great pull
    if (!best.save && fresh && best.have >= 0 && best.sc < .85) {
      const c = COMING[nameKey(fresh.names[0])], w = c ? c[1].filter(n => own.has(nameKey(n))) : [];
      best.save = Object.assign(saveInfo(false), { rerun: null, pros: [`Someone new does more for you than another copy of ${esc(best.name)}`,
        c ? `<span class="pn-node" data-tip="From guides written before their release: it can still change.">Expected</span> to be ${c[0]}${w.length ? `, in a team with ${esc(nameList(w))}` : ""}` : ""].filter(Boolean) });
    }
    // a copy whose next node the guide rates 2 stars or less, or anything that does little for you: save instead
    const lowGain = best.have >= 0 && best.gain != null && best.gain < .1, lowRate = best.have >= 0 && best.rate && best.rate[0] <= 2 && best.gain == null;
    if (!best.save && (lowGain || lowRate || best.sc < .45))
      best.save = Object.assign(saveInfo(false), { why: lowGain ? `S${best.have + 1} only does ${gainTxt(best.gain).replace(/^[+]/, "")} more damage` : lowRate ? `S${best.have + 1} is only rated ${best.rate[0]}/5` : "" });
    out.push(Object.assign(best, { ban: "Featured Resonator Convene", tide: "Radiant Tides", also: R.slice(1) }));
  }
  // both banners cost the same Astrites, so the two cards follow one plan. Someone worth pulling now: the weapon card is about
  // their weapon, never about saving for somebody else. Nobody: both save for the same resonator
  const best = R[0], go = best && !best.save ? best : null, sig = go ? nameKey(ownWeapon(go.name) || "") : "";
  const Wl = live(2).map(n => wpn(n, go && go.have < 0 ? go : null)).sort((a, b) => b.sc - a.sc || (b.k === sig) - (a.k === sig));
  if (Wl.length) {
    const w = Wl[0], ft = Math.max(0, Math.floor(num(plan.tidesW) || 0));
    if (go) {
      if (w.sc < .45) w.why = [...w.why.slice(0, 2), `Your Astrites do more on ${esc(go.name)}${ft ? `. Keep your ${fmt(ft)} Forging Tide${ft === 1 ? "" : "s"} for a weapon you need` : ""}`];
      else if (w.first) { w.pick = ["After " + w.first, "v3"]; w.why.unshift(`Get ${esc(w.first)} first: it's for them`); }
    } else {
      saveFor(w);
      if (!w.save && w.sc < (fresh ? .85 : .45)) { const sv = best && best.save;
        w.save = sv && !sv.isNew && sv.names && KITS[sv.names[0]] ? { text: esc(sv.names[0]) + "'s signature weapon", names: sv.names, at: sv.at, W: true } : saveInfo(true); }
      if (best && !w.save) {   // the weapon is the one worth it: that's where the Astrites go
        const low = best.save.why; best.save = null; best.pick = [!low && best.sc >= .2 ? "Second choice" : "Skip", "v4"];
        best.why = [low, `Your Astrites do more on ${esc(w.name)}`, ...best.why].filter(Boolean);
      }
    }
    out.push(Object.assign(w, { ban: "Featured Weapon Convene", tide: "Forging Tides", W: true, also: Wl.slice(1) }));
  }
  // one Astrite budget: the featured banners compete, so only the one that does more for you says pull
  const fe = out.filter(x => !x.std && !x.save && !x.pick).sort((a, b) => b.sc - a.sc);
  if (fe.length === 2 && PULL_V(fe[1].sc)[1] <= "v2") { fe[1].pick = ["Second choice", "v4"]; fe[1].why.unshift(`${esc(fe[0].name)} does more for you with the same Astrites`); }
  // Forging Tides are as hard to get as Astrites: when this weapon isn't worth it, keep them for one that is
  const fw = out.find(x => x.ban === "Featured Weapon Convene"), ftN = Math.max(0, Math.floor(num(plan.tidesW) || 0));
  if (fw && ftN && !fw.save && fw.pick && !fw.first)
    fw.why.push(`Keep your ${fmt(ftN)} Forging Tide${ftN === 1 ? "" : "s"} for a weapon that matters more, like the signature weapon of the next resonator you pull`);
  // standard: you can't aim, so it's worth what its 5-stars are worth to you on average
  const SR = STANDARD_5.map(res).sort((a, b) => b.sc - a.sc);
  if (SR.length) out.push(Object.assign({}, SR[0], { ban: "Standard Resonator Convene", tide: "Lustrous Tides", sc: SR.reduce((a, r) => a + r.sc, 0) / SR.length, std: true, also: SR.slice(1) }));
  const SW = STD_W().map(n => wpn(n)).sort((a, b) => b.sc - a.sc);
  if (SW.length) out.push(Object.assign({}, SW[0], { ban: "Standard Weapon Convene", tide: "Lustrous Tides", W: true, sc: SW.reduce((a, r) => a + r.sc, 0) / SW.length, std: true, n: SW.length, also: SW.slice(1) }));
  // Lustrous Tides only go to the standard banners: the one worth more to you gets them
  const st = out.filter(x => x.std).sort((a, b) => b.sc - a.sc);
  st.forEach((x, i) => { x.pick = i === 0 ? ["Your goal", "v1"] : ["Second choice", "v4"]; });
  if (SR.length) out.find(x => x.ban === "Standard Resonator Convene").n = SR.length;
  return out;
}
// the standard banners can't be aimed: how glad you'd be to get each 5-star there
const STD_V = sc => sc >= .45 ? ["Great to get", "v1"] : sc >= .2 ? ["Useful", "v2"] : sc > .05 ? ["A little", "v3"] : ["Not needed", "v4"];
const PULL_V = sc => sc >= .85 ? ["Great pull", "v1"] : sc >= .45 ? ["Good pull", "v2"] : sc >= .2 ? ["Optional", "v3"] : ["Skip", "v4"];
function homePull() {
  let A = null; try { A = pullAdvice(); } catch (e) { }
  const help = "Where your pulls do the most for your account right now, banner by banner. A resonator scores for the main DPS whose teams it completes or improves (taking over from a stand-in; variations of one main DPS's team count once), its place on the tier list, and, if you have them, what their next Resonance Chain node does (hover its name): a buff for one element only counts in your teams with a damage dealer of that element, and healing or energy counts for little. A weapon scores when it's a top pick in the build guide of a resonator you own whose best weapon you have is lower down.\n\nWeapons and copies count most for a main DPS, about 3/4 for a sub-DPS and about half for a support, whose top-3 weapon usually already does the job. The featured resonator and weapon banners are paid for with the same Astrites, so both cards follow one plan: only the one that does more for you says pull, and they only say Save when neither is worth it. Forging Tides are treated the same way: when a weapon isn't worth it, keep them for one that is.\n\nAnother copy of a damage dealer is judged by how much more damage it does in a simulation of their rotation on one target (version 3.8 numbers, fixed). Other copies go by the build guide's rating of the node (hover it for why). When what's on isn't worth it (under +10% damage, a node rated 2 stars or less, or little use to your teams), or someone new comes within six weeks and what's on is only another copy, it says Save, and what for: the next new resonator, or a rerun of a limited one you're missing that would make new teams.";
  const head = `<div class="panel-head"><h2 class="hq">What to pull next${qi(help)}</h2><a class="lnk" href="#planner">Planner &rsaquo;</a></div>`;
  if (!A) return head + `<p class="note" style="margin:0">Build guides haven't been loaded yet. Run the tracker once while online to fetch them.</p>`;
  if (!A.length) return head + `<p class="note" style="margin:0">No banner info yet: it shows up once the tracker has run while online.</p>`;
  const pic = n => { const s = ICONS[n] || resPic(n); return s ? `<img src="${esc(s)}" alt="">` : ""; };
  const upPic = n => { const s = soonPic(n); return s ? `<img src="${esc(s)}" alt="">` : ""; };
  const alsoSub = (x, a) => x.W ? (a.who && a.who.length ? "for " + nameList(a.who) : a.haveW ? "you have it" + (a.on ? ", on " + a.on : "") : "none of yours need it") : a.have >= 6 ? "you have S6" : a.have >= 0 ? "you have S" + a.have : "not yours yet";
  const alsoRow = x => (x.also || []).length ? `<div class="pn-also"><div class="pn-also-h">${x.std ? "Also in it" : "Also on now"}</div>${x.also.slice(0, 4).map(a => { const [v, c] = x.std ? STD_V(a.sc) : PULL_V(a.sc);
    return `<div class="pn-ar"><span class="pn-pic xs${x.W ? " w" : ""}">${pic(a.name)}</span><span class="pn-an"><b>${esc(a.name)}</b><small>${esc(alsoSub(x, a))}</small></span><span class="pn-v sm ${c}" data-tip="${esc(a.why.map(w => w.replace(/<[^>]+>/g, "")).join("\n").replace(/&#39;/g, "'").replace(/&amp;/g, "&"))}">${v}</span></div>`; }).join("")}</div>` : "";
  // the top of a card: who it's about, big, with the banner and the verdict over them
  const hero = (x, names, W, txt, c, v) => `<div class="pn-hero" style="--ec:${!W && EL_COLOR[elOf(names[0]) || upInfo({}, names[0]).el] || "var(--five)"}">${artStrip(names, W)}
        <div class="pn-ban"><span>${x.ban}</span><small>${x.tide}</small></div>
        <div class="pn-hb"><span class="pn-nm">${txt}</span><span class="pn-v ${c}">${v}</span></div></div>`;
  // the weapons of who to save for, when their pictures are out
  const saveW = names => { const L = upcomingItems().filter(u => u.res.some(n => has1(names, n))).flatMap(u => u.wpn).filter(w => ART[w] || soonPic(w)); return L.length ? uniqNames(L) : null; };
  const has1 = (L, n) => L.some(x => nameKey(x) === nameKey(n));
  // a Save: who to save for first, then what's on now and why it isn't worth it
  const saveCard = x => { const sv = x.save, tN = Math.max(0, Math.floor(num(x.W ? plan.tidesW : plan.tides) || 0)), one = sv.names.length === 1;
    const when = sv.at ? "from " + fmtSrv(sv.at).replace(/, .*/, "") : "";
    const sub = sv.W ? `${one ? "their signature weapon" : "their signature weapons"}${sv.split ? ": " + esc(sv.split) : when ? ", " + when : ""}` : sv.isNew ? sv.split ? esc(sv.split) : `new${when ? ", " + when : ""}` : esc(sv.sub || "") + (when ? DOT + when : "");
    const sW = x.W ? saveW(sv.names) : null;
    return `<div class="pn-card save">
      ${hero(x, (sW || sv.names).slice(0, 3), !!sW, `<small class="pn-pre">Save for</small><b>${esc(nameList(sv.names))}</b><small>${sub}</small>`, "v3", "Save")}
      ${sv.pros ? `<ul class="pn-why">${sv.pros.map(w => `<li>${w}</li>`).join("")}</ul>` : ""}
      ${sv.rerun ? `<div class="pn-or"><span class="pn-pic xs">${upPic(sv.rerun.name)}</span><span>Or a rerun of <b>${esc(sv.rerun.name)}</b>: ${esc(sv.rerun.why)}</span></div>` : ""}
      ${tN ? `<div class="pn-keep">Keep your ${fmt(tN)} ${x.W ? "Forging" : "Radiant"} Tide${tN === 1 ? "" : "s"} for ${one && x.W ? "it" : "them"} too</div>` : ""}
      <div class="pn-now"><div class="pn-now-h"><span class="pn-pic xs${x.W ? " w" : ""}">${pic(x.name)}</span><span><b>${esc(x.name)}</b> is on now${x.W ? "" : x.have >= 0 ? DOT + "you have S" + x.have : ""}</span></div>
        <ul class="pn-why">${[sv.why, ...x.why].filter(Boolean).slice(0, 3).map(w => `<li>${w}</li>`).join("")}</ul></div>
      ${alsoRow(x)}</div>`; };
  const card = x => { if (x.save && x.save.names && x.save.names.length) return saveCard(x);
    const name = x.name;
    const [v, c] = x.save ? ["Save", "v3"] : x.pick || PULL_V(x.sc);
    return `<div class="pn-card">
      ${hero(x, [name], x.W, `<b>${esc(name)}</b><small>${x.std ? `the best of its ${x.n} for you` : x.W ? x.sigOf ? esc(x.sigOf) + "'s signature weapon" : "5" + STAR + " weapon" : x.have >= 0 ? "you have S" + x.have : "you don't have them yet"}</small>`, c, v)}
      <ul class="pn-why">${x.save ? `<li><b>Save for ${x.save.text}</b>${x.save.why ? ": " + x.save.why : ""}${x.W && num(plan.tidesW) > 0 ? `. That goes for your ${fmt(Math.floor(num(plan.tidesW)))} Forging Tides too` : !x.W && num(plan.tides) > 0 ? `. That goes for your ${fmt(Math.floor(num(plan.tides)))} Radiant Tides too` : ""}</li>` : ""}${x.why.slice(0, 3).map(w => `<li>${w}</li>`).join("")}</ul>
      ${alsoRow(x)}</div>`; };
  const FE = A.filter(x => !x.std), ST = A.filter(x => x.std), lt = Math.max(0, Math.floor(num(inv.lt) || 0));
  const stHelp = "Nobody spends Astrites on the standard banners: they run on Lustrous Tides, which come from the store each version, events and Coral. They work on both standard banners, so this is where yours should go.\n\nThe standard banners can't be aimed, so each card shows the 5-star there you'd be happiest to get, and the two are compared by the average over all their 5-stars: the one worth more to you is your goal.";
  return head + `<div class="pn-secs">` + (FE.length ? `<div class="pn-sec"><h3 class="pn-h">Featured banners<small>Astrites, Radiant and Forging Tides</small></h3><div class="pn-grid">${FE.map(card).join("")}</div></div>` : "")
    + (ST.length ? `<div class="pn-sec"><h3 class="pn-h hq">Standard banners${qi(stHelp)}<small>${lt ? `your ${fmt(lt)} Lustrous Tide${lt === 1 ? "" : "s"}` : "Lustrous Tides only"}</small></h3><div class="pn-grid">${ST.map(card).join("")}</div></div>` : "") + `</div>`;
}
// "12h", "1d 4h", "under an hour"
const hmLeft = ms => { const h = Math.floor(ms / 36e5); return h >= 24 ? Math.floor(h / 24) + "d " + (h % 24) + "h" : h ? h + "h" : "under an hour"; };
function homeTodo(C, F) {
  const T = [], add = (w, ic, t, s, href) => T.push({ w, ic, t, s, href });
  const icon = k => `<span class="td-ic">${hmSvg(HM_P[k])}</span>`;
  const face = n => `<span class="td-ic pic">${resPic(n) ? `<img src="${esc(resPic(n))}" alt="">` : ""}</span>`;
  if (DATA && !pools.length) add(120, icon("pulls"), "Get your pulls", "Open Convene, then History in game, and run the tracker", "#tracker");
  const codes = rcList().filter(x => !rcUsed.has(x.c));
  if (codes.length) {
    const a = codes.reduce((s, x) => s + x.ast, 0);
    add(100, icon("code"), codes.length === 1 ? "Redeem a code" : "Redeem " + codes.length + " codes", codes.slice(0, 3).map(x => esc(x.c)).join(", ") + (a ? DOT + "+" + fmt(a) + " Astrites" : ""), "#planner/codes");
  }
  if (plan.subEnd && !plan.renew && C.subLeft > 0 && C.subLeft <= 3) add(90, ((DATA && DATA.items) || {}).sub ? `<span class="td-ic it-pic"><img src="${esc(DATA.items.sub)}" alt=""></span>` : icon("moon"), "Your Lunite Subscription runs out", C.subLeft + " day" + (C.subLeft === 1 ? "" : "s") + " left", "#collection/inv");
  const ob = plan.b === 2 ? 2 : 1, osc = invOsc() || 0, left = Math.max(0, 7 - (plan.oscB[ob] || 0)), k = Math.min(left, Math.floor(osc / 70));
  if (k > 0) add(80, icon("coral"), `Buy ${k} ${ob === 2 ? "Forging" : "Radiant"} Tide${k === 1 ? "" : "s"} with Oscillated Coral`, `You have ${fmt(osc)}${DOT}${left} left in the shop this version`, "#collection/inv");
  const now = Date.now();
  egList(now).forEach((g, i) => {
    if (!g.at || g.verb === "Opens") return;
    const ms = g.at - now; if (ms <= 0 || ms > 2 * 864e5) return;
    add(95 - i, `<span class="td-ic">${hmSvg(EG_ICO[i])}</span>`, `${esc(g.n)} ${g.verb === "Ends" ? "ends" : "resets"} in ${hmLeft(ms)}`, `${esc(g.sub)}${DOT}clear it before then for this cycle's rewards`, i === 2 ? "#matrix" : "#teams");
  });
  const dup = BAG.map((q, n) => n).filter(n => bagDups(n).length);
  if (dup.length) {
    const n = dup[0], D = bagDups(n)[0], k = new Set(dup.map(j => echoSig(BAG[j]))).size;
    add(75, icon("bag"), k === 1 ? "Check a possible duplicate in your Bag" : `Check ${k} possible duplicates in your Bag`,
      `${esc(BAG[n].echo)} (echo ${n + 1}) is the same as ${D.bag != null ? "echo " + (D.bag + 1) + " in your Bag" : "the one " + esc(D.who) + " is wearing"}`, "#echoes/bag/" + n);
  }
  const EH = homeEchoes(), usedB = new Set(), usedK = new Set();
  EH.moves.filter(m => { const k = m.s[0].X.key; if (usedB.has(m.bag) || usedK.has(k)) return false; usedB.add(m.bag); usedK.add(k); return true; }).slice(0, 2).forEach((m, j) => {
    const x = m.s[0], give = x.give && x.give.echo ? esc(x.give.echo) : "";
    add(66 - j, face(x.X.I.name), `Equip ${esc(x.get.echo || "an echo")} from your Bag on ${esc(x.X.I.name)}`,
      `${x.g0 ? x.g0[0] : "Empty slot"} to ${x.g1 ? x.g1[0] : "graded"}${give ? DOT + "in place of " + give : ""}`, "#echoes/find/" + encodeURIComponent(sfMoveId(m)));
  });
  const DIS = bagInfo().dis;
  if (DIS.size) add(45, icon("bag"), DIS.size === 1 ? "Discard an echo from your Bag" : `Discard ${DIS.size} echoes from your Bag`, `Not an upgrade for anyone${DOT}use ${DIS.size === 1 ? "it" : "them"} as EXP material for other echoes`, "#echoes/bag/" + Math.min(...DIS.keys()));
  const undone = BAG.map((q, n) => n).filter(n => { const q = BAG[n]; return !(q.echo && q.set && q.subs.slice(0, subCap(q)).every(x => x.k && x.v !== "" && x.v != null)); });
  if (undone.length) add(50, icon("bag"), undone.length === 1 ? "Finish an echo in your Bag" : `Finish ${undone.length} echoes in your Bag`, "Still missing their echo, set or substats", "#echoes/bag/" + undone[0]);
  const nInv = pullsSince(inv.at);
  if (nInv >= 10) add(70, icon("pulls"), "Update your Inventory", `${nInv} pulls since you last updated your Astrites and Tides`, "#collection/inv");
  if (F.length && !F[0].Q) {
    const f = F[0], why = [f.tier ? f.tier + " on the tier list" : "", f.limited ? "limited 5" + STAR : "", f.others.length ? "with " + esc(nameList(f.others)) : ""].filter(Boolean).join(DOT);
    add(70, face(f.name), "Build next: " + esc(f.name), "Fill in their build card for tips" + (why ? DOT + why : ""), "#build/" + esc(f.x.k));
  }
  let n = 0;
  F.filter(f => f.Q).slice(0, 6).forEach((f, i) => {   // the built ones the Teams page ranks highest
    if (n >= 5) return;
    const Q = f.Q, b = BUILDS[f.x.k] || {}, nm = esc(f.name), fixes = [];
    if (Q.wBest) fixes.push([`Equip ${esc(Q.wBest.n)} on ${nm}`, `You own it${DOT}${wSwitchWhy(Q)}`]);
    if (Q.filled < 5) fixes.push([`Fill ${nm}'s empty echo slots`, `${5 - Q.filled} of 5 empty`]);
    else if (Q.worst && Q.worst.score < gradeCut("Good") - 1e-9) fixes.push([`Replace ${nm}'s weakest echo`, `${esc(Q.worst.e.echo || "Slot " + (Q.worst.i + 1))} is graded ${gradeOf(Q.worst.score)[0]}`]);
    const lk = (b.locked || []).length;
    if (lk) fixes.push([`Unlock ${lk} skill tree node${lk === 1 ? "" : "s"} on ${nm}`, "Stats they're still missing"]);
    if (Q.skill < 9) fixes.push([`Level up ${nm}'s skills`, `Average Lv ${Q.skill.toFixed(1)} of 10`]);
    fixes.slice(0, 2).forEach(([t, s]) => { if (n < 5) { add(60 - i, face(f.name), t, s, "#build/" + esc(f.x.k)); n++; } });
  });
  T.sort((a, b) => b.w - a.w);
  const show = home.allTodo ? T : T.slice(0, 6);
  const help = "Things worth doing now, most useful first. Each one clears by itself once it's done: mark codes as used, update your Oscillated Coral in the Planner, or change the build card."
    + "\n\nBuild tips cover the resonators the Teams page says to focus on: an echo below Good is worth replacing. Bag tips show an echo in your Bag that would do better on a build (the Swap Finder has them all), Bag echoes still to fill in or added twice, and ones with nowhere to go (EXP material in the game). Endgame modes show up two days before they reset.";
  return `<div class="panel-head"><h2 class="hq">To do${qi(help)}</h2>${T.length > 6 ? `<button class="btn-sm" type="button" data-hm-all>${home.allTodo ? "Show fewer" : "Show all " + T.length}</button>` : ""}</div>
    ${T.length ? `<div class="td-list">${show.map(x => `<a class="td" href="${x.href}">${x.ic}<span class="td-b"><span class="td-t">${x.t}</span><span class="td-s">${x.s}</span></span><span class="td-go">${hmSvg(HM_P.go, 16)}</span></a>`).join("")}</div>`
      : `<div class="td-done">${TICK_SVG}All caught up</div>`}`;
}
function homeAcct(F) {
  const all = pools.reduce((a, p) => a + p.total, 0);
  const fives = pk(pools.filter(p => !PITY_CAP[p.type]).flatMap(p => p.fives));   // beginner banners have their own pity
  const avg = fives.length ? fives.reduce((a, f) => a + f.pity, 0) / fives.length : null, diff = avg == null ? 0 : AVG5 - avg;
  const luck = avg == null ? "No 5" + STAR + " yet" : diff >= .5 ? diff.toFixed(1) + " pulls luckier than average" : diff <= -.5 ? (-diff).toFixed(1) + " pulls unluckier than average" : "Right on average";
  const lc = avg == null ? "" : diff >= .5 ? "t-good" : diff <= -.5 ? "t-bad" : "";
  const f1 = pools.find(p => p.type === FEATURED_RES), n50 = f1 ? f1.won + f1.lost : 0;
  const items = collItems(), res = items.filter(x => !x.weapon && x.count > 0).length, resAll = items.filter(x => !x.weapon).length;
  const built = F.filter(f => f.Q).length;
  const last = allRows.filter(r => r.q === 5).slice(0, 12);
  const EA = homeEchoes().all, gT = {}; EA.forEach(x => { if (x.g) gT[x.g[0]] = (gT[x.g[0]] || 0) + 1; });
  const eTop = ECHO_GRADES.filter(t => gT[t[1]]).slice(0, 3).map(t => `<b class="hm-g${t[1] === "Divine" ? " dv" : ""}" style="--g:${t[2]}">${gT[t[1]]} ${t[1]}</b>`).join(DOT);
  return `<div class="panel-head"><h2>Your account</h2><a class="lnk" href="#tracker">Pull Tracker &rsaquo;</a></div>
    <div class="tiles hm-tiles">
      <div class="tile"><span class="l">Total pulls</span><span class="v">${fmt(all)}</span><span class="s">${fmt(allAst())} Astrites</span></div>
      <div class="tile"><span class="l hq">5${STAR} average pity${qi("Across every banner except the beginner ones. With the community-estimated odds, a 5-star takes about " + AVG5.toFixed(1) + " pulls on average.")}</span><span class="v">${avg == null ? "-" : avg.toFixed(1)}</span><span class="s ${lc}">${luck}</span></div>
      <div class="tile"><span class="l">50/50s won</span><span class="v">${n50 ? Math.round(f1.won / n50 * 100) + "%" : "-"}</span><span class="s">${n50 ? f1.won + " won" + DOT + f1.lost + " lost" : "None yet"}</span></div>
      <div class="tile"><span class="l">Resonators owned</span><span class="v">${res} of ${resAll}</span><span class="s">${built} with a build card</span></div>
      <a class="tile hm-tl" href="#echoes/rare" title="Open Best Echoes"><span class="l">Echoes on your builds</span><span class="v">${fmt(EA.length)}</span><span class="s">${eTop || "None with substats yet"}</span></a>
    </div>
    ${last.length ? `<h3 class="hm-sec">Latest 5${STAR}s</h3><div class="hm-last">${last.map(r => `<div class="hm-l">${avatar(r.n, 5, { pity: r.pity, spark: r.status === "won",
      title: `${r.n}\n${r.t}\n${pityLbl(r)}${r.status === "lost" ? DOT + "lost 50/50" : r.status === "won" ? DOT + "won 50/50" : r.status === "guar" ? DOT + "guaranteed" : ""}` })}<span>${esc(fmtDay(r.t))}</span></div>`).join("")}</div>` : ""}`;
}
// first visit: how to get going; steps tick themselves off, and the card can be hidden
function homeWelcome() {
  if (store.get("wuwa._welcome")) return "";
  const me = profCur(), TS = window.THEME_SW, th = document.documentElement.dataset.theme || "discord";
  const step = (done, n, t, tip, body) => `<div class="hm-step${done ? " done" : ""}"><span class="hm-n">${done ? TICK_SVG : n}</span><b class="hq">${t}${tip ? qi(tip) : ""}</b>${body}</div>`;
  const diskOk = typeof disk !== "undefined" && disk.state === "ok";
  return `<div class="hm-wel" id="hmWel">
    <button class="modal-x hm-x" type="button" data-hm-hide aria-label="Hide" title="Hide">&times;</button>
    <h2>Welcome to WuWa Companion</h2>
    <div class="hm-steps">
      ${step(pools.length > 0, 1, "Get your pulls", "In the game, open Convene, then History, and leave it open. Then double-click run-wuwa.bat in the app folder: it finds the history link in the game's files and fetches every banner. Run it again whenever you want your newest pulls.\n\nThe game only keeps about 6 months of history, but everything fetched once stays saved here.\n\nUsed wuwatracker before? Put its exported file (the one ending in wuwatracker-pulls.json) next to run-wuwa.bat and your older pulls are added on the next run.",
        `<p>Open Convene &rsaquo; History in game, then run <code>run-wuwa.bat</code>.</p><span class="hm-imp"><button class="btn-sm" type="button" data-imp>Import pull history</button>${qi(IMP_TIP)}</span>`)}
      ${step(!!(me.name || me.uid), 2, "Your profile", "Sharing this PC? Each player gets a profile with their own pulls, builds and settings. The UID is at the bottom of the screen in game.",
        `<p>Give it a name and your UID.</p><button class="btn-sm" type="button" data-pf-open>Profiles</button>`)}
      ${step(diskOk, 3, "Save to this PC", "Your builds, Collection edits and settings are also written to saved.js in the wuwa-data folder, so clearing the browser's data loses nothing. Works in any browser.\n\nIt starts on its own when you open the app with run-wuwa.bat. Opened the page another way? Click Save to PC: your browser asks whether to open WuWa Companion the first time.",
        diskOk ? `<p>Saving to the wuwa-data folder.</p>` : `<p>Starts on its own with run-wuwa.bat.</p><button class="btn-sm" type="button" data-hm-disk>Save to PC</button>`)}
      ${step(!!store.get("wuwa.theme"), 4, "Pick a theme", "", TS ? `<div class="hm-sws">${TS.T.map(t => `<button type="button" class="hm-sw${t[0] === th ? " on" : ""}" data-theme="${esc(t[0])}" title="${esc(t[1])}" aria-label="${esc(t[1])}"><img src="${TS.swatch(t[0])}" alt=""></button>`).join("")}</div>` : "")}
      ${step(false, 5, "From another PC?", "A backup is one file with every profile's builds, Collection edits, plans, Inventory and settings. Make it on the PC you used before: open your profile menu (top right), then Settings, then Download backup. Copy that file over, then restore it here. Your pulls don't need it: they come from the game.",
        `<p>On your old PC: your profile menu &rsaquo; <b>Settings</b> &rsaquo; <b>Download backup</b>. Then restore that file here.</p><button class="btn-sm" type="button" data-bk-in>Restore a backup</button>`)}
    </div></div>`;
}
function homeWelcomeSync() {
  const el = $("hmWelcome"); if (!el) return;
  const w = homeWelcome();
  if (homeWelcomeSync.last !== w) { homeWelcomeSync.last = w; el.innerHTML = w; }
}
// an update started from the page: kept in sessionStorage, so it survives the reloads while the new version installs
const upd = { on: false, msg: "", slow: false, from: "" };
(() => { const v = sessionStorage.getItem("wuwa.upd"); if (v) { const [from, at] = v.split("|"); if (Date.now() - +at < 10 * 6e4) Object.assign(upd, { on: true, from }); else sessionStorage.removeItem("wuwa.upd"); } })();
function updStart() {
  Object.assign(upd, { on: true, msg: "", slow: false, from: DATA.app.version });
  sessionStorage.setItem("wuwa.upd", upd.from + "|" + Date.now());
  clearTimeout(upd.t); upd.t = setTimeout(() => { if (upd.on && !upd.msg) { upd.slow = true; renderHomeUpd(); } }, 20000);
  renderHomeUpd();
}
function updEnd(msg) { Object.assign(upd, { on: false, msg: "", slow: false }); sessionStorage.removeItem("wuwa.upd"); if (msg) undoBar(msg, null); renderHomeUpd(); }
function renderHomeUpd() { if ($("hmUpd")) $("hmUpd").innerHTML = homeUpdate(); }
function homeUpdate() {
  const u = appUpdate(); if (!u) return "";
  return `<div class="hm-upd">${hmSvg(HM_P.dl, 22)}<div class="hm-ut"><b>Version ${esc(String(u.tag).replace(/^v/i, ""))} is out</b><span>You have ${esc(DATA.app.version)}${u.published ? DOT + "released " + esc(fmtDay(u.published)) : ""}</span></div>
    ${u.url ? `<a class="btn-sm" href="${esc(u.url)}" target="_blank" rel="noopener">What's new</a>` : ""}
    ${upd.on ? `<span class="hm-uping"><span class="spin"></span>${esc(upd.msg || "Starting the update\u2026")}</span>`
      : `<a class="hm-upbtn" href="wuwacompanion://update" data-hm-update>Update now</a>`}
    ${qi(upd.slow ? "Nothing happening? Your browser may have blocked it. Close this page, then double-click update-wuwa.bat in the app folder: it does the same."
      : "Downloads the new version and installs it, then this page reloads by itself. Everything in wuwa-data (your pulls, builds and settings) stays as it is.\n\nThe first time, your browser asks whether to open WuWa Companion: allow it (and tick \"Always allow\" so it doesn't ask again).\n\nIf the button doesn't work, close this page and double-click update-wuwa.bat in the app folder.")}
    ${upd.slow ? `<span class="hm-upslow">Nothing happening? Close this page and run update-wuwa.bat.</span>` : ""}</div>`;
}
// bits outside the Home page: the dot on its tab when an update is out, the version in the footer
function homeChrome() {
  const a = document.querySelector('.nav a[data-view="home"]');
  if (a) a.classList.toggle("upd", !!appUpdate());
  if ($("appVer")) $("appVer").textContent = DATA && DATA.app && DATA.app.version ? " \u00b7 WuWa Companion " + DATA.app.version : "";
}
// ---- the page background, on every page: the resonator whose build is open, else the one on the banner now (or yours)
// picked in Settings, kept as "look|whose": blur, glow or solid, and ban (the banner on now) or me
const BG_K = [["solid", "Solid"], ["blur", "Blurred art"], ["glow", "Colour glow"]];
const BG_TIP = "Banner on now: the featured resonator, so it changes by itself with every banner.\n\nYour resonator: the one in your profile picture, or your best build if you haven't picked one.\n\nA build page always uses its own resonator.";
const hbg = (() => { const [k, w] = String(store.get("wuwa.bg") || "").split("|"); return { k: BG_K.some(x => x[0] === k) ? k : "blur", w: w === "me" ? "me" : "ban", key: "" }; })();
const bgVal = () => hbg.k + "|" + hbg.w;
function pageBgWho(any) {   // any: not the build page's own (for the pictures in Settings)
  const ok = n => n && artsOf(n).sp;
  if (!any && state.view === "build" && bld.b) { try { return buildInfo().name; } catch (e) { } }
  if (hbg.w === "me") {
    const a = ol.me && ol.me.avatar; if (ok(a)) return a;
    try { const b = buildScores().filter(x => !x.who && ok(x.I.name)).sort((x, y) => y.use - x.use)[0]; if (b) return b.I.name; } catch (e) { }
  }
  return liveBanners(FEATURED_RES).flatMap(b => arr(b.five)).find(ok) || "";
}
function pageBg() {   // the game's own themes bring their own background
  if (!DATA) return;
  let L = $("pageBg");
  if (!L) { L = document.createElement("div"); L.id = "pageBg"; L.setAttribute("aria-hidden", "true"); document.body.prepend(L); }
  const n = hbg.k === "solid" || wwOn() ? "" : pageBgWho(), sp = hbg.k === "blur" && n ? artsOf(n).sp : "", key = hbg.k + "|" + n; if (hbg.key === key) return; hbg.key = key;
  const add = (cls, html, P) => {   // the new one fades in over the old one
    if (hbg.key !== key) return;
    const i = document.createElement("i"); i.className = cls; i.innerHTML = html; if (P) P.forEach((c, j) => i.style.setProperty("--g" + (j + 1), c));
    const old = [...L.children]; L.append(i); if (cls !== "bl") old.forEach(x => x.classList.add("out")); setTimeout(() => old.forEach(x => x.remove()), 850);
    document.documentElement.classList.toggle("art-bg", !!html);
  };
  if (sp) { const im = new Image(); im.onload = () => add("bl", `<img src="${esc(sp)}" alt="">`); im.onerror = () => add("", ""); im.src = sp; }
  else if (n) artColors(n).then(P => add(P ? "gl" : "", "", P));
  else add("", "");
}
// the Background card in Settings. Like the theme, a pick shows at once and goes back if the window is closed without saving
function stBgHtml() {
  const n = pageBgWho(true), sp = n && artsOf(n).sp;
  if (n) artColors(n).then(P => { const g = document.querySelector("#pfBody .st-bgp .gl"); if (P && g) P.forEach((c, i) => g.style.setProperty("--g" + (i + 1), c)); });
  const own = wwOn(), dis = own ? " disabled" : "";
  return `<div class="st-card${own ? " own" : ""}" id="stBg">${stHead("pic", "Background", own ? "This theme has its own background" : "What shows behind every page")}
      <div class="st-bgs" role="group" aria-label="Background">${BG_K.map(([k, l]) => `<button type="button" class="st-bgo${k === hbg.k ? " on" : ""}" data-bgk="${k}" aria-pressed="${k === hbg.k}"${dis}><span class="st-bgp">${k === "blur" && sp ? `<i class="bl"><img src="${esc(sp)}" alt=""></i>` : k === "glow" ? `<i class="gl"></i>` : ""}</span>${l}<span class="st-tick">${ST_IC.check}</span></button>`).join("")}</div>
      <div class="st-bgw${own || hbg.k === "solid" ? " off" : ""}"><span>Whose art${qi(BG_TIP)}</span>${segSw("stBgW", [["ban", "Banner on now"], ["me", "Your resonator"]], hbg.w, "data-bgw")}</div></div>`;
}
function bgPick(k, w) {
  if (k) hbg.k = k; if (w) hbg.w = w;
  pageBg(); stDirty();
  const c = $("stBg"); if (!c) return;
  if (w) { c.outerHTML = stBgHtml(); segGo($("stBg")); const b = $("stBg").querySelector("[data-bgw].on"); if (b) b.focus({ preventScroll: true }); return; }
  c.querySelectorAll(".st-bgo").forEach(b => { const on = b.dataset.bgk === hbg.k; b.classList.toggle("on", on); b.setAttribute("aria-pressed", on); });
  c.querySelector(".st-bgw").classList.toggle("off", hbg.k === "solid"); c.querySelectorAll("[data-bgw]").forEach(b => b.disabled = hbg.k === "solid");
}
function renderHome() {
  if (!$("view-home")) return;
  const me = profCur(), acc = acctOf(me.uid);
  $("hmSub").textContent = DATA ? [profLabel(me), me.name && me.uid ? "UID " + me.uid : "", acc ? "updated " + acc.updated : ""].filter(Boolean).join("  \u00b7  ") : "Waiting for data...";
  $("hmUpd").innerHTML = homeUpdate();
  homeWelcomeSync();
  if (!DATA) {
    $("hmNow").innerHTML = `<div class="hm-wait"><span class="spin"></span>Waiting for the tracker&hellip;</div>`;
    $("hmTodo").innerHTML = ""; $("hmAcct").innerHTML = ""; if ($("hmPull")) $("hmPull").innerHTML = ""; $("hmWallet").innerHTML = ""; return;
  }
  const C = planCalc(), own = ownedRes();
  let F = [];
  if (G8() && G8().chars) F = focusList(own, uniqTeams(allTeams().map(t => fitTeam(t, own)).filter(t => !t.miss.length).sort((a, b) => a.subs - b.subs)));
  const mN = snapMotion($("hmNow")), mA = snapMotion($("hmAcct"));
  $("hmNow").innerHTML = homeNow(C);
  $("hmTodo").innerHTML = homeTodo(C, F);
  $("hmWallet").innerHTML = homeWallet(); itemIcons($("hmWallet"));
  $("hmAcct").innerHTML = homeAcct(F);
  if ($("hmPull")) { const mP = snapMotion($("hmPull")); $("hmPull").innerHTML = homePull(); playMotion($("hmPull"), mP); }
  playMotion($("hmNow"), mN); playMotion($("hmAcct"), mA);
}
$("view-home").addEventListener("click", e => {
  const pb = e.target.closest("[data-pool]");
  if (pb) {   // the link opens the Pull Tracker on that banner
    const t = +pb.dataset.pool;
    if (pools.some(p => p.type === t)) { state.pool = t; state.recentPage = 0; state.histPool = String(t); state.histPage = 0; renderBanners(); renderPanels(); renderRecent(); renderHistPool(); renderHist(); }
    return;
  }
  if (e.target.closest("[data-hm-update]")) { updStart(); return; }   // the link itself opens the updater
  if (e.target.closest("[data-hm-all]")) { home.allTodo = !home.allTodo; renderHome(); if (home.allTodo) popIn(document.querySelectorAll("#hmTodo .td")); return; }
  const sw = e.target.closest(".hm-sw");   // not [data-theme]: <html> has that attribute too
  if (sw) { if (window.themePick) themePick(sw.dataset.theme); return; }
  if (e.target.closest("[data-hm-disk]")) { diskClick(); return; }
  if (e.target.closest("[data-hm-hide]")) {
    const el = $("hmWelcome"), done = () => { store.set("wuwa._welcome", "1"); el.style.cssText = ""; homeWelcomeSync(); };
    if (REDUCED) { done(); return; }
    el.style.height = el.offsetHeight + "px"; el.style.overflow = "hidden"; void el.offsetHeight;
    el.style.transition = "height .32s var(--ease), opacity .2s"; el.style.height = "0px"; el.style.opacity = "0";
    setTimeout(done, 330);
  }
});

// ---------- backup: every profile's settings, builds, Collection edits and plans in one file (for another PC, or to keep safe)
function backupDownload() {
  const data = {};
  for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (/^wuwa\.(?!_)/.test(k)) data[k] = localStorage.getItem(k); }
  const blob = new Blob([JSON.stringify({ app: "WuWa Companion", kind: "backup", v: 1, at: Date.now(), data })], { type: "application/json" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob); a.download = "wuwa-backup-" + new Date().toISOString().slice(0, 10) + ".json";
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  undoBar("Backup downloaded", null);
}
async function backupRestore(file) {
  let B = null;
  try { B = JSON.parse(await file.text()); } catch (e) { }
  if (!B || B.kind !== "backup" || !B.data || typeof B.data !== "object") { undoBar("That file isn't a WuWa Companion backup", null); return; }
  let P = null; try { P = JSON.parse(B.data["wuwa.profiles"] || "null"); } catch (e) { }
  const n = P && Array.isArray(P.list) ? P.list.length : 1;
  const when = new Date(+B.at || Date.now()).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" });
  const ok = await confirmBox({ title: "Restore this backup?", ok: "Restore",
    text: `It's from ${when} and has ${n} profile${n === 1 ? "" : "s"}. It replaces the settings, builds, Collection edits and plans of every profile on this PC. Your pulls aren't affected: they come from the game.` });
  if (!ok) return;
  Object.keys(localStorage).filter(k => /^wuwa\.(?!_)/.test(k)).forEach(k => localStorage.removeItem(k));
  Object.entries(B.data).forEach(([k, v]) => { if (/^wuwa\.(?!_)/.test(k) && typeof v === "string") localStorage.setItem(k, v); });
  localStorage.setItem("wuwa._stamp", String(Date.now()));   // newer than saved.js, so the restored copy is what gets saved
  location.reload();
}
function backupPick() {
  const inp = document.createElement("input");
  inp.type = "file"; inp.accept = ".json,application/json";
  inp.onchange = () => { if (inp.files && inp.files[0]) backupRestore(inp.files[0]); };
  inp.click();
}
// ---------- Import pull history: an export from another pull tracker (a .json file). The page reads it to see what it is,
// then the save helper puts it in wuwa-data and runs the app, which adds the pulls and sends the page the new data.
var imp = { busy: false, hold: "" };   // var: the status handler reads it
const IMP_TIP = "Used another pull tracker before? Its export brings back pulls older than the 6 months the game keeps.\n\nWorks with the pulls export from wuwatracker.com (a .json file). Pick it here, or drop it anywhere on the page.";
function impPick() {
  const inp = document.createElement("input");
  inp.type = "file"; inp.accept = ".json,application/json";
  inp.onchange = () => { if (inp.files && inp.files[0]) impFile(inp.files[0]); };
  inp.click();
}
async function impFile(file) {
  if (imp.busy) return;
  if (file.size > 100 * 1024 * 1024) { undoBar("That file is too big to be pull history", null); return; }
  let txt = "", j = null;
  try { txt = await file.text(); j = JSON.parse(txt); } catch (e) { }
  if (j && j.kind === "backup" && j.data) { backupRestore(file); return; }   // the app's own backup: offer to restore it
  const L = j && Array.isArray(j.pulls) ? j.pulls : null;
  if (!L || !L.some(p => p && p.cardPoolType != null)) {
    undoBar(j && !L && j.playerId != null ? "This is a profile export. Export your pulls instead, then import that file." : "This file doesn't have pull history the app can read.", null);
    return;
  }
  const uid = String(j.playerId || ""), me = profCur();
  if (uid && me.uid && String(me.uid) !== uid) {
    const ok = await confirmBox({ title: "Pulls for another UID?", ok: "Import",
      text: `This file is for UID ${uid}, but this profile is UID ${me.uid}. Import it anyway? The pulls go to a profile for UID ${uid}.` });
    if (!ok) return;
  }
  imp.busy = true;
  try {
    if (!hp.ok) {   // the helper isn't running: start it (the same way Save to PC does) and wait for it
      hpStart();
      for (let i = 0; i < 40 && !hp.ok; i++) await new Promise(r => setTimeout(r, 500));
      if (!hp.ok) { undoBar("Couldn't reach the app. Put the file in the app folder, next to run-wuwa.bat, and run it.", null); return; }
    }
    const old = lastStatus;
    await hpFetch("/import", { method: "POST", headers: { "Content-Type": "text/plain;charset=UTF-8" }, body: txt });
    window.__wuwaStatus({ state: "loading", msg: `Importing ${fmt(L.length)} pulls...`, t: "" });
    imp.hold = old;   // status.js still says what it said before until the app starts: don't show that again
  } catch (e) {
    undoBar(/Unknown/.test(e.message) ? "Run run-wuwa.bat once (it starts the newest helper), then import again." : "Couldn't import: " + e.message, null);
  } finally { imp.busy = false; }
}
// "Copy debug info" (footer): what someone pastes into a problem report. No UID, no login links, no folder paths.
function debugInfo() {
  const ls = localStorage, P = profs(), app = (DATA && DATA.app) || {};
  let L = []; try { L = JSON.parse(ls.getItem("wuwa._log") || "[]"); } catch (e) { }
  const when = t => new Date(t).toISOString().replace("T", " ").slice(0, 19) + " UTC";
  const keys = [];
  for (let i = 0; i < ls.length; i++) { const k = ls.key(i); if (/^wuwa\./.test(k)) keys.push(k.replace(/^wuwa\.prof\..*/, "wuwa.prof.*") + " " + (ls.getItem(k) || "").length); }
  let pulls = 0; try { pulls = acctPools().reduce((n, p) => n + arr(p.records).length, 0); } catch (e) { }
  return [
    "WuWa Companion " + (app.version || "?") + (DATA && DATA.update && DATA.update.tag ? " (newest: " + DATA.update.tag + ")" : ""),
    "Pulls fetched: " + ((DATA && DATA.generated) || "never") + (DATA && DATA.fresh === false ? " (from saved file)" : ""),
    "Browser: " + navigator.userAgent,
    "Opened from: " + (location.protocol === "file:" ? "file on the PC" : location.protocol),
    "Page: " + state.view + " | theme " + (document.documentElement.dataset.theme || "?") + " | server " + (store.get("wuwa.server") || "?"),
    "Profiles: " + P.list.length + " | pulls shown: " + pulls + " | Save to PC: " + (disk.state || "off") + (hp.ok ? " (helper)" : disk.h ? " (folder)" : "") + " | Friends: " + (ol.s ? (ol.me ? "signed in" : "signed in, no profile") : ol.wait ? "signing in" : "signed out") + (upd.on ? " | updating" : ""),
    "Stored: " + (keys.sort().join(", ") || "nothing"),
    "Recent page errors:" + (L.length ? "" : " none"),
    ...L.slice(-20).map(x => "  " + when(x.t) + " [" + x.k + "]" + (x.n > 1 ? " x" + x.n : "") + " " + x.m)
  ].join("\n");
}
function debugCopy() {
  const t = debugInfo(), done = () => undoBar("Debug info copied. Paste it into your report", null);
  const fallback = () => { const a = document.createElement("textarea"); a.value = t; a.style.cssText = "position:fixed;opacity:0"; document.body.appendChild(a); a.select(); try { document.execCommand("copy"); } catch (x) { } a.remove(); done(); };
  if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(t).then(done, fallback); else fallback();
}
document.addEventListener("click", e => {
  const rel = e.target.closest("[data-rel]"); if (rel) { location.hash = "#build/" + rel.dataset.rel; return; }
  const rl = e.target.closest("[data-rlook]"); if (rl) { store.set("wuwa.rover", rl.dataset.rlook); renderBuild(); return; }
  if (e.target.closest("[data-dbg]")) { debugCopy(); return; }
  if (e.target.closest("[data-bk-out]")) backupDownload();
  else if (e.target.closest("[data-bk-in]")) backupPick();
  else if (e.target.closest("[data-imp]")) impPick();
});

