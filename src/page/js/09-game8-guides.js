// ================================================================== game8 guides: tiers, teams, sets, substat priority
const G8 = () => (DATA && DATA.g8) || null;
// hand-checked builds that replace the guide's (copied by hand from prydwen.gg, version 3.8: Mornye and Iuno). Mornye stacks Energy Regen to
// 260% because her passive turns every 1% over 100% into Crit Rate and Crit DMG for her Liberation, so Liberation DMG and
// crit substats count for her. subs: priority as stars (in-between values keep the order), goals: total stats on the
// Attributes screen (er too), mains: main stats per cost (4, 3, 1), best first, cap: a substat that stops counting at that
// total, crit: show the crit goals even for a healer,
// erWhy: why that Energy Regen goal
const G8_FIX = {
  mornye: { src: "https://www.prydwen.gg/wuthering-waves/characters/mornye", subs: [["Energy Regen", 5], ["Resonance Liberation DMG", 4], ["CRIT DMG", 3.5], ["DEF%", 3], ["CRIT Rate", 2.5], ["ATK%", 2], ["Flat DEF", 1.5], ["Flat ATK", 1]],
    mains: [["defP", "heal"], ["er"], ["defP"]],
    er: 240, goals: { hp: 15000, atk: 1000, def: 3000, cr: 20, cd: 220 }, cap: { cr: 20 }, crit: true,
    erWhy: "240% on the Attributes screen: her echo and passive add about 20% in combat, for the 260% her passive needs. Every 1% over 100% gives her Liberation 0.5% Crit Rate and 1% Crit DMG, so Energy Regen is her best substat up to there." },
  // Iuno (prydwen.gg, build and calcs from 3.6, checked 12 Nov 2026): Energy Regen first until 120-130% as Sub-DPS, then crit;
  // Crown of Valor 3-pc goes with any of four 2-pc sets; weapons in their damage order (Pulsation Bracer is the best one that's always available)
  iuno: { src: "https://www.prydwen.gg/wuthering-waves/characters/iuno", subs: [["Energy Regen", 3.5], ["CRIT Rate", 3], ["CRIT DMG", 3], ["Resonance Liberation DMG", 2], ["ATK%", 1.8], ["Flat ATK", 1]],
    mains: [["cr", "cd"], ["el", "atkP"], ["atkP"]],
    er: 125, goals: { hp: 15000, atk: 1800, def: 1100, cr: 70, cd: 240 },
    erWhy: "120-130% as Sub-DPS, so her Liberation is up every rotation (worked out in a team with Augusta). As Main DPS she needs no extra Energy Regen.",
    sets: [{ p: [["Crown of Valor", 3], ["Sierra Gale", 2]], r: 3, e: "Lady of the Sea" }, { p: [["Crown of Valor", 3], ["Gusts of Welkin", 2]], r: 3, e: "Lady of the Sea" },
      { p: [["Crown of Valor", 3], ["Windward Pilgrimage", 2]], r: 3, e: "Lady of the Sea" }, { p: [["Crown of Valor", 3], ["Sound of True Name", 2]], r: 3, e: "Lady of the Sea" },
      { p: [["Moonlit Clouds", 5]], r: 2, e: "Impermanence Heron" }],
    wpn: ["Moongazer's Sigil", "Verity's Handle", "Blazing Justice", "Aether Strike", "Stonard", "Tragicomedy", "Pulsation Bracer", "Abyss Surges", "Celestial Spiral", "Hollow Mirage", "Legend of Drunken Hero"],
    skills: { forte: 5, lib: 4, intro: 2, skill: 2, na: 1 } }
};
function g8Char(n) {
  const g = G8(); if (!g || !g.chars || !n) return null;
  const k = nameKey(n), f = Object.keys(g.chars).find(x => nameKey(x) === k);
  return f ? Object.assign({ name: f }, g.chars[f], G8_FIX[k] || {}) : null;
}
const g8Url = id => "https://game8.co/games/Wuthering-Waves/archives/" + id;
const TIER_V = { SS: 1, "S+": .85, S: .7, A: .5, B: .3, C: .15 };
function g8Tier(n) {
  const g = G8(), c = g8Char(n);
  const t = g && g.tiers ? Object.entries(g.tiers).find(([k]) => nameKey(k) === nameKey(n)) : null;
  return (t && t[1] && t[1].all) || (c && c.roles && c.roles.all) || "";
}
// their main role: the best-rated one on their guide, else the role they play in their own teams
function g8Role(n) {
  const c = g8Char(n); if (!c) return "";
  const R = Object.entries(c.roles || {}).filter(([k]) => k !== "all").sort((a, b) => (TIER_V[b[1]] || 0) - (TIER_V[a[1]] || 0));
  if (R.length) return R[0][0];
  const cnt = {};
  (c.teams || []).forEach(t => t.m.forEach(m => { if (nameKey(m.c) === nameKey(n)) cnt[m.r] = (cnt[m.r] || 0) + 1; }));
  return (Object.entries(cnt).sort((a, b) => b[1] - a[1])[0] || [""])[0];
}
// attack-type split from game8's substat priority (e.g. Carlotta: Resonance Skill DMG), or null if it names none
function g8Shares(n) {
  const c = g8Char(n); if (!c || !c.subs) return null;
  const sh = { b: 0, h: 0, s: 0, l: 0 }; let any = false;
  c.subs.forEach(([st, w]) => {
    const k = /basic attack/i.test(st) ? "b" : /heavy attack/i.test(st) ? "h" : /res(onance|\.)\s*skill/i.test(st) ? "s" : /liberation/i.test(st) ? "l" : "";
    if (k) { sh[k] += +w || 1; any = true; }
  });
  if (!any) return null;
  const t = sh.b + sh.h + sh.s + sh.l;
  return { b: Math.round(sh.b / t * 100), h: Math.round(sh.h / t * 100), s: Math.round(sh.s / t * 100), l: Math.round(sh.l / t * 100) };
}
function g8Er(n) { const c = g8Char(n); return c && +c.er > 0 ? +c.er : 0; }
// game8's substat names -> our keys ("Res. Skill DMG Bonus" -> skill, "Flat ATK" / "HP" -> flat, "ATK%" -> percent)
function g8SubKey(x) {
  x = String(x).toLowerCase().trim();
  if (/crit\.? ?rate/.test(x)) return "cr";
  if (/crit\.? ?dmg/.test(x)) return "cd";
  if (/energy regen|^er\b/.test(x)) return "er";
  if (/basic attack/.test(x)) return "basic";
  if (/heavy attack/.test(x)) return "heavy";
  if (/res(onance|\.)\s*skill/.test(x)) return "skill";
  if (/liberation/.test(x)) return "lib";
  const m = /^(flat )?(atk|hp|def) ?(%)?$/.exec(x);
  return m ? m[2] + (m[3] ? "P" : "F") : "";
}
// everything game8's guide says about building them: substat stars, main stat per cost (4, 3, 1), scaling stat, weapons, ER goal
function g8Build(n) {
  let c = null; try { c = g8Char(n); } catch (e) { return null; }
  if (!c || !(c.subs || []).length) return null;
  const w = {};
  c.subs.forEach(([x, st]) => { const k = g8SubKey(x); if (k && !(k in w)) w[k] = +st || 1; });
  const mains = (c.mains || []).length === 3 ? c.mains.map(g => [].concat(g || []).filter(Boolean)) : null;
  const one = mains && mains[2][0];
  const scale = one === "hpP" ? "hp" : one === "defP" ? "def" : one === "atkP" ? "atk" : "";
  return { w, mains, scale, wpn: c.wpn || [], er: g8Er(n), id: c.id, src: c.src || "", goals: c.goals || {}, cap: c.cap || {}, crit: !!c.crit, erWhy: c.erWhy || "" };
}
// saved kits: an Energy Regen goal that was never changed follows the build guide (or goes, when it gives none)
const followG8 = () => Object.keys(EC.kits).forEach(k => {
  const c = EC.kits[k], n = c && c.name; if (!n || !G8()) return;
  const ge = g8Er(n);
  if (num(c.er) === num(c.erRef) && num(c.erRef) !== ge) { c.er = ge || ""; c.erRef = ge || 0; }
});
// game8's recommended Sonata sets for a character: { set: "Best" | "Good" | "Alt" + pieces }, best first
function recSets(n) {
  const c = g8Char(n), m = {};
  ((c && c.sets) || []).forEach(x => (x.p || []).forEach(([s, pc]) => { if (!m[s]) m[s] = (x.r >= 3 ? "Best" : x.r === 2 ? "Good" : "Alt") + DOT + pc + "pc"; }));
  return m;
}
// the build guide's main stats for an echo cost, best first ("el" is that character's element DMG %)
function recMains(name, el, cost) {
  const G = g8Build(name), M = (G && G.mains && G.mains[{ 4: 0, 3: 1, 1: 2 }[+cost]]) || [];
  return M.map(k => k === "el" ? "el:" + el : k).filter(k => (MAINS[+cost] || []).some(m => m[0] === k));
}
// the main stats a slot can take: the guide's, plus element DMG and their scaling stat once the rest of the build reaches
// the Energy Regen goal without an Energy Regen main stat in that slot (out: the echo that leaves it). The guide asks for
// Energy Regen there only to reach the goal.
function okMains(name, el, cost, P, erGoal, out) {
  const r = recMains(name, el, cost);
  if (!r.includes("er") || !(erGoal > 0) || !P) return r;
  if (P.er - (out && out.main === "er" ? num(out.mainV) : 0) < erGoal - .05) return r;
  const G = g8Build(name), sc = G && G.scale ? G.scale + "P" : "";
  return [...new Set([...r, "el:" + el, sc].filter(k => k && (MAINS[+cost] || []).some(m => m[0] === k)))];
}
const recMainMap = (name, el, cost) => Object.fromEntries(recMains(name, el, cost).map(k => [k, "Recommended"]));
const setMain = (e, k) => { e.main = k; e.mainV = mainAt(e, k); };
// a fresh echo for the build being edited: its main stat starts on the recommended one for that cost
function bldEcho(cost) {
  const e = newEcho(cost), I = bld.b ? buildInfo() : null, r = I && recMains(I.name, I.el, cost)[0];
  if (r) setMain(e, r);
  return e;
}
const recFirst = (opts, rec) => {
  const top = opts.filter(o => o[0] === ""), r = Object.keys(rec).map(n => opts.find(o => o[0] === n)).filter(Boolean);
  return [...top, ...r, ...opts.filter(o => o[0] !== "" && !rec[o[0]])];
};
// a resonator's signature weapon (the wiki's owner field, else the built-in kit) and game8's weapon ranking
function ownWeapon(n) {   // a weapon made for them (5-star limited resonators have one)
  const W = (DATA && DATA.wstats) || {}, k = nameKey(n);
  return Object.keys(W).find(w => W[w] && W[w].r && nameKey(W[w].r) === k) || "";
}
const sigWeapon = n => ownWeapon(n);
// who holds each weapon: the build card it's on, or the resonator it's made for (if you own them and their card names no other)
// worked out once and kept until the current render is done (it used to be rebuilt on every check, ~950 per page switch)
let _wHold = null, _wCnt = null;
function wHolders() {
  if (_wHold) return _wHold;
  const own = ownedRes();
  // Rover's forms are one character in the game, holding one weapon
  const H = {}, put = (w, n) => { const k = nameKey(w); n = /^rover/i.test(n) ? "Rover" : n; (H[k] = H[k] || []).includes(n) || H[k].push(n); };
  own.forEach((y, k) => { const b = BUILDS[k] || BUILDS[nameKey(y.name)], sig = ownWeapon(y.name);
    if (b && b.wpn) put(b.wpn, y.name); else if (sig) put(sig, y.name); });
  _wCnt = {}; collItems().forEach(x => { if (x.weapon) _wCnt[nameKey(x.name)] = (_wCnt[nameKey(x.name)] || 0) + (x.count || 0); });
  setTimeout(() => { _wHold = _wCnt = null; }, 0);
  return (_wHold = H);
}
// the others using weapon w, and whether you have a copy left for resonator n
const wHolderKey = n => /^rover/i.test(n) ? "rover" : nameKey(n);
const wUsers = (w, n) => (wHolders()[nameKey(w)] || []).filter(x => wHolderKey(x) !== wHolderKey(n));
function wFree(w, n) {
  const H = wHolders(), k = nameKey(w), hn = wHolderKey(n);
  return (_wCnt[k] || 0) > (H[k] || []).filter(x => wHolderKey(x) !== hn).length;
}
// why weapon w can't go on resonator n: nobody has it, or every copy is on someone else
function wMissing(w, n) { const u = wUsers(w, n); return u.length && (_wCnt[nameKey(w)] || 0) > 0 ? "used by " + u[0] : "not owned"; }
function recWeapons(n, opts) {
  const m = {}, find = w => (opts.find(o => o[0] && nameKey(o[0]) === nameKey(w)) || [])[0];
  const sig = ownWeapon(n), c = g8Char(n), g = (c && c.wpn) || [];
  if (sig && find(sig)) m[find(sig)] = "Signature";
  g.forEach((w, i) => { const v = find(w); if (v && !m[v]) m[v] = i === 0 ? "Best" : i === 1 ? "Good" : "Alt"; });
  return m;
}
const recEchoes = n => { const c = g8Char(n), out = []; ((c && c.sets) || []).forEach(x => { if (x.e && !out.includes(x.e)) out.push(x.e); }); return out; };

