// ================================================================== Teams page
const tm = { all: false, allTeams: false, pOpen: new Set(), who: store.get("wuwa.tmWho") || "" };
// the next steps on a resonator's build, most useful first: [what, detail]
function focusSteps(f, B, TD) {
  const k = f.x.k, x = B[k], S = [];
  if (!f.Q || !x) return [["Fill in their build card", "Their echoes, weapon and skills: then the steps to improve them show up here"]];
  const Q = f.Q, good = gradeCut("Good") - 1e-9;
  if (Q.wBest) S.push([`Equip ${esc(Q.wBest.n)}`, `You own it${DOT}${wSwitchWhy(Q)}`]);
  const mv = bagInfo().moves.find(m => m.s[0].X.key === k), y = mv && mv.s[0];
  if (y) S.push([`Equip ${esc(y.get.echo || "an echo")} from your Bag`, `${y.g0 ? y.g0[0] : y.give && y.give.echo ? "Not levelled" : "Empty slot"} to ${y.g1 ? y.g1[0] : "graded"}${y.give && y.give.echo ? DOT + "in place of " + esc(y.give.echo) : ""}`]);
  const empty = x.b.echoes.filter((q, i) => bagBlank(q) && !(y && y.i === i)).length;
  if (empty) S.push([`Fill ${empty} empty echo slot${empty === 1 ? "" : "s"}`, "Any echo of the right cost beats an empty slot"]);
  x.b.echoes.map((q, i) => ({ q, i, g: x.GR[i] })).filter(z => z.g && z.g[2] < good && !(y && y.i === z.i)).sort((a, c) => a.g[2] - c.g[2]).slice(0, 2)
    .forEach(z => S.push([`Replace ${esc(z.q.echo || "slot " + (z.i + 1))}`, `It's ${z.g[0]} (${gPct(z.g[2])}%)${DOT}farm a ${z.q.cost}-cost${z.q.set ? " " + esc(z.q.set) : ""} echo with ${esc(statLbl(z.q.main))} on it`]));
  const t = TD[k];
  if (t && t.best.edge >= 15) S.push([`Reroll ${esc(t.q.echo || "an echo")} with a Transducer`, `${t.best.k ? "Lock " + t.best.lock.map(z => esc(subLabel(z.k))).join(" + ") : "Reroll all 5"}${DOT}${Math.round(t.best.pUp * 100)}% chance it improves, rolls you'd rarely farm`]);
  if (Q.skill < 9.5) S.push(["Level up their skills", `Average Lv ${Q.skill.toFixed(1)} of 10`]);
  const lk = (x.b.locked || []).length;
  if (lk) S.push([`Unlock ${lk} skill tree node${lk === 1 ? "" : "s"}`, "Stats they're still missing"]);
  if (!S.length) S.push(["Nothing big left", "Their build is in good shape: what's left is luck with echoes"]);
  return S;
}
function ownedRes() {
  const m = new Map();
  // Rover counts in each element you've unlocked (Spectro, and the ones added in Collection)
  collItems().filter(x => !x.weapon && x.count > 0).forEach(x => m.set(x.k, x.free ? Object.assign({}, x, { rover: true }) : x));
  return m;
}
const resPic = n => ICONS[n] || (/^Rover/.test(n) ? ICONS["Female Rover"] || ICONS["Male Rover"] : "") || "";
function ownedWeaponRank(w) { const it = w ? collItems().find(x => x.weapon && nameKey(x.name) === nameKey(w)) : null; return it && it.count ? wRank(it) : 1; }
// how built a character is, from their build card: echo scores, empty slots, skill levels, a better weapon they own
function buildQuality(name) {
  const key = nameKey(name), b = BUILDS[key];
  if (!b || !b.echoes || !b.echoes.some(e => e.subs.some(s => s.k && parseFloat(s.v) > 0))) return null;
  const d = defaultKit(name);
  const kit = Object.assign({}, EC.kits[key] || d, { el: b.el || (EC.kits[key] || {}).el || d.el });
  const wr = +b.wr || ownedWeaponRank(b.wpn);
  const P = bParts(name, b, kit, wr);
  if (!(P.base > 0)) return null;
  const E = adviseEchoes(name, b, kit, P).filter(x => x.e.subs.some(s => s.k && parseFloat(s.v) > 0));
  const echo = E.length ? E.reduce((a, x) => a + x.score, 0) / E.length : 0;
  const worst = E.slice().sort((a, c) => a.score - c.score)[0];
  const filled = b.echoes.filter(e => e.echo || e.subs.some(s => s.k)).length;
  const sk = Object.values(b.skills || {}).map(Number).filter(x => x > 0), skill = sk.length ? sk.reduce((a, x) => a + x, 0) / sk.length : 10;
  let wBest = null;
  let wCur = null;
  try { const W = adviseWeapons(name, b, kit, P, { wr }); wBest = weaponSwitch(W, g8Build(name)); wCur = W.find(x => x.cur) || null; } catch (e) { }
  return { echo, worst, filled, skill, wBest, wCur };
}
const wPos = x => x.g8r === 0 ? "top pick" : "#" + (x.g8r + 1) + " pick";
function wSwitchWhy(Q) {
  const w = Q.wBest, c = Q.wCur;
  if (w.g8r >= 0) return "the " + wPos(w) + (c && c.g8r >= 0 ? ", above " + esc(c.n) + " (" + wPos(c) + ")" : c ? "; " + esc(c.n) + " isn't a recommended one" : "");
  return pctS(w.gain) + " damage";
}
function allTeams() {
  const g = G8(), seen = new Map();
  if (!g || !g.chars) return [];
  Object.entries(g.chars).forEach(([owner, c]) => (c.teams || []).forEach(t => {
    if (!t.m || t.m.length !== 3) return;
    const k = t.m.map(m => nameKey(m.c)).sort().join("|");
    const name = String(t.n || "").replace(/^(?:Best )?(?:Team )?Comps? /, "");
    if (!seen.has(k)) seen.set(k, { k, n: name, owner, id: c.id, m: t.m, alt: (t.alt || []).slice() });
    else { const s = seen.get(k); (t.alt || []).forEach(a => { if (!s.alt.some(x => x[0] === a[0] && x[1] === a[1])) s.alt.push(a); }); }
  }));
  return [...seen.values()];
}
const sameRole = (a, b) => a === b || (/support|healer/i.test(a) && /support|healer/i.test(b));
// the same three people under different team names count once: the first one kept (put the best first), the others
// listed in .aka. skip: lineups to leave out (ones you can already make)
const lineupKey = t => t.mem.map(m => nameKey(m.c)).sort().join("+");
function uniqTeams(list, skip) {
  const seen = new Map(), out = [];
  list.forEach(t => { const k = lineupKey(t); if (skip && skip.has(k)) return;
    if (seen.has(k)) { seen.get(k).aka.push(t.n); return; }
    const u = Object.assign({}, t, { aka: [] }); seen.set(k, u); out.push(u); });
  return out;
}
// whose team it is: the main DPS (both, in a dual-DPS team); else a DPS; else the first member
function teamCarries(t) {
  let c = t.mem.filter(m => /main dps/i.test(m.r || ""));
  if (!c.length) c = t.mem.filter(m => /dps/i.test(m.r || "") && !/sub/i.test(m.r || ""));
  // the name as the game writes it (team lists drop punctuation: Yangyang Xuanling)
  return (c.length ? c : t.mem.slice(0, 1)).map(m => { const k = nameKey(m.c), K = Object.keys(KITS).find(x => nameKey(x) === k); return K || m.c; });
}
// the main DPS whose teams resonator k is in (k themselves if they're the main DPS of one)
const carriesWith = (teams, k) => uniqNames(teams.filter(t => t.mem.some(m => nameKey(m.c) === k)).flatMap(teamCarries));
// "Jinhsi", "Jinhsi and Calcharo", "Jinhsi, Calcharo and 3 more"
const nameList = a => a.length <= 2 ? a.join(" and ") : a.length === 3 ? a[0] + ", " + a[1] + " and " + a[2] : a.slice(0, 2).join(", ") + " and " + (a.length - 2) + " more";
// a team's name, plus who stands in for whom: "Shorekeeper Coordinated Attack Team (Verina in for Shorekeeper)"
const teamLabel = t => { const sub = t.mem.filter(m => m.instead && m.has); return t.n + (sub.length ? " (" + sub.map(m => m.c + " in for " + m.instead).join(", ") + ")" : ""); };
function fitTeam(t, own) {
  const used = new Set(t.m.filter(m => own.has(nameKey(m.c))).map(m => nameKey(m.c)));
  const mem = t.m.map(m => {
    if (own.has(nameKey(m.c))) return Object.assign({}, m, { has: true });
    const alt = (t.alt || []).filter(([c, r]) => own.has(nameKey(c)) && !used.has(nameKey(c)) && sameRole(r, m.r))
      .sort((a, b) => (TIER_V[g8Tier(b[0])] || 0) - (TIER_V[g8Tier(a[0])] || 0))[0];
    if (alt) { used.add(nameKey(alt[0])); return Object.assign({}, m, { c: alt[0], instead: m.c, s: [], has: true }); }
    return Object.assign({}, m, { has: false });
  });
  const miss = mem.filter(m => !m.has), subs = mem.filter(m => m.instead).length;
  const tv = mem.reduce((a, m) => a + (TIER_V[g8Tier(m.c)] || .4), 0) / 3;
  return Object.assign({}, t, { mem, miss, subs, score: tv - subs * .06 });
}
function focusList(own, ready) {
  return [...own.values()].map(x => {
    const name = x.name, tier = g8Tier(name), role = g8Role(name);
    const limited = x.q === 5 && !x.rover && !STANDARD_5.includes(name);
    const kind = limited ? 1 : x.rover ? .75 : x.q === 5 ? .8 : .6;
    const Q = buildQuality(name);
    let need = 1;
    if (Q) {
      const wNeed = Q.wBest ? .6 : 0, sNeed = Math.max(0, 1 - Q.skill / 10), eNeed = Math.max(0, 1 - Q.echo / .6), fNeed = (5 - Q.filled) / 5;
      need = Math.min(1, .55 * eNeed + .2 * sNeed + .15 * wNeed + .3 * fNeed);
    }
    const carries = carriesWith(ready, x.k), nTeams = carries.length, others = carries.filter(c => nameKey(c) !== x.k);
    const score = (TIER_V[tier] || .4) * kind * (.3 + .7 * need) * (1 + .12 * Math.min(3, nTeams));
    return { x, name, tier, role, limited, Q, need, nTeams, others, own: others.length < carries.length, score };
  }).sort((a, b) => b.score - a.score);
}
// the Transducer search, kept until your builds or Bag change (it takes a while, and the Teams page reads it on every visit)
let _tdMemo = null;
function tdSearchMemo() {
  const key = JSON.stringify([BUILDS, BAG, !!(G8() && G8().chars)]);
  if (!_tdMemo || _tdMemo.key !== key) _tdMemo = { key, v: tdSearch() };
  return _tdMemo.v;
}
function renderTeams() {
  const box1 = $("tmFocus"), box2 = $("tmTeams");
  if (!box1) return;
  const g = G8();
  if (!g || !g.chars) {
    box1.innerHTML = `<div class="panel-head"><h2>Focus next</h2></div><p class="note" style="margin:0">Build guides haven't been loaded yet. Run the tracker once while online to fetch them.</p>`;
    box2.innerHTML = ""; return;
  }
  const own = ownedRes(), teams = allTeams().map(t => fitTeam(t, own));
  const ready = uniqTeams(teams.filter(t => !t.miss.length).sort((a, b) => (a.subs - b.subs) || (b.score - a.score))), readyK = new Set(ready.map(lineupKey));
  const F = focusList(own, ready), mE1 = snapMotion(box1), mE2 = snapMotion(box2);
  const BC = buildCtx(), TD = {};
  try { tdSearchMemo().forEach(x => { if (x.bag == null && !TD[x.key]) TD[x.key] = x; }); } catch (e) { }
  const chip = (t, cls) => `<span class="tm-chip ${cls || ""}">${t}</span>`;
  const tierChip = t => t ? chip(t, "tier t" + t.replace("+", "p")) : "";
  const why = f => {
    const out = [];
    if (f.tier) out.push(`<b>${f.tier}</b> on the tier list${f.role ? DOT + f.role : ""}`);
    if (f.limited) out.push(`Limited 5${STAR}: worth the investment`);
    if (!f.Q) out.push(`No echoes on their build card yet: fill it in to get tips`);
    else {
      out.push(`Echoes at <b>${gPct(f.Q.echo)}%</b> of ideal` + (f.Q.worst && f.Q.worst.score < gradeCut("Good") - 1e-9 ? `; weakest is ${esc(f.Q.worst.e.echo || "slot " + (f.Q.worst.i + 1))}` : ""));
      if (f.Q.filled < 5) out.push(`${5 - f.Q.filled} echo slot${5 - f.Q.filled === 1 ? "" : "s"} empty`);
      if (f.Q.skill < 9.5) out.push(`Skills average Lv ${f.Q.skill.toFixed(1)}`);
      if (f.Q.wBest) out.push(`You own a better weapon: ${esc(f.Q.wBest.n)} (${wSwitchWhy(f.Q)})`);
    }
    if (f.others.length) out.push(`Plays in ${esc(nameList(f.others))}'s team${f.others.length === 1 ? "" : "s"}`);
    return out;
  };
  const show = tm.all ? F : F.slice(0, 6), max = F.length ? F[0].score : 1;
  const meta = f => [f.role, f.others.length ? `with ${esc(nameList(f.others))}` : f.own ? "their own team" : "", f.Q ? `echoes at ${gPct(f.Q.echo)}% of ideal` : ""].filter(Boolean).join(DOT);
  box1.innerHTML = `<div class="panel-head"><h2 class="hq">Focus next${qi("Who to invest in now, among the resonators you own. Higher for: a better place on the tier list, limited 5-stars (then standard 5-stars, then 4-stars), supporting more of your main DPS (several teams built around the same main DPS count once), and how much their build card still has to gain (echo scores, empty slots, skill levels, a better weapon you own).\n\nUnder each: what to do next on their build, most useful first (a better weapon you own, an echo from your Bag, empty slots, echoes below Good and what to farm instead, a Transducer worth spending, skills). Characters without a build card count as unbuilt: fill in their echoes on the Build page for steps and a sharper ranking.")}</h2>
      ${F.length > 6 ? `<button class="btn-sm" data-tmall>${tm.all ? "Show top 6" : "Show all " + F.length}</button>` : ""}</div>
    <div class="fc-grid">${show.map((f, i) => `<a class="fc" href="#build/${esc(f.x.k)}">
      <span class="fc-n">${i + 1}</span>
      <span class="fc-pic">${resPic(f.name) ? `<img src="${esc(resPic(f.name))}" alt="">` : ""}</span>
      <div class="fc-body"><div class="fc-top"><b>${esc(f.name)}</b>${tierChip(f.tier)}${f.limited ? chip("Limited", "lim") : ""}</div>
        <div class="fc-bar"><i style="width:${(f.score / max * 100).toFixed(1)}%"></i></div>
        ${meta(f) ? `<div class="fc-meta">${meta(f)}</div>` : ""}
        <ol class="fc-steps">${focusSteps(f, BC, TD).slice(0, 4).map(([t, d]) => `<li><b>${t}</b><small>${d}</small></li>`).join("")}</ol></div></a>`).join("")}</div>`;
  // ---- teams
  const memHtml = m => {
    const sets = (m.s || []).map(s => { const sm = /^(.*) (\d)-pc$/.exec(s); return sm ? [sm[1], sm[2]] : null; }).filter(Boolean);
    const pic = resPic(m.c), k = nameKey(m.c), owned = m.has;
    const inner = `<span class="tm-pic ${m.has ? "" : "miss"}">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span>
      <span class="tm-name">${esc(m.c)}</span><span class="tm-role">${esc(m.r)}</span>
      ${m.instead ? `<span class="tm-sub">instead of ${esc(m.instead)}</span>` : ""}
      ${sets.length ? `<span class="tm-sets">${sets.map(([s, pc]) => `<span title="${esc(s)} (${pc}-piece)">${setIconSrc(s) ? `<img src="${esc(setIconSrc(s))}" alt="">` : ""}${pc}</span>`).join("")}</span>` : ""}`;
    return owned ? `<a class="tm-mem" href="#build/${esc(k)}">${inner}</a>` : `<div class="tm-mem">${inner}</div>`;
  };
  const teamHtml = t => `<div class="tc">
      <div class="tc-head"><b>${esc(t.n)}</b>${t.subs ? chip(t.subs === 1 ? "1 stand-in" : t.subs + " stand-ins", "dim") : chip("Ready", "ok")}
        <a class="tc-link" href="${esc(g8Url(t.id))}" target="_blank" rel="noopener" title="Open ${esc(t.owner)}'s build guide">Guide<svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M8 7h9v9"/></svg></a></div>
      <div class="tc-mems">${t.mem.map(memHtml).join("")}</div>${t.aka && t.aka.length ? `<div class="tc-aka">Also listed as ${t.aka.map(esc).join(", ")}</div>` : ""}</div>`;
  // characters that would complete the most teams you're one short of
  const near = teams.filter(t => t.miss.length === 1), pull = {};
  near.forEach(t => { const c = t.miss[0].c; (pull[c] = pull[c] || []).push(t); });
  Object.keys(pull).forEach(c => { pull[c] = uniqTeams(pull[c].sort((a, b) => a.subs - b.subs), readyK); if (!pull[c].length) delete pull[c]; });
  const pulls = Object.entries(pull).map(([c, ts]) => ({ c, ts, tier: g8Tier(c), lim: !STANDARD_5.includes(c) && !/^Rover/.test(c) }))
    .sort((a, b) => (b.ts.length * (TIER_V[b.tier] || .4)) - (a.ts.length * (TIER_V[a.tier] || .4))).slice(0, 6);
  // the filter: everyone who's in at least one of your teams
  const inTeam = t => t.mem.some(m => m.has && nameKey(m.c) === tm.who);
  const whoL = uniqNames(ready.flatMap(t => t.mem.filter(m => m.has).map(m => m.c))).sort((a, b) => a.localeCompare(b));
  if (tm.who && !whoL.some(n => nameKey(n) === tm.who)) tm.who = "";
  const whoN = tm.who ? whoL.find(n => nameKey(n) === tm.who) : "";
  const list = tm.who ? ready.filter(inTeam) : ready;
  const tShow = tm.allTeams || tm.who ? list : list.slice(0, 9);
  const whoDd = whoL.length > 1 ? csel('id="tmWho" aria-label="Show the teams of"', [["", "All resonators"], ...whoL.map(n => [nameKey(n), n])], tm.who,
    { cls: "tm-who", search: true, icon: v => v ? resPic(whoL.find(n => nameKey(n) === v) || "") : "" }) : "";
  box2.innerHTML = `<div class="panel-head"><h2 class="hq">Your teams${qi("Recommended teams you can make with the resonators you own, best first. When you're missing someone, a recommended stand-in for that role is used if you have one.\n\nThe numbers next to the set icons are pieces. Click a member to open their build.")}</h2>
      <div class="tm-tools">${whoDd}${!tm.who && ready.length > 9 ? `<button class="btn-sm" data-tmteams>${tm.allTeams ? "Show fewer" : "Show all " + ready.length}</button>` : ""}</div></div>
    ${tm.who ? `<p class="note tm-count">${list.length} team${list.length === 1 ? "" : "s"} with <b>${esc(whoN)}</b></p>` : ""}
    ${ready.length ? `<div class="tc-grid">${tShow.map(teamHtml).join("")}</div>` : `<p class="note" style="margin:0">None of the recommended teams can be made from your resonators yet.</p>`}
    ${pulls.length ? `<h3 class="hq" style="margin-top:28px">One pull away${qi("Characters you don't have who would complete the most recommended teams you're one member short of. Click one to see those teams (the greyed-out face is them).")}</h3>
      <div class="tm-pulls">${pulls.map(p => { const on = tm.pOpen.has(p.c);
        return `<div class="tm-pull${on ? " on" : ""}" role="button" tabindex="0" aria-expanded="${on}" data-tpo="${esc(p.c)}"><span class="tm-pic">${resPic(p.c) ? `<img src="${esc(resPic(p.c))}" alt="">` : ""}</span>
        <div class="tp-body"><div class="fc-top"><b>${esc(p.c)}</b>${tierChip(p.tier)}</div><span class="note">Completes ${p.ts.length} team${p.ts.length === 1 ? "" : "s"}: ${p.ts.slice(0, 3).map(t => esc(teamLabel(t))).join(", ")}${p.ts.length > 3 ? "&hellip;" : ""}</span></div>
        <svg class="sf-chev" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>
        <div class="sf-det${on ? " on" : ""}"><div><div class="tp-list">${p.ts.map(t => `<div class="tp-t"><b>${esc(teamLabel(t))}</b><span class="tp-m">${t.mem.map(m => `<span class="tm-pic${m.has ? "" : " miss"}" data-tip="${esc(m.c + (m.has ? (m.instead ? " (instead of " + m.instead + ")" : "") : DOT + "you'd pull them"))}">${resPic(m.c) ? `<img src="${esc(resPic(m.c))}" alt="">` : ""}</span>`).join("")}</span></div>`).join("")}</div></div></div></div>`; }).join("")}</div>` : ""}`;
  const sig = tm.all + "|" + tm.allTeams + "|" + tm.who;
  if (box1.dataset.sig !== sig) { box1.dataset.sig = sig; popIn(document.querySelectorAll("#view-teams .fc, #view-teams .tc, #view-teams .tm-pull")); }
  else { playMotion(box1, mE1); playMotion(box2, mE2); }
}
function tpToggle(c) {
  const k = c.dataset.tpo, on = !tm.pOpen.has(k);
  if (on) tm.pOpen.add(k); else tm.pOpen.delete(k);
  c.classList.toggle("on", on); c.setAttribute("aria-expanded", on);
  const d = c.querySelector(".sf-det"); if (d) d.classList.toggle("on", on);
}
$("view-teams").addEventListener("change", e => {
  if (e.target.id !== "tmWho") return;
  tm.who = e.target.value || ""; store.set("wuwa.tmWho", tm.who); renderTeams();
});
$("view-teams").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-tpo]")) { e.preventDefault(); tpToggle(e.target); } });
$("view-teams").addEventListener("click", e => {
  const tp = e.target.closest("[data-tpo]"); if (tp) { tpToggle(tp); return; }
  if (e.target.closest("[data-tmall]")) { tm.all = !tm.all; renderTeams(); }
  else if (e.target.closest("[data-tmteams]")) { tm.allTeams = !tm.allTeams; renderTeams(); }
});

