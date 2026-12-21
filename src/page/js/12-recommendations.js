// ================================================================== recommendations (Build page)
// The build is kept as parts (base stat, % bonus, flat, crit, bonuses) so a weapon or one echo's substats can be taken
// off and put back on, and the damage compared. Damage = total x (1 + element + attack-type bonuses) x average crit.
const WSTAT_KEY = { "Crit. Rate": "cr", "Crit. DMG": "cd", "ATK": "atkP", "HP": "hpP", "DEF": "defP", "Energy Regen": "er" };
function wStats(n) {
  const W = (DATA && DATA.wstats) || {};
  if (!n) return null;
  if (W[n]) return W[n];
  const k = nameKey(n), f = Object.keys(W).find(x => nameKey(x) === k);
  return f ? W[f] : null;
}
const WP_STAT = [[/^(all-)?attribute dmg bonus$/, "elem"], [/^(glacio|fusion|electro|aero|spectro|havoc) dmg bonus$/, "el"], [/^atk$/, "atkP"], [/^(max )?hp$/, "hpP"],
  [/^def$/, "defP"], [/^energy regen$/, "er"], [/^crit rate$/, "cr"], [/^crit dmg$/, "cd"], [/^basic attack( dmg bonus)?$/, "basic"], [/^heavy attack( dmg bonus)?$/, "heavy"],
  [/^resonance skill dmg bonus$/, "skill"], [/^resonance liberation dmg bonus$/, "lib"], [/^healing bonus$/, "heal"]];
// a passive sentence that is only a stat ("Increases ATK by 12%.") -> stat vector; anything with a condition -> null
function wPlain(s, el) {
  s = s.trim().replace(/\.$/, "");
  let m = /^(?:Increases?|Grants?) (.+?) by ([\d.]+)%$/i.exec(s) || /^(.+?) (?:is )?increased by ([\d.]+)%$/i.exec(s), names, val;
  if (m) { names = m[1]; val = +m[2]; }
  else if ((m = /^Grants? ([\d.]+)% (.+)$/i.exec(s))) { names = m[2]; val = +m[1]; }
  else return null;
  const v = {};
  for (const p of names.split(/\s+and\s+/i).map(x => x.trim().toLowerCase())) {
    const hit = WP_STAT.find(([re]) => re.test(p));
    if (!hit || !isFinite(val)) return null;
    if (hit[1] === "el") { if (p.split(" ")[0] === String(el).toLowerCase()) v.elem = (v.elem || 0) + val; }
    else v[hit[1]] = (v[hit[1]] || 0) + val;
  }
  return v;
}
// a weapon at a rank: { atk (base ATK), vec (2nd stat + plain passive), plain [...], cond [...] }
function weaponParts(n, r, el) {
  const w = wStats(n), vec = {}, plain = [], cond = [];
  if (!w) return null;
  if (WSTAT_KEY[w.st] && w.sv) vec[WSTAT_KEY[w.st]] = +w.sv;
  if (w.fx) {
    const txt = w.fx.replace(/\(var(\d)\)/g, (_, i) => { const x = ((w.v || [])[i - 1] || [])[Math.max(0, Math.min(4, r - 1))]; return x != null ? String(parseFloat(x)) : "?"; }).replace(/Crit\. /g, "Crit ");
    txt.split(/(?<=\.)\s+/).forEach(s => {
      if (!s.trim()) return;
      const v = wPlain(s, el);
      if (v) { Object.entries(v).forEach(([k, x]) => vec[k] = (vec[k] || 0) + x); plain.push(s.trim()); } else cond.push(s.trim());
    });
  }
  return { n, q: w.q, atk: +w.atk || 0, st: w.st, sv: +w.sv || 0, vec, plain, cond };
}
const subVec = e => { const v = {}; e.subs.forEach(s => { const x = parseFloat(s.v); if (s.k && x > 0) v[s.k] = (v[s.k] || 0) + x; }); return v; };
const negVec = v => Object.fromEntries(Object.entries(v || {}).map(([k, x]) => [k, -x]));
// the skill tree's once-only stat nodes: a lower and an upper one above Normal Attack, Resonance Skill, Liberation and Intro.
// Stat A sits on the Normal Attack and Intro columns, stat B on Skill and Liberation. Ids are column + 0 (lower) or 1 (upper);
// b.locked lists the ones not unlocked yet (none by default: Lv 90 is assumed)
const TREE_COL = { na: 0, skill: 1, lib: 1, intro: 0 };
const treeOf = name => { const T = ((DATA && DATA.trees) || {})[nameKey(name)]; return Array.isArray(T) && T.length === 2 ? T : null; };
const nodeOn = (b, id) => !(b.locked || []).includes(id);
// the game's skill tree pictures: [path, name] x 11 = Normal Attack, Resonance Skill, Forte Circuit, Liberation, Intro, Inherent 1, Inherent 2, Outro, Tune Break, stat A, stat B
const forteOf = name => { const F = ((DATA && DATA.forte) || {})[nameKey(name)]; return Array.isArray(F) && F.length >= 11 ? F : null; };
// a white game icon drawn in the current colour (so it follows the theme)
const forteSrc = (F, j) => F && F[j] && F[j][0] ? "official/forte/" + String(F[j][0]).split("/").pop() + ".png" : "";
// the game's picture of a resonator's Resonance Chain node i (0 to 5)
const chainSrc = (n, i) => { const A = ((DATA && DATA.chainIcons) || {})[nameKey(n)]; return Array.isArray(A) && A[i] ? "official/forte/" + String(A[i]).split("/").pop() + ".png" : ""; };
const forteIc = (F, j) => { const p = forteSrc(F, j); return p ? `<img class="fi" src="${esc(p)}" alt="" draggable="false">` : ""; };
const treeShort = l => l.replace(/ DMG Bonus$/, " DMG").replace(/^Healing Bonus$/, "Healing");
function treeVec(name, b) {
  const T = treeOf(name), v = {};
  if (T) Object.entries(TREE_COL).forEach(([k, c]) => {
    const [, st, lo, hi] = T[c]; if (!st) return;
    if (nodeOn(b, k + "0")) v[st] = (v[st] || 0) + +lo;
    if (nodeOn(b, k + "1")) v[st] = (v[st] || 0) + +hi;
  });
  return v;
}
// ---- levels. Every character's base HP / ATK / DEF grows the same way, as does every weapon's ATK and 2nd stat (the game's
// own growth tables). A level is written as in the game, "70/80" (level / level cap): Lv 20, 40 ... 80 come before and
// after ascending, and ascending raises the stats.
const LV_CAPS = [20, 40, 50, 60, 70, 80, 90];
const GROW = {   // share of the Lv 90 value at each of the 96 level steps (Lv 1-20, then 20-40, 40-50 ... 80-90, each phase starting just after ascending)
  hp: [0.08,0.08674,0.09348,0.10022,0.10696,0.1137,0.12045,0.12718,0.13393,0.14067,0.14741,0.15415,0.1609,0.16764,0.17438,0.18112,0.18786,0.1946,0.20134,0.20809,0.26142,0.26816,0.2749,0.28164,0.28838,0.29513,0.30187,0.30861,0.31535,0.3221,0.32883,0.33558,0.34232,0.34906,0.3558,0.36254,0.36929,0.37602,0.38277,0.38951,0.39625,0.44958,0.45633,0.46306,0.46981,0.47655,0.48329,0.49003,0.49678,0.50352,0.51026,0.517,0.57034,0.57707,0.58382,0.59056,0.5973,0.60404,0.61078,0.61753,0.62426,0.63101,0.63775,0.69108,0.69782,0.70457,0.7113,0.71805,0.72479,0.73153,0.73827,0.74502,0.75176,0.7585,0.81183,0.81858,0.82531,0.83206,0.8388,0.84554,0.85228,0.85902,0.86576,0.8725,0.87925,0.93258,0.93932,0.94606,0.95281,0.95954,0.96629,0.97303,0.97977,0.98651,0.99326,1],
  atk: [0.08,0.08674,0.09348,0.10022,0.10696,0.1137,0.12045,0.12718,0.13393,0.14067,0.14741,0.15415,0.1609,0.16764,0.17438,0.18112,0.18786,0.1946,0.20134,0.20809,0.26809,0.27482,0.28157,0.28831,0.29506,0.30179,0.30854,0.31528,0.32202,0.32876,0.3355,0.34224,0.34898,0.35573,0.36246,0.36921,0.37595,0.3827,0.38943,0.39618,0.40292,0.46292,0.46966,0.4764,0.48314,0.48988,0.49662,0.50337,0.51011,0.51685,0.52359,0.53034,0.59034,0.59707,0.60382,0.61056,0.6173,0.62404,0.63078,0.63753,0.64426,0.65101,0.65775,0.71775,0.72449,0.73123,0.73798,0.74471,0.75146,0.7582,0.76494,0.77168,0.77842,0.78517,0.82517,0.8319,0.83865,0.84539,0.85213,0.85887,0.86562,0.87235,0.8791,0.88584,0.89258,0.93258,0.93932,0.94606,0.95281,0.95954,0.96629,0.97303,0.97977,0.98651,0.99326,1],
  def: [0.08182,0.08855,0.09529,0.10204,0.10878,0.11552,0.12226,0.129,0.13574,0.14249,0.14923,0.15597,0.16271,0.16945,0.1762,0.18294,0.18968,0.19642,0.20316,0.2099,0.26293,0.26967,0.27642,0.28316,0.2899,0.29664,0.30338,0.31012,0.31687,0.32361,0.33035,0.33709,0.34383,0.35058,0.35732,0.36406,0.3708,0.37754,0.38428,0.39103,0.39777,0.45079,0.45754,0.46428,0.47102,0.47776,0.4845,0.49125,0.49799,0.50473,0.51147,0.51821,0.57124,0.57798,0.58472,0.59146,0.59821,0.60495,0.61169,0.61843,0.62517,0.63192,0.63866,0.69169,0.69843,0.70518,0.71192,0.71866,0.7254,0.73213,0.73888,0.74562,0.75236,0.7591,0.81214,0.81888,0.82562,0.83236,0.8391,0.84585,0.85259,0.85933,0.86607,0.87281,0.87956,0.93258,0.93932,0.94607,0.95281,0.95955,0.96629,0.97303,0.97977,0.98652,0.99326,1],
  watk: [0.08,0.08674,0.09348,0.10022,0.10696,0.1137,0.12044,0.12718,0.13392,0.14066,0.1474,0.15414,0.1609,0.16764,0.17438,0.18112,0.18786,0.1946,0.20134,0.20809,0.26141,0.26815,0.27491,0.28163,0.28839,0.29513,0.30187,0.30861,0.31535,0.32209,0.32883,0.33557,0.34231,0.34906,0.3558,0.36254,0.36929,0.37602,0.38277,0.38951,0.39626,0.44958,0.45632,0.46306,0.4698,0.47654,0.48329,0.49003,0.49678,0.50352,0.51026,0.517,0.57033,0.57707,0.58381,0.59055,0.59729,0.60403,0.61079,0.61753,0.62427,0.63101,0.63775,0.69108,0.69782,0.70456,0.7113,0.71804,0.7248,0.73152,0.73826,0.74502,0.75176,0.7585,0.81183,0.81857,0.82531,0.83205,0.83879,0.84553,0.85227,0.85903,0.86575,0.87251,0.87925,0.93258,0.93932,0.94606,0.9528,0.95954,0.96628,0.97304,0.97976,0.98652,0.99326,1],
  wsub: [0.22222,0.22222,0.22222,0.22222,0.26543,0.26543,0.26543,0.26543,0.26543,0.30864,0.30864,0.30864,0.30864,0.30864,0.35185,0.35185,0.35185,0.35185,0.35185,0.39506,0.39506,0.39506,0.39506,0.39506,0.39506,0.43827,0.43827,0.43827,0.43827,0.43827,0.48148,0.48148,0.48148,0.48148,0.48148,0.52469,0.52469,0.52469,0.52469,0.52469,0.5679,0.5679,0.5679,0.5679,0.5679,0.5679,0.61111,0.61111,0.61111,0.61111,0.61111,0.65432,0.65432,0.65432,0.65432,0.65432,0.65432,0.69753,0.69753,0.69753,0.69753,0.69753,0.74074,0.74074,0.74074,0.74074,0.74074,0.74074,0.78395,0.78395,0.78395,0.78395,0.78395,0.82716,0.82716,0.82716,0.82716,0.82716,0.82716,0.87037,0.87037,0.87037,0.87037,0.87037,0.91358,0.91358,0.91358,0.91358,0.91358,0.91358,0.95679,0.95679,0.95679,0.95679,0.95679,1] };
const LV_OPTS = (() => { const o = []; for (let a = 6; a >= 0; a--) for (let l = LV_CAPS[a]; l >= (a ? LV_CAPS[a - 1] : 1); l--) o.push(l + "/" + LV_CAPS[a]); return o; })();
function lvParse(v) {
  const m = /^(\d+)\/(\d+)$/.exec(v || ""), asc = m ? LV_CAPS.indexOf(+m[2]) : -1;
  if (asc < 0) return { lv: 90, asc: 6, txt: "90/90", i: 95 };
  const from = asc ? LV_CAPS[asc - 1] : 1, lv = Math.max(from, Math.min(LV_CAPS[asc], +m[1]));
  return { lv, asc, txt: lv + "/" + LV_CAPS[asc], i: [0, 20, 41, 52, 63, 74, 85][asc] + lv - from };   // its row in GROW
}
const charLv = v => { const i = lvParse(v).i; return { hp: GROW.hp[i], atk: GROW.atk[i], def: GROW.def[i] }; };   // share of the Lv 90 value
const wpnLv = v => { const i = lvParse(v).i; return { atk: GROW.watk[i], sub: GROW.wsub[i] }; };
// everything a build adds up to, at its levels: the character's base stats, the weapon (its ATK, 2nd stat and the parts of
// its passive that always apply), the echoes, Sonata bonuses that need no condition, and the skill tree's stat nodes
function statParts(name, b, wr, el) {
  const d = defaultKit(name), c = charLv(b.lv), w = wpnLv(b.wlv), W = weaponParts(b.wpn, wr, el);
  const wv = W ? Object.assign({}, W.vec) : {};
  if (W && WSTAT_KEY[W.st] && W.sv) wv[WSTAT_KEY[W.st]] -= W.sv * (1 - w.sub);
  let ev = {};
  b.echoes.forEach(e => { ev = addVec(ev, echoVec(e, el)); });
  const cnt = setCounts(setPieces(b.echoes));
  onTiers(cnt).forEach(([n, t]) => { const v = fxVec((setFx(n) || {})[t] || "", el); if (v) ev = addVec(ev, v); });
  return { d, W, ev, wAtk: W ? W.atk * w.atk : 0, own: { hp: d.hp * c.hp, atk: d.atk * c.atk, def: d.def * c.def }, all: addVec(addVec(ev, wv), treeVec(name, b)) };
}
// the numbers on the character's Attributes screen (the game rounds HP / ATK / DEF down)
function calcStats(name, b, wr, el) {
  const X = statParts(name, b, wr, el), a = X.all, g = k => a[k] || 0, r1 = x => String(+x.toFixed(1)), dn = x => String(Math.floor(x + 1e-6));
  const flat = (k, base) => X.d.known ? dn(base * (1 + g(k + "P") / 100) + g(k + "F")) : "";
  return { hp: flat("hp", X.own.hp), atk: flat("atk", X.own.atk + X.wAtk), def: flat("def", X.own.def),
    er: r1(100 + g("er")), cr: r1(5 + g("cr")), cd: r1(150 + g("cd")), elem: r1(g("elem")), heal: r1(g("heal")),
    skillD: r1(g("skill")), basicD: r1(g("basic")), heavyD: r1(g("heavy")), libD: r1(g("lib")) };
}
function bParts(name, b, kit, wr) {
  const st = kit.stat, R = b.stats || {}, X = statParts(name, b, wr, kit.el), d = X.d, W = X.W, ev = X.ev, all = X.all;
  const own = d.known ? X.own[st] || 0 : 0;
  const P = {
    base: own + (st === "atk" ? X.wAtk : 0), pct: all[st + "P"] || 0, flat: ev[st + "F"] || 0,
    cr: 5 + (all.cr || 0), cd: 150 + (all.cd || 0), er: 100 + (all.er || 0), elem: all.elem || 0, heal: all.heal || 0,
    basic: all.basic || 0, heavy: all.heavy || 0, skill: all.skill || 0, lib: all.lib || 0, real: false, W, own, known: d.known };
  // stats typed in from the game win: they already include the skill tree's bonuses, teammates aside
  const rv = k => R[k] !== "" && R[k] != null && isFinite(parseFloat(R[k])) ? parseFloat(R[k]) : null;
  if (rv(st) != null && P.base > 0) { P.pct = ((rv(st) - P.flat) / P.base - 1) * 100; P.real = true; }
  [["cr", "cr"], ["cd", "cd"], ["er", "er"], ["elem", "elem"], ["heal", "heal"], ["basicD", "basic"], ["heavyD", "heavy"], ["skillD", "skill"], ["libD", "lib"]]
    .forEach(([a, k]) => { if (rv(a) != null) { P[k] = rv(a); P.real = true; } });
  return P;
}
function bMod(P, st, minus, plus, dBase) {
  const Q = Object.assign({}, P), v = addVec(negVec(minus), plus);
  Q.base += dBase || 0; Q.pct += v[st + "P"] || 0; Q.flat += v[st + "F"] || 0;
  ["cr", "cd", "er", "elem", "heal", "basic", "heavy", "skill", "lib"].forEach(k => { Q[k] += v[k] || 0; });
  return Q;
}
function bOut(P, kit) {
  const total = P.base * (1 + P.pct / 100) + P.flat;
  if (kit.role === "heal") return total * (1 + P.heal / 100);
  const sh = [["basic", num(kit.b)], ["heavy", num(kit.h)], ["skill", num(kit.s)], ["lib", num(kit.l)]], sum = sh.reduce((a, x) => a + Math.max(0, x[1]), 0);
  const typed = sum ? sh.reduce((a, x) => a + Math.max(0, x[1]) * P[x[0]], 0) / sum : 0;
  return total * (1 + (P.elem + typed) / 100) * (1 + Math.min(100, Math.max(0, P.cr)) / 100 * (P.cd / 100 - 1));
}
// the typical value of one substat roll (weighted by the tuning odds)
const avgRoll = k => { const r = ROLLS[k], w = rollOdds(k), t = w.reduce((a, x) => a + x, 0); return r.reduce((a, x, i) => a + x * w[i], 0) / t; };
const subLabel = k => /^(atk|hp|def)P$/.test(k) ? STAT_LABEL[k].replace(/ %$/, "%") : STAT_LABEL[k].replace(/ %$/, "").replace(/^Resonance /, "");
// game8 mode: a substat is worth its stars (3 for the top ones) times how rare its roll is (rollCredit); Energy Regen past the goal counts for nothing (only the part of a roll needed to reach it counts)
const maxRoll = k => ROLLS[k][ROLLS[k].length - 1];
function adviseEchoesG8(name, b, kit, P, G) {
  const erGoal = num(kit.er, 0), w = Object.assign({}, G.w);
  // With an Energy Regen goal, ER is graded build-wide: the ER substats share the part of the goal the rest of the build
  // (base, weapon, main stats) leaves (f = needed / all ER substats); the surplus is a dead stat. An echo without ER is
  // never marked down for it, so its grade doesn't move when ER changes on another echo.
  if (erGoal) delete w.er;
  // (b.real: the build's own echoes, when b.echoes are ones graded for it from elsewhere)
  const erSubs = (b.real || b.echoes).reduce((a, e) => a + e.subs.reduce((s, x) => s + (x.k === "er" && parseFloat(x.v) > 0 ? parseFloat(x.v) : 0), 0), 0);
  const erNeed = Math.max(0, erGoal - (P.er - erSubs)), f = erGoal && erSubs ? Math.min(1, erNeed / erSubs) : 0;
  // an echo from elsewhere onto a build with no ER substats: its ER counts as far as the build needs it
  const fOf = v => erSubs ? f : erGoal && erNeed > 0 ? Math.min(1, erNeed / v) : 0;
  // the best five for an echo; with its ER counting, ER takes a place in them as far as it counts (f)
  const ideal = wi => { const t = Object.keys(wi).filter(k => ROLLS[k]).sort((a, c) => wi[c] - wi[a]).slice(0, 5); return { top: t, sum: t.reduce((a, k) => a + wi[k], 0) || 1 }; };
  // a capped substat (Mornye's Crit Rate up to 20%): its rolls count as far as the build needs them to reach the cap;
  // once the rest of the build reaches it, it drops out of the best five
  const crCap = +(G.cap && G.cap.cr) || 0;
  const crSubs = crCap ? (b.real || b.echoes).reduce((a, e) => a + e.subs.reduce((s, x) => s + (x.k === "cr" && parseFloat(x.v) > 0 ? parseFloat(x.v) : 0), 0), 0) : 0;
  const crNeed = crCap ? Math.max(0, crCap - (P.cr - crSubs)) : 0;
  const crOf = v => crSubs ? Math.min(1, crNeed / crSubs) : crNeed > 0 ? Math.min(1, crNeed / v) : 0;
  if (crCap && crNeed <= 0) delete w.cr;
  const base = ideal(w), withEr = erGoal && G.w.er ? ideal(Object.assign({}, w, { er: G.w.er })) : base;
  const val = (k, v) => {   // its stars x how rare a roll it is
    if (!ROLLS[k]) return 0;
    if (k === "er" && erGoal) return (G.w.er || 0) * rollCredit(k, v) * fOf(v);
    if (k === "cr" && crCap) return (G.w.cr || 0) * rollCredit(k, v) * crOf(v);
    return (w[k] || 0) * rollCredit(k, v);
  };
  const r1 = v => +v.toFixed(1);
  const erNote = !erGoal || !erSubs ? "" : `\n\nEnergy Regen: ${name}'s echoes have ${r1(erSubs)}% of it in substats and ${erNeed > 0 ? r1(Math.min(erNeed, erSubs)) + "% of that is needed" : "none of it is needed"} to reach the ${r1(erGoal)}% goal, so each Energy Regen roll counts ${Math.round(f * 100)}%. ${f < 1 ? "The rest is past the goal and does nothing, which is why ER on one echo changes the grade of the others with ER." : ""}`;
  return b.echoes.map((e, i) => {
    const has = e.echo || e.subs.some(s => s.k);
    const subs = e.subs.map((s, j) => { const x = parseFloat(s.v); return !s.k || !(x > 0) ? { j, k: "", v: 0, gain: 0 } : { j, k: s.k, v: x, gain: val(s.k, x) }; });
    const erX = subs.find(x => x.k === "er"), fe = erGoal && erX ? fOf(erX.v) : 0, top = fe >= .5 ? withEr.top : base.top;
    const idSum = base.sum + fe * (withEr.sum - base.sum);
    const sum = subs.reduce((a, x) => a + x.gain, 0), score = Math.max(0, Math.min(1, sum / idSum));
    const erKeep = x => x.k === "er" && erGoal && P.er - x.v < erGoal;   // dropping it would put ER under the goal
    const weak = subs.filter(x => !erKeep(x)).sort((a, c) => a.gain - c.gain)[0];
    let aim = null;
    if (weak) {
      const on = subs.filter(x => x.k && x.j !== weak.j).map(x => x.k);
      Object.keys(w).filter(k => ROLLS[k] && !on.includes(k) && k !== weak.k).forEach(k => {
        const g = w[k] * expCredit(k);
        if (!aim || g > aim.g) aim = { k, g, stars: G.w[k] };
      });
      if (aim && aim.g <= weak.gain) aim = null;
    }
    // main stat: is it one game8 lists for this cost?
    let main = null;
    const opts = (G.mains ? okMains(name, kit.el, e.cost, P, erGoal, e) : []).map(k => k === "el" ? "el:" + kit.el : k)
      .filter(k => MAINS[e.cost].some(m => m[0] === k));
    const erMain = e.main === "er" && erGoal && P.er - num(e.mainV) < erGoal;
    if (opts.length && !opts.includes(e.main) && !erMain) main = { k: opts[0], opts, g8: true };
    const crit = e.subs.some(x => (x.k === "cr" || x.k === "cd") && parseFloat(x.v) > 0) || e.main === "cr" || e.main === "cd";
    return { i, e, has, worth: sum, score, weak, aim, main, crit, ideal: top, g8: true, erNote: erX && !b.real ? erNote : "" };
  });
}
// a grade for each echo of a build: how close its substats come to the best five for this character (their substat
// priority's stars x how rare its roll is, against five top rolls of their five best stats). Crit has the most stars
// for almost every DPS, so it still counts most, but stats they don't use count for nothing. null without substats yet.
const ICON_UP = '<svg class="up" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 19V5M5 12l7-7 7 7"/></svg>';
const LOCK_SVG = '<svg class="lk" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/></svg>';
// grade cut-offs, as % of a perfect echo for them: for a typical DPS, Divine is about 1 echo in 5,000, Godly about the
// top 1% of echoes the game rolls, Great the top 5%, Good the top 20% and Usable the top half
const ECHO_GRADES = [[.8, "Divine", "var(--five)"], [.65, "Godly", "var(--five)"], [.55, "Great", "var(--four)"], [.42, "Good", "var(--three)"], [.3, "Usable", "var(--good)"], [0, "Fodder", "var(--fg-50)"]];
function echoGrades(I, b) {
  const name = I.name, kit = Object.assign({}, EC.kits[nameKey(name)] || defaultKit(name), { el: I.el });
  let fit = null;
  try { fit = adviseEchoes(name, b, kit, bParts(name, b, kit, I.wr)); } catch (e) { }
  return b.echoes.map((q, i) => {
    if (!q.subs.some(x => x.k && parseFloat(x.v) > 0)) return null;
    const x = fit && fit.find(y => y.i === i); if (!x || !isFinite(x.score)) return null;
    const g = ECHO_GRADES.find(t => x.score >= t[0] - 1e-9);
    return [g[1], g[2], x.score, x.erNote || ""];
  });
}
const gradePill = (g, more) => g ? `<span class="sim-grade sm${g[0] === "Divine" ? " dv" : ""}" style="--g:${g[1]}" data-tip="${gPct(g[2])}% of the best substats this echo could have for them${more || ""}${esc(g[3] || "")}">${g[0]}</span>` : "";
// the substats a character wants, with their stars: their guide's priority, or the best five worked out for them
function echoWants(I, b) {
  const kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el }), G = g8Build(I.name), want = {};
  if (G) Object.keys(G.w).forEach(k => { if (ROLLS[k]) want[k] = G.w[k]; });
  else { try { const P = bParts(I.name, b, kit, I.wr); if (P.base > 0) { const A = adviseEchoes(I.name, b, kit, P); ((A[0] && A[0].ideal) || []).forEach((k, j) => { want[k] = Math.max(1, 3 - Math.floor(j / 2)); }); } } catch (er) { } }
  return want;
}
// rarity: 1 in how many tuned echoes rolls values this good or better on all its substats, each on its own published odds
// (crit's included: its high values are rarer than most). It's the same whoever wears it: which stats an echo got doesn't
// count, since any five of the 13 are equally likely. null without substats. (want is no longer used.)
function echoRarity(q, want) {
  const subs = (q && q.subs || []).filter(x => x.k && ROLLS[x.k] && parseFloat(x.v) > 0);
  if (!subs.length) return null;
  let p = 1;
  subs.forEach(x => { const o = rollOdds(x.k), i = rollIdx(x.k, parseFloat(x.v)); p *= o.slice(i).reduce((a, y) => a + y, 0) / o.reduce((a, y) => a + y, 0); });
  return { n: 1 / p, k: subs.length, dc: subs.some(x => x.k === "cr") && subs.some(x => x.k === "cd") };
}
// rarity for one character ("For them"): 1 in how many echoes gets their wanted substats (these exact ones, any five of
// the 13 being equally likely) with rolls this good or better. who = their name for the chip's tooltip. An echo with none
// of them counts 1 in 1. null without substats at all.
const nCk = (n, k) => { let r = 1; for (let i = 1; i <= k; i++) r = r * (n - k + i) / i; return r; };
function echoForOdds(q, want, who) {
  if (!(q && q.subs || []).some(x => x.k && ROLLS[x.k] && parseFloat(x.v) > 0)) return null;
  const subs = q.subs.filter(x => x.k && want && want[x.k] && ROLLS[x.k] && parseFloat(x.v) > 0);
  if (!subs.length) return { n: 1, k: 0, who };
  const N = Math.max(subs.length, subCap(q));   // a lower-level echo has fewer substats
  let p = nCk(13 - subs.length, N - subs.length) / nCk(13, N);   // these stats all on it
  subs.forEach(x => { const o = rollOdds(x.k), i = rollIdx(x.k, parseFloat(x.v)); p *= o.slice(i).reduce((a, y) => a + y, 0) / o.reduce((a, y) => a + y, 0); });
  return { n: 1 / p, k: subs.length, who };
}
const fmtOdds = n => n < 1000 ? String(Math.max(1, Math.round(n))) : n < 1e6 ? (+(n / 1e3).toFixed(n < 1e4 ? 1 : 0)) + "k" : (+(n / 1e6).toFixed(n < 1e7 ? 1 : 0)) + "M";
// rarity tier from 1 in N: each tier is 10x rarer than the one before, and its 3 gems split it in thirds
// (1M = Mythic with 1 gem, 2.2M+ 2 gems, 4.6M+ 3 gems). Under 1 in 100 shows nothing.
const RAR_TIERS = [["Rare", "var(--three)"], ["Very rare", "var(--four)"], ["Epic", "var(--five)"], ["Legendary", "var(--five)"], ["Mythic", "var(--five)"], ["Unreal", "var(--five)"]];
const rarTier = r => {
  if (!r || !(r.n >= 100)) return null;
  const L = Math.log10(r.n), lvl = Math.min(RAR_TIERS.length, Math.floor(L) - 1);
  const pip = lvl === RAR_TIERS.length && L >= RAR_TIERS.length + 2 ? 3 : Math.min(3, Math.floor((L - Math.floor(L)) * 3 + 1e-9) + 1);
  return { name: RAR_TIERS[lvl - 1][0], col: RAR_TIERS[lvl - 1][1], lvl, pip };
};
const RAR_GEM = '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M8 1.2 14.2 8 8 14.8 1.8 8Z" fill="currentColor"/><path d="M8 1.2 11 8 8 14.8 5 8Z" fill="#fff" opacity=".28"/></svg>';
// the rarity chip. r from echoRarity (overall) or echoForOdds (r.who: for that character); r.more is added to its tooltip
const rarChip = (r, tip) => {
  const t = rarTier(r), more = r && r.more || "";
  const what = r && r.who ? (r.k ? `gets ${esc(r.who)}'s ${r.k === 1 ? "wanted substat" : r.k + " wanted substats"} with rolls this good or better` : "") : `rolls values this good or better on ${r && r.k === 1 ? "its substat" : "its " + (r && r.k) + " substats"}`;
  if (!t) return r && r.n > 0 && !tip ? `<span class="ev-rar r0" style="--g:var(--fg-50)" data-tip="${r.who && !r.k ? `Common: none of its substats are ones ${esc(r.who)} wants.` : `Common: about 1 in ${fmtOdds(r.n)} echoes ${what}. Rare starts at 1 in 100.`}${more}"><span class="w">Common</span></span>` : "";
  const pips = [1, 2, 3].map(i => `<i class="${i <= t.pip ? "on" : ""}">${RAR_GEM}</i>`).join("");
  if (tip) return `<span class="ev-rar r${t.lvl}" style="--g:${t.col}" data-tip="${esc(t.name + ", " + t.pip + " of 3 gems. " + tip)}"><span class="pips">${pips}</span><span class="w">${t.name}</span></span>`;
  const how = r.who ? `Only the substats ${esc(r.who)} wants count: getting those exact ones (any five of the 13 are equally likely), and each roll from the game's published odds.`
    : `From the game's published odds, where Crit Rate and Crit DMG have their own. Which stats it got doesn't count: any five are equally likely.`;
  return `<span class="ev-rar r${t.lvl}" style="--g:${t.col}" data-tip="${t.name}, ${t.pip} of 3 gems: about 1 in ${fmtOdds(r.n)} echoes ${what}. ${how}\n\nEach tier is 10 times rarer than the one before, and its gems split it in thirds. It's how lucky the echo is, not how good: the grade is what it's worth to them.${more}"><span class="pips">${pips}</span><span class="w">${t.name}</span></span>`;
};
// the build page's chip: rarity for the one wearing it ("For them"), with the overall odds in its tooltip
const rarChipFor = (q, want, who) => {
  const f = echoForOdds(q, want, who); if (!f) return "";
  const r = echoRarity(q, want);
  return rarChip(Object.assign({}, f, { more: r ? `\n\nOverall (whoever wears it): about 1 in ${fmtOdds(r.n)} echoes rolls values this good or better on ${r.k === 1 ? "its substat" : "its " + r.k + " substats"}.` : "" }));
};
function adviseEchoes(name, b, kit, P) {
  const G = g8Build(name);
  if (G) return adviseEchoesG8(name, b, kit, P, G);
  const st = kit.stat, out0 = bOut(P, kit), erGoal = num(kit.er, 0);
  const list = b.echoes.map((e, i) => {
    const has = e.echo || e.subs.some(s => s.k);
    const sv = subVec(e), P0 = bMod(P, st, sv, {}), o0 = bOut(P0, kit);
    const worth = out0 / o0 - 1;
    // best possible substats for this character on this echo: five top rolls, picked greedily
    let Pi = P0; const pool = SUBS.map(x => x[0]), ideal = [];
    for (let n = 0; n < 5; n++) {
      let best = null, bo = -1;
      pool.forEach(k => { if (ideal.includes(k)) return; const o = bOut(bMod(Pi, st, {}, { [k]: ROLLS[k][ROLLS[k].length - 1] }), kit); if (o > bo) { bo = o; best = k; } });
      ideal.push(best); Pi = bMod(Pi, st, {}, { [best]: ROLLS[best][ROLLS[best].length - 1] });
    }
    const idealWorth = bOut(Pi, kit) / o0 - 1, score = idealWorth > 0 ? Math.max(0, Math.min(1, worth / idealWorth)) : 0;
    // each substat's share; the weakest is the one to reroll (an empty slot first)
    const subs = e.subs.map((s, j) => {
      const x = parseFloat(s.v);
      if (!s.k || !(x > 0)) return { j, k: "", v: 0, gain: 0 };
      return { j, k: s.k, v: x, gain: out0 / bOut(bMod(P, st, { [s.k]: x }, {}), kit) - 1 };
    });
    const erKeep = s => s.k === "er" && erGoal && P.er - s.v < erGoal;   // dropping it would put ER under the goal
    const weak = subs.filter(s => !erKeep(s)).sort((a, b) => a.gain - b.gain)[0];
    let aim = null;
    if (weak) {
      const Pw = bMod(P, st, weak.k ? { [weak.k]: weak.v } : {}, {}), on = e.subs.filter((s, j) => s.k && j !== weak.j).map(s => s.k);
      SUBS.map(x => x[0]).filter(k => !on.includes(k) && k !== weak.k).forEach(k => {
        const g = bOut(bMod(Pw, st, {}, { [k]: avgRoll(k) }), kit) / out0 - 1;
        if (!aim || g > aim.g) aim = { k, g };
      });
    }
    // main stat: would another one for this cost do more?
    let main = null;
    const mOpts = MAINS[e.cost].filter(([k]) => k.indexOf("el:") !== 0 || k === "el:" + kit.el);
    const curV = echoVec({ cost: e.cost, main: e.main, mainV: e.mainV, secV: 0, subs: [] }, kit.el);
    const erMain = e.main === "er" && erGoal && P.er - num(e.mainV) < erGoal;   // it keeps Energy Regen at the goal
    mOpts.forEach(([k, v]) => {
      if (k === e.main || erMain) return;
      const nv = echoVec({ cost: e.cost, main: k, mainV: v, secV: 0, subs: [] }, kit.el);
      const g = bOut(bMod(P, st, curV, nv), kit) / out0 - 1;
      if (g > .01 && (!main || g > main.g)) main = { k, g };
    });
    const crit = e.subs.some(s => (s.k === "cr" || s.k === "cd") && parseFloat(s.v) > 0) || e.main === "cr" || e.main === "cd";
    return { i, e, has, worth, score, weak, aim, main, crit, ideal };
  });
  return list;
}
function adviseWeapons(name, b, kit, P, I) {
  const st = kit.stat, out0 = bOut(P, kit), wType = resWeaponType(name), cur = P.W;
  const curVec = cur ? cur.vec : {}, curAtk = st === "atk" && cur ? cur.atk : 0;
  const owned = collItems().filter(x => x.weapon && x.count > 0);
  const cands = new Map();
  const add = (n, r, own) => { const w = wStats(n), WT = weaponTable()[nameKey(n)]; if (!w || (wType && WT && WT.t && WT.t !== wType)) return; const k = nameKey(n); if (!cands.has(k)) cands.set(k, { n: WT ? WT.n : n, r, own }); };
  if (b.wpn) add(b.wpn, I.wr, true);
  owned.forEach(x => add(x.name, wRank(x), wFree(x.name, name)));
  const d = defaultKit(name);
  if (d.known && d.wpn) add(d.wpn, 1, owned.some(x => nameKey(x.name) === nameKey(d.wpn)) && wFree(d.wpn, name));
  const G = g8Build(name), rank = [];
  if (G) [ownWeapon(name), ...G.wpn].filter(Boolean).forEach(n => { if (!rank.includes(nameKey(n))) rank.push(nameKey(n)); add(n, 1, owned.some(x => nameKey(x.name) === nameKey(n)) && wFree(n, name)); });
  return [...cands.values()].map(c => {
    const W = weaponParts(c.n, c.r, kit.el);
    const Q = bMod(P, st, curVec, W.vec, (st === "atk" ? W.atk : 0) - curAtk);
    return Object.assign(c, { W, gain: bOut(Q, kit) / out0 - 1, cur: !!b.wpn && nameKey(c.n) === nameKey(b.wpn), sig: !!sigWeapon(name) && nameKey(c.n) === nameKey(sigWeapon(name)), g8r: rank.indexOf(nameKey(c.n)) });
  }).sort((a, b) => G ? ((a.g8r < 0 ? 99 : a.g8r) - (b.g8r < 0 ? 99 : b.g8r)) || (b.gain - a.gain) : b.gain - a.gain);
}
// The owned weapon worth switching to, or null. With a build guide its weapon ranking decides (a higher-ranked one you own);
// without one, the damage maths does, but a signature weapon is kept unless the other is clearly better.
function weaponSwitch(Wl, G) {
  const curW = Wl.find(x => x.cur); if (!curW) return null;
  if (G && Wl.some(x => x.g8r >= 0)) {
    const b = Wl.filter(x => x.g8r >= 0).find(x => x.own);
    return b && !b.cur && (curW.g8r < 0 || b.g8r < curW.g8r) ? b : null;
  }
  const b = Wl.find(x => x.own);
  if (!b || b.cur || !(b.gain > .005)) return null;
  return curW.sig && curW.W.cond.length && b.gain < .08 ? null : b;
}
const STAR_G = String.fromCharCode(9733);
const pctS = x => (x >= 0 ? "+" : "") + (x * 100).toFixed(1) + "%";
// what's finished on a build, for the Recommendations checklist and the tick in Collection. sets: the best-rated Sonata
// sets with their main echo worn (null when the guide has none), wpn: the equipped weapon when it's first in the guide's
// ranking, skills: every skill the guide rates at Lv 10 and the whole tree unlocked, eGood: echoes Good or better
const CK_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"><path d="m5.5 12.5 4.2 4.2 8.8-9.4"/></svg>';
function buildStatus(name, b, kit, P, I) {
  const G = g8Build(name), out = { sets: null, wpn: "", wBest: "", skills: false, skLeft: 0, nodes: 0, eN: b.echoes.length, eGood: 0, lv: false, all: false };
  const GS = ((g8Char(name) || {}).sets || []).filter(o => (o.p || []).length).slice(0, 6);
  if (GS.length) {
    const have = setHave(b.echoes);
    const cur = GS.findIndex(o => o.p.every(([n, pc]) => have(n, pc) >= pc));
    const top = cur >= 0 && !GS.some(o => (o.r || 0) > (GS[cur].r || 0)), e = cur >= 0 && GS[cur].e;
    out.sets = top && (!e || b.echoes.some(q => q.echo && nameKey(q.echo) === nameKey(e))) ? GS[cur].p.map(([n, pc]) => { if (have.own(n) >= pc) return `${pc}pc ${n}`; const t = b.echoes.map(q => q.set).filter(Boolean).find(m => nameKey(m) !== nameKey(n) && setFx(m) && setFx(n) && setFx(m)[pc] && setFx(m)[pc] === setFx(n)[pc]); return `${pc}pc ${t || n}`; }).join(" + ") : "";
  }
  try {
    const Wl = adviseWeapons(name, b, kit, P, I), curW = Wl.find(x => x.cur), ranked = G ? Wl.filter(x => x.g8r >= 0) : Wl;
    const top = G && ranked.length ? Wl.find(x => x.g8r === 0) : Wl[0];
    if (top) out.wBest = top.n;
    if (curW && (G && ranked.length ? curW.g8r === 0 : curW === Wl[0])) out.wpn = curW.n;
  } catch (e) { }
  const SP = ((g8Char(name) || {}).skills) || {}, TRa = treeOf(name);
  out.nodes = [0, 1].filter(u => !nodeOn(b, "forte" + u)).length + (TRa ? Object.keys(TREE_COL).reduce((a, k) => a + [0, 1].filter(u => !nodeOn(b, k + u)).length, 0) : 0);
  out.skLeft = SKILLS.filter(([k]) => SP[k] && Math.min(10, +(b.skills || {})[k] || 10) < 10).length;
  out.skills = !out.nodes && !out.skLeft;
  try { const cut = gradeCut("Good") - 1e-9; out.eGood = adviseEchoes(name, b, kit, P).filter(x => x.e.subs.some(q => q.k && parseFloat(q.v) > 0) && x.score >= cut).length; } catch (e) { }
  out.lv = lvParse(b.lv).lv >= 90 && (!b.wpn || lvParse(b.wlv).lv >= 90);
  out.all = out.sets !== "" && !!out.wpn && out.skills && out.eN >= 5 && out.eGood >= out.eN && out.lv;
  return out;
}
// the same for a saved build by its key, worked out again only when the build changes (Collection draws them all)
const bstMemo = new Map();
function buildStatusOf(k) {
  const b = BUILDS[k]; if (!b || !Array.isArray(b.echoes) || b.echoes.length < 5) return null;
  const mk = JSON.stringify(b) + "|" + !!(G8() && G8().chars), m = bstMemo.get(k);
  if (m && m.mk === mk) return m.v;
  let v = null;
  try {
    const I = buildInfoFor(k, b), kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el }), P = bParts(I.name, b, kit, I.wr);
    if (P.base > 0) v = buildStatus(I.name, b, kit, P, I);
  } catch (e) { }
  bstMemo.set(k, { mk, v }); return v;
}
function renderAdvice() {
  const box = $("bdAdvice"); if (!box || !bld.b) return;
  // a checklist item jumps to its part, below the sticky bars
  if (!box.dataset.go) { box.dataset.go = 1; box.addEventListener("click", e => {
    const t = e.target.closest("[data-go]"), h = t && box.querySelector(`[data-sec="${t.dataset.go}"]`); if (!h) return;
    const j = document.querySelector("nav.jump");
    window.scrollTo({ top: Math.max(0, h.getBoundingClientRect().top + scrollY - jumpTop() - ((j && j.offsetHeight) || 0) - 22), behavior: REDUCED ? "auto" : "smooth" });
  }); }
  const b = bld.b, I = buildInfo(), name = I.name, key = nameKey(name);
  const kit = Object.assign({}, EC.kits[key] || defaultKit(name), { el: I.el });
  const d = defaultKit(name), mE = snapMotion(box), G = g8Build(name);
  const head = G ? `<div class="panel-head"><h2 class="hq">Recommendations${qi(`Follows ${name}'s recommended build: substat priority (the stars), the main stat for each echo cost, the weapon ranking${G.er ? " and the " + G.er + "% Energy Regen goal" : ""}.\n\nUses the stats you typed into Stats when there are any. Otherwise they're worked out from the weapon and echoes, without skill-tree stat bonuses.`)}</h2>${G.id ? guideBtn(G) : ""}</div>`
    : `<div class="panel-head"><h2 class="hq">Recommendations${qi(`Estimates from a damage formula: ${SCALE_LABEL[kit.stat]} x (1 + DMG Bonus) x average crit${kit.role === "heal" ? " (healing for healers)" : ""}, with ${name}'s attack-type split from the Echo Swap Checker.\n\n`
    + `Uses the stats you typed into Stats when there are any (most exact). Otherwise they're worked out from the weapon and echoes, without skill-tree stat bonuses.\n\nNot counted: weapon and Sonata effects with a condition (they're listed), and buffs from teammates.`)}</h2></div>`;
  if (!d.known && !EC.kits[key]) { box.innerHTML = head + `<p class="note" style="margin:0">There's no kit data for ${esc(name)} yet, so their stats can't be judged.</p>`; return; }
  const P = bParts(name, b, kit, I.wr);
  if (!(P.base > 0)) { box.innerHTML = head + `<p class="note" style="margin:0">Pick a weapon above to see recommendations.</p>`; return; }
  const filled = b.echoes.filter(e => e.echo || e.subs.some(s => s.k)).length;
  // ---- echoes
  const E = adviseEchoes(name, b, kit, P), withSubs = E.filter(x => x.e.subs.some(s => s.k && parseFloat(s.v) > 0));
  const sorted = withSubs.slice().sort((a, c) => a.score - c.score), worst = sorted[0];
  const bad = sorted.filter(x => x.score < .3);
  const slotName = x => x.e.echo ? esc(x.e.echo) : `Cost ${x.e.cost} echo (slot ${x.i + 1})`;
  const tier = s => s >= .55 ? "good" : s >= .3 ? "mid" : "bad";
  const tips = [];
  // ---- stat goals as tiles: what the build has now against the guide's target, with a bar that fills from where every
  // character starts (100% Energy Regen, 5% Crit Rate, 150% Crit DMG, 0 HP) to the goal
  const erGoal = num(kit.er, 0), GL = (G && G.goals) || {}, crit = kit.role !== "heal" || !!(G && G.crit);
  const R0 = b.stats || {}, typed = k => R0[k] !== "" && R0[k] != null && isFinite(parseFloat(R0[k])) ? parseFloat(R0[k]) : null;
  const CS = calcStats(name, b, I.wr, I.el), flatNow = k => typed(k) != null ? typed(k) : +CS[k] || 0;
  const r1 = v => Math.round(v * 10) / 10;
  let gN = 0, gM = 0;   // goals with a target, and how many are met
  const gTile = (l, v, goal, from, pct, tip, warn) => {
    const fm = x => pct ? r1(x) + "%" : fmt(Math.round(x));
    if (!goal) return `<div class="tile goal"><span class="l">${l}${tip ? qi(tip) : ""}</span><span class="v">${fm(v)}</span>`
      + `<span class="s${warn ? " t-bad" : ""}">${warn || "No set target"}</span></div>`;
    gN++; if (!warn && v >= goal - .05) gM++;
    const f = Math.max(0, Math.min(1, (v - from) / (goal - from))), t = warn ? "bad" : v >= goal - .05 ? "good" : f >= .75 ? "mid" : "bad";
    return `<div class="tile goal"><span class="l">${l}${tip ? qi(tip) : ""}</span><span class="v">${fm(v)}</span>`
      + `<div class="adv-bar ${t}"><i style="width:${(f * 100).toFixed(1)}%"></i></div>`
      + `<span class="s t-${t}">${warn || (v >= goal - .05 ? `Goal ${fm(goal)} met` : `${pct ? r1(goal - v) + "%" : fmt(Math.ceil(goal - v))} short of ${fm(goal)}`)}</span></div>`;
  };
  const src = G ? `${name}'s build guide` : "the goal set under Character";
  const goalT = [];
  if (erGoal) goalT.push(gTile("Energy Regen", P.er, erGoal, 100, true, G && G.er === erGoal && G.erWhy ? `${name}'s build guide aims for ${G.erWhy}` : `${G && G.er === erGoal ? `${name}'s build guide aims` : "The goal set under Character aims"} for ${erGoal}% Energy Regen, so their Liberation is ready every rotation. Energy Regen substats or a 3-cost Energy Regen main stat raise it.`));
  [["hp", "HP"], ["atk", "ATK"], ["def", "DEF"]].forEach(([k, l]) => { if (GL[k]) goalT.push(gTile(l, flatNow(k), GL[k], 0, false, `${name}'s build guide aims for about ${fmt(GL[k])} ${l} (total, as on the Attributes screen). ${l}% substats and main stats, and flat ${l} from 1-cost echoes, raise it.`)); });
  if (crit) {
    const over = P.cr > 100.05 ? "Over 100%: the rest is wasted" : "";
    goalT.push(gTile("Crit Rate", P.cr, GL.cr, 5, true, (GL.cr ? `${name}'s build guide aims for ${GL.cr}% Crit Rate. ` : "") + "Anything over 100% is wasted: swap a Crit Rate roll for Crit DMG then.", over));
    goalT.push(gTile("Crit DMG", P.cd, GL.cd, 150, true, GL.cd ? `${name}'s build guide aims for ${GL.cd}% Crit DMG.` : "Every character starts with 150%. Aim for about twice your Crit Rate (a 1:2 ratio)."));
  }
  // the damage type their guide rates highest among the substats: its DMG Bonus is the one to stack after crit
  const DT = { basic: "Basic Attack", heavy: "Heavy Attack", skill: "Resonance Skill", lib: "Resonance Liberation" };
  const DS = { basic: "Basic Attack", heavy: "Heavy Attack", skill: "Skill", lib: "Liberation" };
  const topT = G && crit ? Object.keys(DT).filter(t => (G.w[t] || 0) >= 2).sort((a, c) => G.w[c] - G.w[a])[0] : null;
  if (topT) goalT.push(`<div class="tile goal"><span class="l">${DS[topT]} DMG${qi(`${name}'s damage is mostly ${DT[topT]}, so ${DT[topT]} DMG Bonus is the damage bonus to stack after crit.`)}</span>`
    + `<span class="v">${r1(P[topT] || 0)}%</span><span class="s">Main damage type</span></div>`);
  setWaste(setCounts(setPieces(b.echoes))).concat(dupWarn(b.echoes)).forEach(w => tips.push(["warn", esc(w)]));
  const lowE = b.echoes.filter(q => q.echo && echoLv(q) < 25);
  if (lowE.length === 1) {
    const q = lowE[0], more = 5 - subCap(q), m25 = mainAt(Object.assign({}, q, { lv: 25 }), q.main);
    tips.push(["lv", `<b>Level ${esc(q.echo)} to +25</b> (it's +${echoLv(q)}): ${more ? `it unlocks ${more === 1 ? "a 5th substat" : more + " more substats"} and ` : ""}its ${esc(subLabel(q.main))} main stat goes from ${q.mainV}% to ${m25}%.`]);
  } else if (lowE.length) tips.push(["lv", `<b>Level ${lowE.map(q => esc(q.echo) + " (+" + echoLv(q) + ")").join(lowE.length > 2 ? ", " : " and ").replace(/, (?=[^,]*$)/, " and ")} to +25</b>: every 5 levels unlocks a substat, and their main stats grow with each level.`]);
  if (filled < 5) tips.push(["info", `${5 - filled} echo slot${5 - filled === 1 ? " is" : "s are"} empty on this card: fill ${5 - filled === 1 ? "it" : "them"} in for the full picture.`]);
  const fix = x => {
    const lines = [];
    if (x.weak) {
      const val = x.weak.k && (x.weak.k.endsWith("F") ? x.weak.v : x.weak.v.toFixed(1) + "%");
      const stars = n => STAR_G.repeat(Math.max(1, n || 1));
      if (x.g8 && x.aim) lines.push(`${x.weak.k ? `Reroll ${subLabel(x.weak.k)} ${val}${G.w[x.weak.k] ? " (" + stars(G.w[x.weak.k]) + ")" : " (not a priority)"}` : "Tune its empty substat slot"} and aim for <b>${subLabel(x.aim.k)}</b> (${stars(x.aim.stars)}).`);
      else if (!x.g8 && x.aim && x.aim.g > 0) lines.push(`${x.weak.k ? `Reroll ${subLabel(x.weak.k)} ${val} (worth ${pctS(x.weak.gain)})` : "Tune its empty substat slot"} and aim for <b>${subLabel(x.aim.k)}</b>: an average roll is about ${pctS(x.aim.g)} ${kit.role === "heal" ? "healing" : "damage"}.`);
    }
    const ml = k => STAT_LABEL[k].replace(/ %$/, "%");
    if (x.main && x.main.g8) lines.push(`Main stat: use <b>${x.main.opts.map(ml).join("</b> or <b>")}</b> on a ${x.e.cost}-cost, not ${ml(x.e.main)}.`);
    else if (x.main) lines.push(`Main stat: <b>${ml(x.main.k)}</b> would beat ${ml(x.e.main)} here (${pctS(x.main.g)}).`);
    const critMatters = G ? Math.max(G.w.cr || 0, G.w.cd || 0) >= 2 : kit.role !== "heal";
    if (critMatters && !x.crit) lines.push(`No Crit Rate or Crit DMG on it: crit stats are at the top of ${name}'s priority.`);
    return lines;
  };
  let lead;
  if (!withSubs.length) lead = `<p class="note" style="margin:0">Add the substats of ${name}'s echoes below to see which ones to improve.</p>`;
  else {
    // all of them together, graded like one echo (the average of their %), with what that means for spending Tuners
    const avg = withSubs.reduce((a, x) => a + x.score, 0) / withSubs.length, g = ECHO_GRADES.find(t => avg >= t[0] - 1e-9);
    const w = slotName(worst), wp = gPct(worst.score) + "%";
    const say = {
      Godly: ["Your echoes are Godly.", `There's nothing left to min-max: even the weakest, ${w}, is at ${wp}.`],
      Great: ["Your echoes are Great.", `No need to spend more Tuners on them. If you want to push further anyway, start with ${w} (${wp}).`],
      Good: ["Your echoes are Good.", `Worth tuning further when you have spare Tuners: start with ${w}, the weakest (${wp}).`],
      Usable: ["Your echoes are only Usable.", `Aim for better substats: ${w} is the first to improve (${wp}).`],
      Fodder: ["Your echoes need work.", `Most of their substats don't help ${name}: replace ${w} first (${wp}).`] }[g[1]];
    const nb = bad.filter(x => x !== worst).length;
    lead = `<p class="adv-lead"><b class="adv-grade" style="--g:${g[1] === "Fodder" ? "var(--bad)" : g[2]}">${say[0]}</b> ${say[1]}`
      + `${nb ? ` <b class="t-bad">${nb === 1 ? "One more echo needs" : nb + " more echoes need"} changing</b> too.` : ""}</p>`;
  }
  const rowHtml = x => {
    const lines = (x === worst || x.score < .3) ? fix(x) : [];
    const xi = echoByName(x.e.echo), si = setIconSrc(x.e.set);
    return `<div class="adv-echo ${x === worst ? "worst" : ""}">
      <button type="button" class="bd-slot ${xi ? "has" : ""}" data-aslot="${x.i}"${echoTip(x.e)} title="Open this echo">${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">${x.e.cost}</span>`}<span class="cost">${x.e.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</button>
      <div class="adv-main"><div class="adv-top"><b>${slotName(x)}</b>${x.score < .3 ? `<span class="adv-tag bad">Change this</span>` : x === worst ? `<span class="adv-tag">Weakest</span>` : ""}
        ${x.g8 ? "" : `<span class="adv-num note">substats worth ${pctS(x.worth)}</span>`}</div>
        <div class="adv-bar ${tier(x.score)}" title="${gPct(x.score)}% of the best substats this echo could have for ${esc(name)} (${x.ideal.map(subLabel).join(", ")})"><i style="width:${(x.score * 100).toFixed(1)}%"></i></div>
        ${lines.length ? `<ul class="adv-list">${lines.map(l => `<li>${l}</li>`).join("")}</ul>` : ""}</div>
      <span class="adv-score t-${tier(x.score)}">${gPct(x.score)}%</span></div>`;
  };
  const echoQi = G ? `Each bar is how close an echo's substats come to the best five for ${name} in their substat priority (${Object.keys(G.w).filter(k => ROLLS[k]).map(k => subLabel(k) + " " + STAR_G.repeat(G.w[k])).join(", ")}). A 3-star stat counts three times a 1-star one, and higher rolls count more.${num(kit.er, 0) ? `\n\nEnergy Regen only counts up to ${num(kit.er, 0)}%: an Energy Regen roll you could lose without dropping under that counts as a dead stat.` : ""}\n\nThe line at the top grades all of them together (the average of their %), with the same grades as the echo cards: Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder.\n\nThe worst echo always gets a tip, even when everything is good: that's where min-maxing pays off most.`
    : null;
  const goalHtml = goalT.length ? `<h3 class="hq" data-sec="goals">Stat goals${qi(`What ${name} has now against the targets in ${src}. Uses the stats you typed into Stats when there are any, otherwise the worked-out ones.`)}</h3><div class="tiles goals">${goalT.join("")}</div>` : "";
  const echoHtml = goalHtml + `<h3 class="hq" data-sec="echoes">Echoes${qi(echoQi || `Each bar is how close an echo's substats come to the best five ${name} could have on it (100% = five top rolls of their most useful stats). "Worth" is how much ${kit.role === "heal" ? "healing" : "damage"} its substats add.\n\nThe line at the top grades all of them together (the average of their %), with the same grades as the echo cards: Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder.\n\nThe worst echo always gets a tip, even when everything is good: that's where min-maxing pays off most.`)}</h3>
    ${lead}${tips.map(([c, t]) => `<p class="note ${c === "warn" ? "warn" : c === "lv" ? "adv-lv" : ""}" style="margin:0 0 8px">${c === "lv" ? ICON_UP + "<span>" + t + "</span>" : t}</p>`).join("")}
    ${withSubs.length ? `<div class="adv-echoes">${sorted.map(rowHtml).join("")}</div>` : ""}`;
  // ---- Sonata sets: the guide's set combinations (best first) against what this card wears, and the main echo that goes with them
  const GS = ((g8Char(name) || {}).sets || []).filter(o => (o.p || []).length).slice(0, 6);
  let setHtml = "";
  if (GS.length) {
    const have = setHave(b.echoes);
    const has = o => o.p.every(([n, pc]) => have(n, pc) >= pc);
    const wears = n => b.echoes.some(q => q.echo && nameKey(q.echo) === nameKey(n));
    const cur = GS.findIndex(has), best = GS[0], anySet = b.echoes.some(q => q.set);
    const txt = o => o.p.map(([n, pc]) => `${pc}pc <b>${esc(n)}</b>`).join(" + ");
    // sets rated the same are equally good (Iuno's Crown of Valor goes with any of four 2pc sets): the place counts the ratings above
    const nth = ["", "2nd", "3rd", "4th", "5th", "6th"], place = cur >= 0 ? new Set(GS.filter(o => (o.r || 0) > (GS[cur].r || 0)).map(o => o.r)).size : -1;
    let sLead = place === 0 ? `<p class="adv-lead"><b class="t-good">These are ${name}'s best Sonata sets</b>: ${txt(GS[cur])}.</p>`
      : place > 0 ? `<p class="adv-lead"><b class="t-mid">This is ${name}'s ${nth[place]} choice of Sonata sets.</b> The best is ${txt(best)}.</p>`
      : `<p class="adv-lead"><b class="t-bad">Use ${txt(best)}</b>: ${anySet ? "the sets on this card aren't one of " + name + "'s recommended ones" : "the best Sonata sets for " + name}.</p>`;
    const aim = cur >= 0 ? GS[cur] : best;
    const twin = cur >= 0 ? GS[cur].p.filter(([n, pc]) => have.own(n) < pc) : [];
    if (twin.length) sLead += `<p class="note" style="margin:-4px 0 12px">${twin.map(([n, pc]) => { const t = (b.echoes.map(q => q.set).filter(Boolean).find(m => nameKey(m) !== nameKey(n) && setFx(m) && setFx(n) && setFx(m)[pc] === setFx(n)[pc])) || "another set"; return `<b>${esc(t)}</b> stands in for ${esc(n)}: their ${pc}-piece bonus is the same`; }).join(". ")}.</p>`;
    if (aim.e && !wears(aim.e)) sLead += `<p class="note" style="margin:-4px 0 12px">Its main echo is <b>${esc(aim.e)}</b>: put it in the first slot, so its Echo Skill is the one you use.</p>`;
    const row = (o, j) => {
      const xe = o.e ? echoByName(o.e) : null;
      const sets = o.p.map(([n, pc]) => { const ic = setIconSrc(n); return `<span class="ss-set">${ic ? `<img src="${esc(ic)}" alt="">` : ""}<small>${pc}pc</small>${esc(n)}</span>`; }).join("");
      const me = o.e ? `<span class="ss-echo${wears(o.e) ? " on" : ""}" data-tip="Main echo${wears(o.e) ? " (on this card)" : ""}">${xe && xe.i ? `<img src="${esc(xe.i)}" alt="">` : ""}<span>${esc(o.e)}</span></span>` : "<span></span>";
      const tag = j === cur ? `<span class="adv-tag">On this card</span>` : `<span class="adv-tag dim">${o.r >= 3 ? "Best" : o.r === 2 ? "Good" : "Alt"}</span>`;
      return `<div class="ss-row${j === cur ? " cur" : ""}"><span class="wl-rank${j === 0 ? " top" : ""}">${j + 1}</span><span class="ss-sets">${sets}</span>${me}${tag}</div>`;
    };
    setHtml = `<h3 class="hq" data-sec="sets" style="margin-top:28px">Sonata sets${qi(`The Sonata set combinations recommended for ${name}, best first, with the main echo that goes with them when there is one. The one this card wears is highlighted.`)}</h3>
      ${sLead}<div class="ss-list">${GS.map(row).join("")}</div>`;
  }
  // ---- weapon
  const Wl = adviseWeapons(name, b, kit, P, I), curW = Wl.find(x => x.cur), best = Wl[0];
  let wLead = "";
  if (!b.wpn) wLead = `<p class="note" style="margin:0 0 12px">No weapon on the card: pick the one ${name} uses so it can be compared.</p>`;
  else if (!curW) wLead = `<p class="note" style="margin:0 0 12px">There are no stats for ${esc(b.wpn)} yet.</p>`;
  else if (G && Wl.some(x => x.g8r >= 0)) {
    const ranked = Wl.filter(x => x.g8r >= 0), top = ranked[0], bestOwned = ranked.find(x => x.own);
    const pos = x => x.g8r === 0 ? "top pick" : "#" + (x.g8r + 1) + " pick";
    if (weaponSwitch(Wl, G)) wLead = `<p class="adv-lead"><b class="t-good">Use ${esc(bestOwned.n)}</b> (R${bestOwned.r}): it's the ${pos(bestOwned)} for ${name}${curW.g8r >= 0 ? `, above ${esc(curW.n)} (${pos(curW)})` : `; ${esc(curW.n)} isn't a recommended one`}.</p>`;
    else if (curW.g8r >= 0) wLead = `<p class="adv-lead"><b class="t-good">${esc(curW.n)} is the best weapon you own for ${name}</b>: the ${pos(curW)}.</p>`;
    else wLead = `<p class="adv-lead"><b class="t-bad">None of your weapons are recommended for ${name}.</b></p>`;
    if (top && !top.own) wLead += `<p class="note" style="margin:-4px 0 12px">The top pick is ${esc(top.n)}${top.sig ? `, made for ${name}` : ""} (${esc(wMissing(top.n, name))}).</p>`;
  }
  else {
    const bestOwned = Wl.find(x => x.own);
    const noun = kit.role === "heal" ? "healing" : "damage";
    // the equipped weapon is the one their builds use and has effects that can't be counted: only a clear win beats it
    const keepSig = curW.sig && curW.W.cond.length && bestOwned && !bestOwned.cur && bestOwned.gain < .08;
    if (keepSig && bestOwned.gain > .005) wLead = `<p class="adv-lead"><b class="t-good">Keep ${esc(curW.n)}.</b> ${esc(bestOwned.n)} is ${pctS(bestOwned.gain)} on plain stats, but ${esc(curW.n)} is made for ${name} and its effects with a condition (not counted here) are usually worth more.</p>`;
    else if (weaponSwitch(Wl, G)) wLead = `<p class="adv-lead"><b class="t-good">Use ${esc(bestOwned.n)}</b> (R${bestOwned.r}): about ${pctS(bestOwned.gain)} ${noun} over ${esc(curW.n)}${bestOwned.W.cond.length || curW.W.cond.length ? ", before effects with a condition" : ""}.</p>`;
    else wLead = `<p class="adv-lead"><b class="t-good">${esc(curW.n)} is the best weapon you own for ${name}</b>${Wl.length > 1 ? "" : ""}.</p>`;
    const sig = Wl.find(x => x.sig && !x.own);
    if (sig) wLead += `<p class="note" style="margin:-4px 0 12px">${esc(sig.n)}, the weapon ${name}'s builds use, would be ${pctS(sig.gain)} at R1 (${esc(wMissing(sig.n, name))})${sig.W.cond.length ? ", before its effects with a condition, which usually make it better still" : ""}.</p>`;
  }
  // one row per weapon: the guide's rank first, then the weapon with its tags under the name, its 2nd stat and the
  // difference against the equipped one
  const wRow = x => {
    const ic = ICONS[x.n], WT = weaponTable()[nameKey(x.n)] || {}, q = +WT.q || 0, stat = x.W.st && x.W.sv ? esc(x.W.st.replace(/\.$/, "")) + " " + x.W.sv + "%" : "&ndash;";
    const tip = `${x.n} R${x.r}: ${x.W.st && x.W.sv ? x.W.st.replace(/\.$/, "") + " " + x.W.sv + "%" : "no 2nd stat"}${x.W.atk ? ", Base ATK " + x.W.atk : ""}.`
      + (x.W.plain.length ? `\n\nCounted: ${x.W.plain.join(" ")}` : "") + (x.W.cond.length ? `\n\nNot counted (has a condition): ${x.W.cond.join(" ")}` : "");
    const tags = (x.sig ? `<span class="adv-tag">Their pick</span>` : "") + (x.cur ? `<span class="adv-tag">Equipped</span>` : "")
      + (x.own ? `<span class="adv-tag dim">R${x.r}</span>` : `<span class="adv-tag dim">${esc(wMissing(x.n, name).replace(/^./, c => c.toUpperCase()))}</span>`);
    const gain = x.cur ? `<span class="muted">&ndash;</span>` : `<span class="${G ? "muted" : x.gain > .005 ? "t-good" : x.gain < -.005 ? "t-bad" : "muted"}">${pctS(x.gain)}</span>`;
    return `<div class="wl-row${x.cur ? " cur" : ""}${x.own ? "" : " off"}">
      ${G ? `<span class="wl-rank${x.g8r === 0 ? " top" : ""}">${x.g8r >= 0 ? x.g8r + 1 : ""}</span>` : ""}
      <span class="wl-ic${q ? " q" + q : ""}">${ic ? `<img src="${esc(ic)}" alt="">` : ""}</span>
      <span class="wl-main"><span class="wl-name">${esc(x.n)}${qi(tip)}</span><span class="wl-tags">${tags}</span></span>
      <span class="wl-stat">${stat}</span><span class="wl-gain">${gain}</span></div>`;
  };
  const wQi = G ? `The recommended weapons for ${name}, best first (their own weapon at the top), then the other weapons you own. The best one you own is the one to use. The % on the right is ${kit.role === "heal" ? "healing" : "damage"} compared with the equipped weapon, from Base ATK, the 2nd stat and effects without a condition. The ranking also counts effects that need a condition, so a top pick can show lower here than it really is. Hover a weapon's "?" for its stats and effects.` : null;
  const ranked = G ? Wl.filter(x => x.g8r >= 0) : Wl, others = G ? Wl.filter(x => x.g8r < 0) : [];
  const wHead = (t, cls) => `<div class="wl-head${cls ? " " + cls : ""}${G ? "" : " norank"}"><span>${t}</span><span class="wl-stat">2nd stat</span><span class="wl-gain">vs equipped</span></div>`;
  const weaponHtml = `<h3 class="hq" data-sec="weapon" style="margin-top:28px">Weapon${qi(wQi || `Weapons you own that ${name} can equip, at the rank your pulls give them, plus the weapon their builds use. The % is ${kit.role === "heal" ? "healing" : "damage"} compared with the equipped one: Base ATK, the 2nd stat and passive effects without a condition. Hover a weapon's "?" for what was and wasn't counted.`)}</h3>
    ${wLead}${Wl.length ? `<div class="wl${G ? "" : " norank"}">${ranked.length ? wHead(G ? "Recommended" : "Weapon") + ranked.map(wRow).join("") : ""}
      ${others.length ? wHead(others.every(x => x.own) ? "Other weapons you own" : "Other weapons", "sub") + others.map(wRow).join("") : ""}</div>` : ""}`;
  // ---- skills: their guide's levelling priority against the levels on this card
  const SP = ((g8Char(name) || {}).skills) || {};
  let skillHtml = "";
  // skill-tree stat nodes still locked on this card, the ones whose stat matters to them first
  const TRa = treeOf(name);
  const lockedI = [0, 1].filter(u => !nodeOn(b, "forte" + u)).map(u => ({ l: "Inherent Skill " + (u + 1), sk: "Forte Circuit", inh: true }));
  const lockedN = lockedI.concat(!TRa ? [] : Object.keys(TREE_COL).flatMap(k => [0, 1].filter(u => !nodeOn(b, k + u)).map(u => {
    const [l, st, lo, hi] = TRa[TREE_COL[k]]; return { l, st, v: u ? +hi : +lo, sk: SKILLS.find(x => x[0] === k)[1] };
  })).sort((a, c) => ((G && G.w[c.st]) || 0) - ((G && G.w[a.st]) || 0) || c.v - a.v));
  const nodeHtml = lockedN.length ? `<p class="adv-lead"${Object.keys(SP).length >= 4 ? ' style="margin-top:14px"' : ""}><b class="t-bad">Unlock</b> ${lockedN.map(n => n.inh ? `<b>${n.l}</b> (on ${n.sk})` : `<b>${n.l} +${n.v}%</b> (above ${n.sk})`).join(lockedN.length > 2 ? ", " : " and ").replace(/, (?=[^,]*$)/, " and ")} on the skill tree: ${lockedI.length ? "one-time unlocks you keep for good" : lockedN.length === 1 ? "a stat bonus you unlock once and keep" : "stat bonuses you unlock once and keep"}.</p>` : "";
  if (Object.keys(SP).length < 4 && nodeHtml) skillHtml = `<h3 class="hq" data-sec="skills" style="margin-top:28px">Skill tree</h3>${nodeHtml}`;
  if (Object.keys(SP).length >= 4) {
    const rows = SKILLS.filter(([k]) => SP[k]).map(([k, l]) => ({ k, l, st: +SP[k], lv: Math.max(1, Math.min(10, +(b.skills || {})[k] || 10)) }))
      .sort((a, c) => c.st - a.st || SKILLS.findIndex(x => x[0] === a.k) - SKILLS.findIndex(x => x[0] === c.k));
    const up = rows.filter(r => r.st >= 4 && r.lv < 10), next = rows.filter(r => r.st === 3 && r.lv < 10);
    const list = l => l.map(r => `<b>${r.l}</b>`).join(l.length > 2 ? ", " : " and ").replace(/, (?=[^,]*$)/, " and ");
    const sLead = up.length ? `<p class="adv-lead"><b class="t-bad">Level up</b> ${list(up)} first: ${up.length === 1 ? "it's" : "they're"} top priority in ${name}'s build guide.</p>`
      : next.length ? `<p class="adv-lead"><b class="t-good">The key skills are maxed.</b> Next up: ${list(next)}.</p>`
      : `<p class="adv-lead"><b class="t-good">Every skill that matters is maxed.</b></p>`;
    const pips = n => `<span class="sk-stars">${STAR_G.repeat(n)}<i>${STAR_G.repeat(5 - n)}</i></span>`;
    skillHtml = `<h3 class="hq" data-sec="skills" style="margin-top:28px">Skill levels${qi(`How much each skill is worth levelling for ${name}, from their build guide: 5 stars first, 1 star last. The levels are the ones set on this card under Skills; change them to match the game.`)}</h3>${sLead}
      <div class="sk-rows">${rows.map(r => `<div class="sk-row"><span class="sk-name">${(p => p ? `<span class="sk-ic">${p}</span>` : "")(forteIc(forteOf(name), SKILLS.findIndex(x => x[0] === r.k)))}${r.l}</span>${pips(r.st)}<span class="sk-lv ${r.lv >= 10 ? "max" : ""}">Lv ${r.lv}<small>/10</small></span>
        <span>${r.lv >= 10 ? `<span class="adv-tag dim">Maxed</span>` : r.st >= 4 ? `<span class="adv-tag bad">Level up</span>` : r.st === 3 ? `<span class="adv-tag">After those</span>` : `<span class="adv-tag dim">Low priority</span>`}</span></div>`).join("")}</div>${nodeHtml}`;
  }
  // ---- levels: a character or weapon under Lv 90 loses more than any echo tuning gets back
  const cL = lvParse(b.lv), wL = lvParse(b.wlv), SL = SCALE_LABEL[kit.stat] || "ATK", lowL = [];
  const less = f => Math.round((1 - f) * 100);
  if (cL.lv < 90) lowL.push(`<b>${esc(name)}</b> (Lv ${cL.txt}, base ${SL} ${less(charLv(b.lv)[kit.stat] || 1)}% lower than at 90)`);
  if (b.wpn && wL.lv < 90) lowL.push(`<b>${esc(b.wpn)}</b> (Lv ${wL.txt}, its ATK ${less(wpnLv(b.wlv).atk)}% and 2nd stat ${less(wpnLv(b.wlv).sub)}% lower)`);
  const lvHtml = lowL.length ? `<p class="adv-lead adv-lv" data-sec="levels">${ICON_UP}<span><b class="t-bad">Level up</b> ${lowL.join(" and ")} to 90 first: that's more than any echo tuning gets back.</span></p>` : "";
  // the checklist up top: what's done and what's left, in the order the parts sit below. A part that's done and has
  // nothing more to say (the best sets, the best weapon, maxed skills) goes, and its item says so
  const st = buildStatus(name, b, kit, P, I);
  const ckItem = (sec, ok, l, sub, go) => { const t = go ? "button" : "span"; return `<${t}${go ? ` type="button" data-go="${sec}"` : ""} class="adv-ck${ok ? " ok" : ""}"><i>${ok ? CK_SVG : ""}</i><span><b>${l}</b><small>${esc(sub)}</small></span></${t}>`; };
  const plural = (n, w) => n + " " + w + (n === 1 ? "" : "s"), chk = [];
  if (lowL.length) chk.push(ckItem("levels", false, "Levels", "Under Lv 90", true));
  if (gN) chk.push(ckItem("goals", gM >= gN, "Stat goals", gM >= gN ? "All met" : `${gM} of ${gN} met`, true));
  if (withSubs.length) chk.push(ckItem("echoes", st.eGood >= st.eN, "Echoes", st.eGood >= st.eN ? "All Good or better" : `${st.eGood} of ${st.eN} Good or better`, true));
  if (st.sets !== null) chk.push(ckItem("sets", !!st.sets, "Sonata sets", st.sets || "Not the best yet", !st.sets));
  const wSw = weaponSwitch(Wl, G);   // a better one they could wear right now
  if (curW) chk.push(ckItem("weapon", !!st.wpn, "Weapon", st.wpn || (wSw ? "Switch to " + wSw.n : st.wBest ? `Best is ${st.wBest} (${wMissing(st.wBest, name)})` : "Not the best yet"), !st.wpn));
  if (skillHtml || st.skills) chk.push(ckItem("skills", st.skills, "Skills", st.skills ? "Maxed, tree unlocked"
    : [st.skLeft ? plural(st.skLeft, "skill") + " to level" : "", st.nodes ? plural(st.nodes, "node") + " locked" : ""].filter(Boolean).join(", "), !st.skills && !!skillHtml));
  const chkHtml = chk.length > 1 ? `<div class="adv-chk">${chk.join("")}</div>` : "";
  const html = head + (P.real ? "" : `<p class="note" style="margin:-16px 0 16px">Worked out from the card's weapon and echoes. Type ${name}'s stats into Stats above for exact numbers.</p>`) + chkHtml + lvHtml + echoHtml + (st.sets ? "" : setHtml) + (st.wpn ? "" : weaponHtml) + (st.skills ? "" : skillHtml);
  if (box.dataset.k !== key) { box.dataset.k = key; setH(box, html); popIn(box.querySelectorAll(".adv-ck, .adv-echo, .ss-row, .wl-row, .sk-row")); }
  else if (!sameH(box, html)) { setH(box, html); playMotion(box, mE); }
}
function renderBuild() {
  if (!DATA) return;   // drawn again once data.js has loaded
  const items = collItems(), it = bldItem(items);
  if (!bld.b) {
    bld.b = BUILDS[bld.key];
    if (!bld.b) { bld.b = newBuild(roverName(bld.key) || (it ? it.name : bld.key)); bld.b.echoes = bld.b.echoes.map(q => Object.assign(bldEcho(q.cost), { set: "" })); }
  }
  const b = bld.b, I = buildInfo();
  pageBg();
  $("bdTitle").textContent = I.name;
  // their splash art behind the title; 4-stars have a poster, Rover a portrait
  const hA = artsOf(I.name), hB = bigArt(I.name), hS = hA.sp || hB.src, hK = hS + "|" + I.el, hE = $("bdArt");
  if (hE.dataset.k !== hK) {
    hE.dataset.k = hK; $("bdHead").style.setProperty("--ec", EL_COLOR[I.el] || "var(--primary)");
    hE.innerHTML = (hS ? `<img class="${hA.sp ? "sp" : "po " + hB.c}" style="${spF(I.name)}" src="${esc(hS)}" alt="">` : "") + (hA.po || hA.sp ? gvBtn(I.name) : "");
    artColors(I.name).then(P => {   // until then (or if their pictures can't be read) it's the element colour
      if (!P || hE.dataset.k !== hK || hE.querySelector(".bh-gr")) return;
      const g = document.createElement("i"); g.className = "bh-gr"; P.forEach((c, i) => g.style.setProperty("--g" + (i + 1), c)); hE.prepend(g);
      $("bdHead").style.setProperty("--ec", P[0]);   // the thin border
    });
  }
  olShareBtn();
  // Rover: which element this build is for, and the look used on the card
  const rv = roverName(bld.key), mR = snapMotion($("bdRover"));
  $("bdRover").innerHTML = rv ? `<div class="pills">${roverEls().map(e => `<button class="pill${roverKey(e) === bld.key ? " on" : ""}" data-rel="${roverKey(e)}">${typeIcon(e) ? `<span class="cf-ic" style="--m:url(&quot;${esc(typeIcon(e))}&quot;)"><img src="${esc(typeIcon(e))}" alt=""></span>` : `<i class="el-dot" style="background:${EL_COLOR[e] || "var(--fg-50)"}"></i>`}${e}</button>`).join("")}</div>
    <div class="pills">${[["f", "Female"], ["m", "Male"]].map(([v, l]) => `<button class="pill${roverLook() === v ? " on" : ""}" data-rlook="${v}">${l}</button>`).join("")}${qi("Each element of Rover has its own build. The look is the picture used for Rover everywhere in the app, and on the build card.")}</div>` : "";
  $("bdRover").hidden = !rv; playMotion($("bdRover"), mR);
  // their Resonance Chain, the same setting as in Collection
  const chI = items.find(x => x.k === bld.key && !x.weapon);
  $("bdChain").innerHTML = chI ? `<span class="bd-chl">Resonance Chain${qi("The same as in Collection: set it here or there. Point at a step for that chain's effect. The advice and damage on this page count it.")}</span>${chSteps(chI, true)}` : "";
  $("bdChain").hidden = !chI;
  const TR = treeOf(I.name), FT = forteOf(I.name);
  // the skill tree as the game draws it: each skill at the bottom, its lower node above, the upper node on top.
  // Forte Circuit's two diamonds are the inherent skills; the others are stat bonuses
  const tNode = (k, u, l) => {
    const id = k + u, on = nodeOn(b, id), forte = k === "forte";
    if (!forte && !TR) return "";
    const st = forte ? null : TR[TREE_COL[k]], name = forte ? "Inherent" : treeShort(st[0]), val = forte ? "Skill " + (u + 1) : "+" + (u ? st[3] : st[2]) + "%";
    const full = forte ? "Inherent Skill " + (u + 1) : st[0] + " " + val;
    const ic = forteIc(FT, forte ? 5 + u : 9 + TREE_COL[k]), tip = forte && ic && FT[5 + u][1] ? full + ": " + FT[5 + u][1] : full;
    return `<button type="button" class="st-node${forte ? " dia" : ""}${on ? " on" : ""}${ic ? " ic" : ""}" data-node="${id}" aria-pressed="${on}" aria-label="${esc(full)}, ${esc(l)} column"${ic ? ` data-tip="${esc(tip + (on ? "" : " (not unlocked)"))}"` : ""}><i>${ic}</i>${ic ? "" : `<span>${esc(name)}</span><b>${val}</b>`}</button><span class="st-lk"></span>`;
  };
  const LINK = { na: 6, skill: 18, forte: 30, lib: 18, intro: 6 };
  // character panel: element, weapon, rank, skill levels
  // only the weapons of the type they can equip, best rarity first
  const wType = resWeaponType(I.name);
  const weapons = Object.values(weaponTable()).filter(w => !wType || !w.t || w.t === wType)
    .sort((x, y) => (y.q - x.q) || x.n.localeCompare(y.n)).map(w => [w.n, w.n + (w.q ? " (" + w.q + STAR + ")" : "")]);
  const same = b.wpn && weapons.find(w => nameKey(w[0]) === nameKey(b.wpn));
  const WREC = recWeapons(I.name, weapons);   // signature, then game8's picks
  if (same) b.wpn = same[0]; else if (b.wpn) weapons.unshift([b.wpn, b.wpn]);
  const plural = { Broadblade: "Broadblades", Sword: "Swords", Rectifier: "Rectifiers" };
  const wHelp = (wType ? `Only ${plural[wType] || wType} are listed: the weapons ${I.name} can equip. ` : "") + "Levels are written as in the game: 70/80 is level 70 of 80. Lv 20, 40 ... 80 come twice, before and after ascending. The rank starts from how many copies of the weapon you've pulled; change it if you got more elsewhere.";
  $("bdChar").innerHTML = `<div class="panel-head"><h2 class="hq">Weapon &amp; skills${qi(wHelp)}</h2></div>
    <div class="form" style="margin-bottom:20px">
      <div class="field"><span>Level</span>${bSel("lv", LV_OPTS.map(v => [v, "Lv. " + v]), I.lv, { search: true })}</div>
      ${rv ? "" : `<div class="field"><span>Element</span>${bSel("el", ELEMENTS.map(e => [e, e]), I.el, { icon: typeIcon })}</div>`}
      <div class="field" style="grid-column:1/-1"><span>${wType ? "Weapon (" + wType + ")" : "Weapon"}</span>${bSel("wpn", recFirst([["", "None"], ...weapons], WREC), b.wpn, { search: true, rec: WREC })}</div>
      ${b.wpn ? `<div class="field"><span>Weapon level</span>${bSel("wlv", LV_OPTS.map(v => [v, "Lv. " + v]), I.wlv, { search: true })}</div>` : ""}
      <div class="field"><span>Rank</span>${bSel("wr", [1, 2, 3, 4, 5].map(r => [String(r), "R" + r + (r === I.autoR && !b.wr && I.fromPulls ? " (from your Collection)" : "")]), String(I.wr))}</div>
    </div>
    <h3 class="hq">Skill levels${qi("Laid out like the game's skill tree. Set each skill's level with - and +. The nodes above a skill are unlocked only once: they count as unlocked, so click any you haven't got yet to turn them off, and the stats and tips leave them out. The upper node needs the one below it.")}</h3>
    <div class="st-wrap${FT ? " gm" : ""}"><div class="stree">${SKILLS.map(([k, l, sh], j) => { const lv = b.skills[k] || 10, sic = forteIc(FT, j); return `<div class="st-col" style="--lk:${LINK[k]}px">${tNode(k, 1, l)}${tNode(k, 0, l)}
      <div class="st-skill">${sic ? `<span class="st-sk" data-tip="${esc(l + (FT[j][1] ? ": " + FT[j][1] : ""))}">${sic}</span>` : ""}<span class="st-name" title="${esc(l)}"><span class="lg">${l}</span><span class="sm">${sh}</span></span><div class="step">
      <button type="button" data-step="${k}" data-d="-1" aria-label="Lower ${esc(l)}"${lv <= 1 ? " disabled" : ""}>&minus;</button><input class="step-n" type="text" inputmode="numeric" maxlength="2" autocomplete="off" value="${lv}" data-skn="${k}" aria-label="${esc(l)} level (1 to 10)">
      <button type="button" data-step="${k}" data-d="1" aria-label="Raise ${esc(l)}"${lv >= 10 ? " disabled" : ""}>+</button></div></div></div>`; }).join("")}</div>
    ${FT ? `<div class="st-ex">${[[7, "Outro Skill"], [8, "Tune Break"]].filter(([j]) => FT[j] && FT[j][0]).map(([j, l]) => `<span class="st-exi" data-tip="${esc(l + (FT[j][1] && FT[j][1] !== l ? ": " + FT[j][1] : ""))}"><span class="st-sk sm">${forteIc(FT, j)}</span><small>${l}</small></span>`).join("")}</div>` : ""}</div>`;
  // stats panel (optional, from the Attributes screen)
  const S = b.stats || (b.stats = {});
  const typed = Object.values(S).some(v => v !== "" && v != null);
  $("bdStats").innerHTML = `<div class="panel-head"><h2 class="hq">Stats${qi("Worked out from the levels, weapon, echoes, Sonata bonuses and skill tree, and shown in grey. HP, ATK and DEF can be 1 or 2 off from the game.\n\nThe game also counts a few things this can't know: resonance chains, some characters' own bonuses, and set or weapon effects that need a condition (like Dream of the Lost's Crit Rate). If a number doesn't match the character's Attributes screen, type the game's number: typed numbers are used instead, on the card and for the tips.")}</h2>
    ${typed ? `<button class="btn-sm" data-stats-calc>Use worked-out stats</button>` : ""}</div>
    <div class="form">${bInput("stats.hp", "HP", S.hp)}${bInput("stats.atk", "ATK", S.atk)}${bInput("stats.def", "DEF", S.def)}${bInput("stats.er", "Energy Regen %", S.er)}
      ${bInput("stats.cr", "Crit Rate %", S.cr)}${bInput("stats.cd", "Crit DMG %", S.cd)}${bInput("stats.elem", I.el + " DMG Bonus %", S.elem)}${bInput("stats.heal", "Healing Bonus %", S.heal)}
      ${bInput("stats.skillD", "Res. Skill DMG %", S.skillD)}${bInput("stats.basicD", "Basic Attack DMG %", S.basicD)}${bInput("stats.heavyD", "Heavy Attack DMG %", S.heavyD)}${bInput("stats.libD", "Liberation DMG %", S.libD)}</div>`;
  statHints();
  // the five echoes: a row of round slots, and the editor of the selected one below
  const sel = bld.slot = Math.max(0, Math.min(4, bld.slot | 0));
  const e = b.echoes[sel], x = echoByName(e.echo), p = "echoes." + sel, sec = SECOND[e.cost];
  const setLabel = ([n, pc]) => [n, n + (pc === 3 ? " (3-piece)" : pc === 1 ? " (1-piece)" : "")];
  const REC = recSets(I.name);   // game8's picks for them go first
  const RM = recMainMap(I.name, I.el, e.cost);   // and the recommended main stats
  // with an echo picked, only the sets it can roll
  const setOpts = [["", "No set"], ...SONATAS.filter(([n]) => !x || !(x.s || []).length || x.s.includes(n) || n === e.set).map(setLabel)];
  const sets = setSummary(b.echoes), cvAll = b.echoes.reduce((a, q) => a + echoCV(q), 0), GR = echoGrades(I, b);
  const slots = b.echoes.map((q, i) => {
    const xi = echoByName(q.echo), si = setIconSrc(q.set), done = q.echo && q.set && q.subs.slice(0, subCap(q)).every(s => s.k && s.v !== "" && s.v != null);
    return `<div class="bd-slotw ${i === sel ? "on" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${i === sel ? "on" : ""}" data-slot="${i}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo " + (i + 1)) + (q.set ? DOT + q.set : ""))}">
      ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">+</span>`}<span class="cost">${q.cost}</span>
      ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}${done ? "" : `<i class="todo"></i>`}</button><span>CV ${echoCV(q).toFixed(1)}</span>${gradePill(GR[i]) || `<span class="sim-grade sm none">-</span>`}</div>`;
  }).join("");
  const summary = sets.map(s => s.on + "pc " + s.n).join(DOT);
  // View or Edit (the last one picked; View to start with)
  const view = !bld.edit;
  const modeHtml = `<div class="pills ev-mode">${[["view", "View"], ["edit", "Edit"]].map(([v, l]) => `<button type="button" class="pill${(v === "view") === view ? " on" : ""}" data-emode="${v}">${l}</button>`).join("")}</div>`;
  let cards = "";
  if (view) {
    // the substats this character wants, with their stars: their guide's priority, or the best five worked out for them
    const GE = g8Build(I.name), want = echoWants(I, b);
    // how rare a substat's roll is (0 the most common .. 3 rare), as in the Tuning Simulator
    const tierOf = (k, v) => { const R = ROLLS[k]; if (!R || !(v > 0)) return 0; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return simTier({ k, i: bi, L: R.length }); };
    const fv = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
    let kitE = null, PE = null;
    try { kitE = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el }); PE = bParts(I.name, b, kitE, I.wr); } catch (er) { }
    const mainsFor = q => GE && GE.mains ? okMains(I.name, I.el, +q.cost, PE, num(kitE && kitE.er, 0), q) : null;
    cards = b.echoes.map((q, i) => {
      const xi = echoByName(q.echo), si = setIconSrc(q.set);
      if (!q.echo && !q.subs.some(x => x.k)) return `<div class="ev-card empty" role="button" tabindex="0" data-eedit="${i}"><span class="plus">+</span><span>Add a ${q.cost}-cost echo</span></div>`;
      const M = mainsFor(q), mk = q.main;
      const mCls = M && M.length ? (M.includes(mk) ? " want" : " off") : "";
      const subs = q.subs.map((x, j) => {
        if (j >= subCap(q)) return `<li class="ev-sub none lock"><span class="k">${LOCK_SVG}Unlocks at +${(j + 1) * 5}</span></li>`;
        if (!x.k) return `<li class="ev-sub none"><span class="k">Empty</span></li>`;
        const w = want[x.k] || 0, has = x.v !== "" && x.v != null;
        return `<li class="ev-sub${w ? " want" : ""}"><span class="k"><span class="kl">${esc(subLabel(x.k))}</span>${w ? `<i class="ev-st">${STAR_G.repeat(w)}</i>` : ""}</span><span class="v t${tierOf(x.k, num(x.v))}">${has ? fv(x.k, x.v) : "-"}</span></li>`;
      }).join("");
      const nW = q.subs.filter(x => x.k && want[x.k]).length;
      const rt = rarTier(echoForOdds(q, want, I.name));
      return `<div class="ev-card${rt && rt.lvl >= 5 ? " my" : rt && rt.lvl >= 4 ? " ur" : ""}" role="button" tabindex="0" data-eedit="${i}" title="Edit this echo">
        <div class="ev-head"><span class="bd-slot ${xi ? "has" : ""}">${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">+</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>
          <span class="ev-name"><b>${esc(xi ? xi.n : "No echo picked")}</b><span>${esc(q.set || "No Sonata set")}</span></span>${echoLv(q) < 25 ? `<span class="ev-lv" data-tip="Level +${echoLv(q)}: ${subCap(q)} of 5 substats unlocked">+${echoLv(q)}</span>` : ""}</div>
        <div class="ev-main${mCls}"><span>${esc(STAT_LABEL[q.main] ? subLabel(q.main) : "Main stat")}</span><b>${q.mainV !== "" && q.mainV != null ? (+num(q.mainV).toFixed(1)) + "%" : "-"}</b></div>
        <div class="ev-main sec"><span>${esc(STAT_LABEL[SECOND[q.cost][0]])}</span><span>${fmt(secAt(q))}</span></div>
        <ul class="ev-subs">${subs}</ul>
        <div class="ev-foot">${GR[i] ? `${gradePill(GR[i], `${DOT}Crit Value ${echoCV(q).toFixed(1)}${Object.keys(want).length ? DOT + nW + " of 5 substats wanted" : ""}`)}<span class="ev-pct">${gPct(GR[i][2])}%</span>` : `<span class="ev-pct">No substats yet</span>`}${rarChipFor(q, want, I.name)}</div>
      </div>`;
    }).join("");
  }
  $("bdEchoes").innerHTML = `<div class="panel">
    <div class="panel-head"><h2 class="hq">Echoes${qi((view ? "Click an echo to edit it. Highlighted substats are the ones " + I.name + " wants (their stars are its place in the substat priority), and a value's colour shows how rare that roll is: gold for 1 in 10 or rarer, purple for 1 in 3 or rarer (from the game's published odds). A red main stat isn't the recommended one for that cost.\n\n" : "Click a slot to edit that echo. A dot on a slot means it still misses its echo, Sonata set or a substat. ") + "Set each echo's level in Edit: a substat unlocks every 5 levels, and the main stat values follow the level.\n\nThe grade badge is how close an echo's substats come to the best five for this character: each substat counts its stars in their priority times how rare its roll is (the lowest value counts half, the top one fully, from the game's published odds), against five top rolls of their five best stats. Divine is 80% or more (about 1 echo in 5,000 for a typical DPS), Godly 65% (about 1 in 100), Great 55% (1 in 20), Good 42% (1 in 5), Usable 30%, below that Fodder. Crit has the most stars for almost every DPS so it counts most, but a stat they don't use counts for nothing: double crit with three dead stats is Good at best. Hover a badge for its Crit Value and how many of its substats they want.\n\nThe gems are how lucky the echo is for " + I.name + ": about how many echoes it takes to get the substats they want, rolled this well (only those count). Hover it for the overall odds, the same whoever wears it. Rare is 1 in 100 or rarer, then each tier is 10 times rarer: Very rare 1 in 1,000, Epic 10,000, Legendary 100,000, Mythic 1 million, Unreal 10 million. Its 1 to 3 gems split a tier in thirds, so a 1 in 3M Mythic has 2 gems and a 1 in 1M one has 1. Hover it for the exact odds. A rare echo isn't always a better one: three of their stats at top rolls can be rarer than five average ones, while the grade is how close it comes to their best five.")}</h2>
      <div class="ev-right"><span class="note">${esc(summary || "No set bonus yet")}${DOT}Crit Value ${cvAll.toFixed(1)}${DOT}<span class="cost-tot ${costSum(b.echoes) > COST_MAX ? "over" : ""}">Cost ${costSum(b.echoes)}/${COST_MAX}</span></span>${view ? "" : `<button class="btn-sm ei-open" data-eiopen="build" data-tip="Fill the selected slot from a screenshot of the echo in the game">${EI_CAM}From screenshot</button>`}${modeHtml}</div></div>
    ${view ? "" : `<div class="bd-slots">${slots}</div>`}
    ${costSum(b.echoes) > COST_MAX ? `<p class="note warn" style="margin:0 0 12px">These echoes cost ${costSum(b.echoes)}, over the ${COST_MAX} the game allows. Swap one for a cheaper echo.</p>` : ""}
    ${setWaste(setCounts(setPieces(b.echoes))).concat(dupWarn(b.echoes)).map(w => `<p class="note warn" style="margin:0 0 12px">${esc(w)}</p>`).join("")}
    ${view ? `<div class="ev-grid">${cards}</div>` : `<div class="bd-edit">
      <div class="bd-left">
        <button type="button" class="bd-pick ${x ? "has" : ""}" data-pick="${sel}" title="${x ? "Change echo" : "Select echo"}">${x && x.i ? `<img src="${esc(x.i)}" alt="">` : `<span class="plus">+</span>`}</button>
        <div class="bd-ename">${x ? esc(x.n) : "Select Echo"}</div>
        ${x ? `<span class="note">Cost ${e.cost}</span>` : `<div class="field"><span>Cost</span>${bSel(p + ".cost", [[4, "Cost 4"], [3, "Cost 3"], [1, "Cost 1"]].filter(([c]) => c === +e.cost || c <= costRoom(b, sel)), e.cost)}</div>`}
        <div class="field"><span class="hq">Level${qi("The echo's level in the game. A substat unlocks every 5 levels: +5, +10, +15, +20 and +25. The main stat values follow the level.")}</span>${bSel(p + ".lv", ECHO_LV_OPTS, String(echoLv(e)))}</div>
        <div class="field"><span>Sonata</span>${bSel(p + ".set", recFirst(setOpts, REC), e.set || "", { search: true, icon: setIconSrc, rec: REC })}</div>
        <button class="btn-sm" data-bclear="${sel}" style="margin-top:8px">Clear echo</button>
      </div>
      <div>
        <h3>Main stat</h3>
        <div class="erow">${bSel(p + ".main", recFirst(MAINS[e.cost].map(([k]) => [k, STAT_LABEL[k]]), RM), e.main, { search: true, rec: RM })}${mainBox(e)}</div>
        <div class="erow"><span class="fixed">${STAT_LABEL[sec[0]]}</span><span class="fixv" data-tip="Set by the echo's cost and level">${fmt(secAt(e))}</span></div>
        <h3 class="bd-subh" style="margin-top:16px">Substats${gradePill(GR[sel])}${rarChipFor(e, echoWants(I, b), I.name)}</h3>
        ${e.subs.map((s, j) => j >= subCap(e) ? `<div class="erow"><div class="sub-lock">${LOCK_SVG}<span>Unlocks at +${(j + 1) * 5}</span></div></div>`
          : `<div class="erow">${bSel(`${p}.subs.${j}.k`, subOptsFor(e, j), s.k, { search: true })}${bSel(`${p}.subs.${j}.v`, rollOpts(s.k, s.v), s.v === "" || s.v == null ? "" : String(num(s.v)))}</div>`).join("")}
      </div>
    </div>`}</div>`;
  if (bld.flash != null) {
    const c = view ? $("bdEchoes").querySelector(`[data-eedit="${bld.flash}"]`) : $("bdEchoes");
    bld.flash = null;
    if (c) setTimeout(() => { c.scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "center" }); if (view) replayClass(c, "flash"); }, 120);
  }
  drawBuild(); renderAdvice();
}

// ---------- echo picker: a grid of echo pictures grouped by cost, filtered by Sonata set and name
const ep = { slot: 0, set: "", q: "", bag: false, fresh: false };
// it opens from the build page and the Echoes page's Bag, so it lives on the page itself (not inside the hidden build page)
document.body.appendChild($("epModal"));
function openEchoPicker(i, inBag) {
  ep.bag = !!inBag; ep.fresh = false;   // a build's slot, or an echo in the bag
  const L = ep.bag ? BAG : bld.b.echoes, cnt = {};
  if (!ep.bag) L.forEach(q => { if (q.set) cnt[q.set] = (cnt[q.set] || 0) + 1; });
  // start on this slot's set, else the set most of the other echoes use
  ep.slot = i; ep.q = "";
  // (nothing picked yet: game8's best set for them)
  const REC = ep.bag ? {} : recSets(buildInfo().name);
  ep.set = L[i].set || (Object.entries(cnt).sort((a, c) => c[1] - a[1])[0] || [""])[0] || Object.keys(REC)[0] || "";
  $("epFind").value = "";
  $("epSetBox").innerHTML = csel('id="epSet"', recFirst([["", "All Sonatas"], ...SONATAS.map(([n]) => [n, n])], REC), ep.set, { search: true, icon: setIconSrc, rec: REC });
  renderEchoPicker();
  $("epModal").classList.remove("closing");
  $("epModal").hidden = false; document.body.classList.add("noscroll");
  popIn($("epBody").querySelectorAll(".ep-tile"), $("epBody"));
  setTimeout(() => $("epFind").focus(), 0);
}
function renderEchoPicker() {
  const q = ep.q.trim().toLowerCase(), cur = ((ep.bag ? BAG : bld.b.echoes)[ep.slot] || {}).echo;
  const list = echoList().filter(x => (!ep.set || (x.s || []).includes(ep.set)) && (!q || x.n.toLowerCase().includes(q)));
  const recN = ep.bag ? [] : recEchoes(buildInfo().name), recL = recN.map(n => list.find(x => x.n === n)).filter(Boolean);
  const room = ep.bag ? COST_MAX : costRoom(bld.b, ep.slot), over = x => x.c > room && x.n !== cur;
  const tile = x => `<button type="button" class="ep-tile ${x.n === cur ? "on" : ""}" data-echo="${esc(x.n)}"${over(x) ? ` disabled title="Over the ${COST_MAX} cost limit"` : ""}><span class="ep-pic">${x.i ? `<img src="${esc(x.i)}" alt="" loading="lazy">` : ""}</span>${esc(x.n)}</button>`;
  $("epBody").innerHTML = (recL.length ? `<div class="ep-rec"><h3>Recommended main echo</h3><div class="ep-grid">${recL.map(tile).join("")}</div></div>` : "") + [4, 3, 1].map(c => {
    const xs = list.filter(x => x.c === c);
    return xs.length ? `<h3 class="${c > room ? "ep-over" : ""}">Cost ${c}${c > room ? `<span class="note">would go over ${COST_MAX} cost</span>` : ""}</h3><div class="ep-grid">${xs.map(x => `<button type="button" class="ep-tile ${x.n === cur ? "on" : ""}" data-echo="${esc(x.n)}"${over(x) ? ` disabled title="Over the ${COST_MAX} cost limit"` : ""}>
      <span class="ep-pic">${x.i ? `<img src="${esc(x.i)}" alt="" loading="lazy">` : ""}</span>${esc(x.n)}</button>`).join("")}</div>` : "";
  }).join("") || `<p class="note" style="margin-top:20px">No echoes match.</p>`;
}
function closeEchoPicker() {   // fades and shrinks out before it's hidden
  const m = $("epModal");
  if (m.hidden || m.classList.contains("closing")) return;
  if (ep.bag && ep.fresh) {   // a bag echo just added and nothing picked: it goes again
    ep.fresh = false;
    if (bagBlank(BAG[ep.slot])) { BAG.splice(ep.slot, 1); bagSave(); renderBag(); }
  }
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
function pickEcho(name) {
  if (ep.bag) { bagPick(name); return; }
  const b = bld.b, i = ep.slot, old = b.echoes[i], x = echoByName(name);
  if (!x || x.c > costRoom(b, i)) return;
  // the echo decides the cost; a new cost resets the main stat (its values differ) but keeps the substats
  // an untouched slot (no echo, no substats, the default main stat) also takes the recommended main stat
  const fresh = !old.echo && !old.subs.some(q => q.k) && old.main === MAINS[old.cost][0][0];
  const e = x.c === old.cost ? old : (b.echoes[i] = Object.assign(bldEcho(x.c), { subs: old.subs }));
  e.echo = x.n;
  if (fresh && e === old) { const I = buildInfo(), r = recMains(I.name, I.el, e.cost)[0]; if (r) setMain(e, r); }
  const s = x.s || [], cnt = {};
  b.echoes.forEach((q, j) => { if (j !== i && q.set) cnt[q.set] = (cnt[q.set] || 0) + 1; });
  const common = (Object.entries(cnt).sort((a, c) => c[1] - a[1])[0] || [""])[0];
  e.set = [ep.set, old.set, common].find(n => n && s.includes(n)) || s[0] || "";
  costFit(b, i);
  BUILDS[bld.key] = b; buildSave();
  closeEchoPicker(); renderBuild();
  replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${i}"]`), "ping");
  replayClass($("bdEchoes").querySelector(".bd-edit"), "swap");
}
$("epModal").addEventListener("click", e => {
  if (e.target === $("epModal") || e.target.closest("[data-close]")) { closeEchoPicker(); return; }
  const t = e.target.closest(".ep-tile");
  if (t) pickEcho(t.dataset.echo);
});
$("epModal").addEventListener("change", e => { if (e.target.id === "epSet") { ep.set = e.target.value; renderEchoPicker(); popIn($("epBody").querySelectorAll(".ep-tile"), $("epBody")); } });
$("epFind").addEventListener("input", e => { ep.q = e.target.value; renderEchoPicker(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("epModal").hidden && !document.querySelector("#epModal .dd.open")) closeEchoPicker(); });
// the worked-out stats, shown in grey in the Stats fields
function buildCalc() { const I = buildInfo(); return calcStats(I.name, bld.b, I.wr, I.el); }
function statHints() {
  if (!bld.b || !$("bdStats")) return;
  const C = buildCalc();
  $("bdStats").querySelectorAll('input[data-b^="stats."]').forEach(i => { i.placeholder = C[i.dataset.b.slice(6)] || ""; });
}
function onBuildInput(e) {
  const t = e.target, path = t.dataset && t.dataset.b;
  if (!path || !bld.b) return;
  const b = bld.b, v = t.value;
  let m, re = false;
  if ((m = /^echoes[.](\d)[.]cost$/.exec(path))) {
    const old = b.echoes[m[1]];
    if (+v !== +old.cost && +v > costRoom(b, +m[1])) { renderBuild(); return; }
    b.echoes[m[1]] = Object.assign(bldEcho(+v), { set: old.set, subs: old.subs }); costFit(b, +m[1]); re = true;
  } else if ((m = /^echoes[.](\d)[.]echo$/.exec(path))) {   // an echo with only one possible set fills the set in
    const ec = b.echoes[m[1]], x = echoByName(v);
    ec.echo = v; if (x && x.s && x.s.length === 1) ec.set = x.s[0]; re = true;
  } else if ((m = /^echoes[.](\d)[.]set$/.exec(path))) {    // a set that echo can't have clears the echo
    const ec = b.echoes[m[1]], x = echoByName(ec.echo);
    ec.set = v; if (v && x && !(x.s || []).includes(v)) ec.echo = ""; re = true;
  } else if ((m = /^echoes[.](\d)[.]main$/.exec(path))) {
    const ec = b.echoes[m[1]];
    ec.main = v; ec.mainV = mainAt(ec, v); re = true;
  } else if ((m = /^echoes[.](\d)[.]lv$/.exec(path))) {
    // the values follow the new level; substats past its limit go
    const ec = b.echoes[m[1]], old = JSON.stringify(ec);
    ec.lv = +v; fixVals(ec);
    const cap = subCap(ec), lost = ec.subs.filter((x, j) => j >= cap && x.k).length;
    lvClip(ec);
    if (lost) {
      const key = bld.key, i = +m[1];
      setTimeout(() => undoBar(`${lost === 1 ? "A substat was" : lost + " substats were"} removed: a +${ec.lv} echo has ${cap}`, () => {
        const bb = BUILDS[key]; if (!bb) return; bb.echoes[i] = JSON.parse(old); buildSave(); if (bld.key === key) { bld.b = bb; renderBuild(); }
      }), 0);
    }
    re = true;
  } else if ((m = /^echoes[.](\d)[.]subs[.](\d)[.]k$/.exec(path))) {
    const s = b.echoes[m[1]].subs[m[2]];
    if (subTaken(b.echoes[m[1]], v, +m[2])) { renderBuild(); return; }
    s.k = v; if (!(ROLLS[v] || []).includes(num(s.v, NaN))) s.v = ""; re = true;
  } else {
    setPath(b, path, path.indexOf("skills.") === 0 ? +v : v);
    re = path === "el" || path === "wpn";
  }
  BUILDS[bld.key] = b; buildSave();
  if (re) renderBuild(); else { statHints(); drawBuildSoon(); if (/^echoes[.]/.test(path)) bdEchoLive(); }
}
// a substat value (or main stat value) changed: refresh the slots' CV, grades and to-do dots, the Substats heading and
// the Crit Value total in place, without redrawing the editor
function bdEchoLive() {
  const b = bld.b, box = $("bdEchoes"); if (!b || !box) return;
  let I; try { I = buildInfo(); } catch (er) { return; }
  let GR = []; try { GR = echoGrades(I, b); } catch (er) { }
  box.querySelectorAll(".bd-slotw").forEach((w, i) => {
    const q = b.echoes[i]; if (!q) return;
    const cv = w.querySelector(":scope > span:not(.sim-grade)"); if (cv) cv.textContent = "CV " + echoCV(q).toFixed(1);
    const g = w.querySelector(":scope > .sim-grade"), html = gradePill(GR[i]) || `<span class="sim-grade sm none">-</span>`;
    if (g && g.outerHTML !== html) { g.outerHTML = html; replayClass(w.querySelector(":scope > .sim-grade"), "chg"); }
    const done = q.echo && q.set && q.subs.slice(0, subCap(q)).every(s => s.k && s.v !== "" && s.v != null), slot = w.querySelector(".bd-slot"), dot = slot && slot.querySelector(".todo");
    if (done && dot) dot.remove(); else if (!done && slot && !dot) slot.insertAdjacentHTML("beforeend", `<i class="todo"></i>`);
  });
  const h = box.querySelector(".bd-subh"), e = b.echoes[bld.slot];
  if (h && e) {
    const old = h.querySelector(".sim-grade"), oldTxt = old ? old.textContent : "";
    h.innerHTML = "Substats" + gradePill(GR[bld.slot]) + rarChipFor(e, echoWants(I, b), I.name);
    const nw = h.querySelector(".sim-grade"); if (nw && nw.textContent !== oldTxt) replayClass(nw, "chg");
  }
  const note = box.querySelector(".panel-head .ev-right .note"), sets = setSummary(b.echoes).map(s => s.on + "pc " + s.n).join(DOT);
  if (note) note.innerHTML = `${esc(sets || "No set bonus yet")}${DOT}Crit Value ${b.echoes.reduce((a, q) => a + echoCV(q), 0).toFixed(1)}${DOT}<span class="cost-tot ${costSum(b.echoes) > COST_MAX ? "over" : ""}">Cost ${costSum(b.echoes)}/${COST_MAX}</span>`;
}
// keeps the "%" after a value box's number while typing
$("view-build").addEventListener("input", e => { if (e.target.tagName === "INPUT" && e.target.dataset.b) onBuildInput(e); });
$("view-build").addEventListener("change", e => { if (e.target.classList && e.target.classList.contains("cs")) onBuildInput(e); });
$("view-build").addEventListener("click", e => {
  if (e.target.closest("[data-stats-calc]") && bld.b) {   // drop the typed numbers (Undo puts them back)
    const key = bld.key, old = JSON.stringify(bld.b.stats || {});
    bld.b.stats = {}; BUILDS[key] = bld.b; buildSave(); renderBuild();
    undoBar("Using the worked-out stats", () => { const bb = BUILDS[key]; if (!bb) return; bb.stats = JSON.parse(old); buildSave(); if (bld.key === key) { bld.b = bb; renderBuild(); } });
    return;
  }
  const em = e.target.closest("[data-emode]");
  if (em) {
    if (!bld.edit === (em.dataset.emode === "view")) return;
    bld.edit = em.dataset.emode === "edit"; renderBuild();
    popIn($("bdEchoes").querySelectorAll(".ev-card, .bd-slotw, .bd-edit"), $("bdEchoes"));
    return;
  }
  const ee = e.target.closest("[data-eedit]");
  if (ee) {   // View: open that echo in Edit
    bld.slot = +ee.dataset.eedit; bld.edit = true; renderBuild();
    popIn($("bdEchoes").querySelectorAll(".bd-slotw, .bd-edit"), $("bdEchoes"));
    replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${bld.slot}"]`), "ping");
    return;
  }
  const as = e.target.closest("[data-aslot]");
  if (as) {   // a recommendation's echo: open it in the editor above
    bld.slot = +as.dataset.aslot; bld.edit = true; renderBuild();
    $("bdEchoes").scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "start" });
    replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${bld.slot}"]`), "ping");
    return;
  }
  const sl = e.target.closest("[data-slot]");
  if (sl) {
    const i = +sl.dataset.slot;
    if (i !== bld.slot) { bld.slot = i; renderBuild(); replayClass($("bdEchoes").querySelector(".bd-edit"), "swap"); }
    replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${i}"]`), "ping");
    return;
  }
  const pk = e.target.closest("[data-pick]");
  if (pk) { openEchoPicker(+pk.dataset.pick); return; }
  const nd = e.target.closest("[data-node]");
  if (nd) {   // a skill-tree node on/off: turning the lower one off takes the upper one with it, and the upper one needs the lower
    const id = nd.dataset.node, k = id.slice(0, -1), upper = id.endsWith("1"), L = new Set(bld.b.locked || []);
    if (L.has(id)) { L.delete(id); if (upper) L.delete(k + "0"); } else { L.add(id); if (!upper) L.add(k + "1"); }
    bld.b.locked = [...L]; BUILDS[bld.key] = bld.b; buildSave();
    nd.closest(".st-col").querySelectorAll("[data-node]").forEach(x => { const on = !L.has(x.dataset.node); x.classList.toggle("on", on); x.setAttribute("aria-pressed", on); });
    replayClass(nd, "bump"); drawBuildSoon(); return;
  }
  const st = e.target.closest("[data-step]");
  if (st) {   // skill level -/+ : only the stepper and the card change
    const k = st.dataset.step, lv = Math.max(1, Math.min(10, (bld.b.skills[k] || 10) + +st.dataset.d)), box = st.parentElement;
    skillSet(box.querySelector(".step-n"), lv, true); return;
  }
  const c = e.target.closest("[data-bclear]");
  if (!c) return;   // clears at once; the bar at the bottom can bring it back
  const i = +c.dataset.bclear, key = bld.key, old = JSON.stringify(bld.b.echoes[i]);
  bld.b.echoes[i] = Object.assign(bldEcho(bld.b.echoes[i].cost), { set: "" });
  BUILDS[bld.key] = bld.b; buildSave(); renderBuild();
  undoBar("Echo cleared", () => {
    const b = BUILDS[key]; if (!b) return;
    b.echoes[i] = JSON.parse(old); buildSave();
    if (bld.key === key) { bld.b = b; bld.slot = i; renderBuild(); }
  });
});
// skill levels can also be typed in: 1 to 10, saved as soon as it's a real level; arrow keys step it
function skillSet(inp, lv, final) {
  const k = inp.dataset.skn, box = inp.parentElement;
  lv = Math.max(1, Math.min(10, Math.round(lv) || 1));
  if ((bld.b.skills[k] || 10) !== lv) { bld.b.skills[k] = lv; BUILDS[bld.key] = bld.b; buildSave(); drawBuildSoon(); }
  if (final) { if (inp.value !== String(lv)) inp.value = lv; replayClass(inp, "bump"); }
  box.querySelectorAll("button").forEach(x => { x.disabled = +x.dataset.d < 0 ? lv <= 1 : lv >= 10; });
}
$("view-build").addEventListener("input", e => {
  const t = e.target; if (!t.matches || !t.matches(".step-n")) return;
  const v = t.value.replace(/D/g, "").slice(0, 2); if (v !== t.value) t.value = v;
  const n = +v; if (v && n >= 1 && n <= 10) skillSet(t, n, false);
});
$("view-build").addEventListener("focusin", e => { if (e.target.matches && e.target.matches(".step-n")) setTimeout(() => e.target.select(), 0); });
$("view-build").addEventListener("focusout", e => {
  const t = e.target; if (!t.matches || !t.matches(".step-n")) return;
  skillSet(t, t.value === "" ? (bld.b.skills[t.dataset.skn] || 10) : +t.value, true);
});
$("view-build").addEventListener("keydown", e => {
  const t = e.target; if (!t.matches || !t.matches(".step-n")) return;
  if (e.key === "Enter") { e.preventDefault(); t.blur(); }
  else if (e.key === "Escape") { t.value = bld.b.skills[t.dataset.skn] || 10; t.blur(); }
  else if (e.key === "ArrowUp" || e.key === "ArrowDown") { e.preventDefault(); skillSet(t, (bld.b.skills[t.dataset.skn] || 10) + (e.key === "ArrowUp" ? 1 : -1), true); t.select(); }
});
$("bdReset").onclick = async () => {
  const name = (buildInfo() || {}).name || "this resonator";
  if (!await confirmBox({ title: `Clear ${name}'s build?`, ok: "Clear build",
    text: `This removes their weapon, skill levels, stats and all five echoes, and can't be undone. Other resonators' builds stay as they are.` })) return;
  delete BUILDS[bld.key]; buildSave(); bld.b = null; renderBuild();
};

// ---------- the card (drawn on a canvas, saved as PNG)
// Pictures come from icons/data/*.js (data URLs written by the script) so the canvas can be exported even from file://
const IMG_DATA = {}, imgCache = {};
window.__img = (k, d) => { IMG_DATA[k] = d; };
const loadImage = u => new Promise(res => { if (!u) return res(null); const im = new Image(); im.onload = () => res(im); im.onerror = () => res(null); im.src = u; });
function cardImage(src) {
  if (!src) return Promise.resolve({ img: null, safe: true });
  if (imgCache[src]) return imgCache[src];
  const file = String(src).split("/").pop();
  return imgCache[src] = new Promise(res => {
    const done = () => IMG_DATA[file] ? loadImage(IMG_DATA[file]).then(img => res({ img, safe: true }))
      : loadImage(src).then(img => res({ img, safe: !img || location.protocol !== "file:" }));
    const s = document.createElement("script");
    s.src = "icons/data/" + encodeURIComponent(file) + ".js";
    s.onload = () => { s.remove(); done(); }; s.onerror = () => { s.remove(); done(); };
    document.head.appendChild(s);
  });
}
// the main colours of someone's splash art and portrait, for a gradient: up to three clearly different hues, the strongest first,
// kept dark enough for white text. The portrait brings in their hair and outfit when the splash art is mostly scenery
const artPal = {};
function artColors(n) {
  return artPal[n] = artPal[n] || Promise.all([artsOf(n).sp, ART[n] || bigArt(n).src].map(cardImage)).then(R => {
    const B = Array.from({ length: 24 }, () => [0, 0, 0, 0]), S = 64; let sum = 0;
    R.forEach((r, k) => {
      if (!r.img || !r.safe) return;
      const c = document.createElement("canvas"); c.width = c.height = S;
      const x = c.getContext("2d", { willReadFrequently: true }); x.drawImage(r.img, 0, 0, S, S);
      const d = x.getImageData(0, 0, S, S).data, px = []; let seen = 0;
      for (let i = 0; i < d.length; i += 4) {
        if (d[i + 3] < 128) continue;
        seen++;
        const [h, sa, l] = rgbHsl(d[i], d[i + 1], d[i + 2]), w = sa * (1 - Math.abs(2 * l - 1));
        if (w >= .06 && !(k && h > 6 && h < 42 && l > .62)) px.push([i, h, w]);   // the portrait's skin tones don't count
      }
      px.forEach(([i, h, w]) => { w /= seen; const b = B[Math.floor(h / 15) % 24]; b[0] += d[i] * w; b[1] += d[i + 1] * w; b[2] += d[i + 2] * w; b[3] += w; sum += w; });
    });
    if (!sum) return null;
    const grey = sum < .09, L = B.filter(b => b[3] > 0).map(b => ({ w: b[3], c: rgbHsl(b[0] / b[3], b[1] / b[3], b[2] / b[3]) })).sort((a, b) => b.w - a.w), P = [L[0]];
    const far = (a, b) => { const q = Math.abs(a - b); return Math.min(q, 360 - q); };
    L.forEach(y => { if (P.length < 3 && y.w > L[0].w * .06 && P.every(z => far(z.c[0], y.c[0]) >= 38)) P.push(y); });
    while (P.length < 3) { const z = P[P.length - 1].c; P.push({ c: [(z[0] + 346) % 360, z[1], z[2] * .7], add: 1 }); }   // only one or two hues: deeper shades of the last one
    return P.map(({ c: [h, sa, l], add }, i) => "hsl(" + Math.round(h) + "," + Math.round(grey ? Math.min(24, sa * 70) : Math.max(46, Math.min(74, sa * 120))) + "%," + Math.round(Math.max(add ? 34 - i * 4 : 40, Math.min(add ? 40 - i * 4 : 52, l * 100))) + "%)");
  }).catch(() => null);
}
// the layer behind a character (see .abk); palFill colours the ones without splash art, once they are on the page
const artBack = n => { const p = artsOf(n).sp; if (!p) setTimeout(palFill, 0); return `<i class="abk"${p ? "" : ` data-pal="${esc(n)}"`} aria-hidden="true">${p ? `<img src="${esc(p)}" alt="">` : ""}</i>`; };
const palFill = () => document.querySelectorAll(".abk[data-pal]:not(.on)").forEach(x => artColors(x.dataset.pal).then(P => { if (P) { P.forEach((c, i) => x.style.setProperty("--g" + (i + 1), c)); x.classList.add("on"); } }));
function rgbHsl(r, g, b) {
  r /= 255; g /= 255; b /= 255;
  const M = Math.max(r, g, b), m = Math.min(r, g, b), l = (M + m) / 2, q = M - m;
  if (!q) return [0, 0, l];
  const h = M === r ? (g - b) / q + (g < b ? 6 : 0) : M === g ? (b - r) / q + 2 : (r - g) / q + 4;
  return [h * 60, q / (1 - Math.abs(2 * l - 1)), l];
}
const CARD_FONT = '"Inter","Segoe UI Variable Text","Segoe UI",system-ui,sans-serif';
const ELL = String.fromCharCode(8230);
const SUB_SHORT = { cr: "Crit Rate", cd: "Crit DMG", atkP: "ATK", atkF: "ATK", hpP: "HP", hpF: "HP", defP: "DEF", defF: "DEF", er: "Energy Regen",
  basic: "Basic Attack", heavy: "Heavy Attack", skill: "Res. Skill", lib: "Liberation", heal: "Healing Bonus" };
const isPct = k => !/F$/.test(k);
const statName = k => k.indexOf("el:") === 0 ? k.slice(3) + " DMG" : SUB_SHORT[k] || k;
const statVal = (k, v) => isPct(k) ? num(v).toFixed(1) + "%" : fmt(Math.round(num(v)));
const hexA = (hex, a) => { const n = parseInt(hex.slice(1), 16); return `rgba(${n >> 16},${(n >> 8) & 255},${n & 255},${a})`; };
function rr(ctx, x, y, w, h, r) {
  ctx.beginPath(); ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath();
}
function drawCover(ctx, img, x, y, w, h, posY) {
  const s = Math.max(w / img.width, h / img.height), iw = img.width * s, ih = img.height * s;
  ctx.drawImage(img, x + (w - iw) / 2, y + (h - ih) * posY, iw, ih);
}
function drawContain(ctx, img, x, y, w, h) {
  const s = Math.min(w / img.width, h / img.height), iw = img.width * s, ih = img.height * s;
  ctx.drawImage(img, x + (w - iw) / 2, y + (h - ih) / 2, iw, ih);
}
function fitText(ctx, s, w) {
  s = String(s);
  if (ctx.measureText(s).width <= w) return s;
  while (s.length > 1 && ctx.measureText(s + ELL).width > w) s = s.slice(0, -1);
  return s + ELL;
}
function wrapLines(ctx, s, w, max) {
  const words = String(s).split(" "), lines = [];
  let cur = "";
  words.forEach(word => { const t = cur ? cur + " " + word : word; if (ctx.measureText(t).width > w && cur) { lines.push(cur); cur = word; } else cur = t; });
  if (cur) lines.push(cur);
  if (lines.length > max) { lines.length = max; lines[max - 1] = fitText(ctx, lines[max - 1] + " " + words.slice(-1), w); }
  return lines;
}
function panelBox(ctx, x, y, w, h) {
  rr(ctx, x, y, w, h, 16); ctx.fillStyle = "rgba(255,255,255,.045)"; ctx.fill();
  ctx.strokeStyle = "rgba(255,255,255,.08)"; ctx.lineWidth = 1; ctx.stroke();
}
function setBadge(ctx, n, img, x, y, s) {
  if (img) { drawContain(ctx, img, x, y, s, s); return; }
  let h = 0; for (const c of n) h = (h * 31 + c.charCodeAt(0)) % 360;
  ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, s / 2 - 2, 0, Math.PI * 2);
  ctx.fillStyle = `hsla(${h},55%,45%,.35)`; ctx.fill(); ctx.strokeStyle = `hsla(${h},70%,70%,.8)`; ctx.lineWidth = 1.5; ctx.stroke();
  ctx.fillStyle = "#fff"; ctx.font = `800 ${Math.round(s * .36)}px ${CARD_FONT}`; ctx.textAlign = "center";
  ctx.fillText(n.split(" ").filter(w => w.length > 2 || w === n.split(" ")[0]).map(w => w[0]).join("").slice(0, 2).toUpperCase(), x + s / 2, y + s * .63);
  ctx.textAlign = "left";
}
let drawSeq = 0, drawTimer = 0;
const drawBuildSoon = () => { clearTimeout(drawTimer); drawTimer = setTimeout(() => { drawBuild(); renderAdvice(); }, 150); };
async function drawBuild() {
  const cv = $("bdCanvas");
  if (!cv || !bld.b) return;
  const seq = ++drawSeq, b = bld.b, I = buildInfo(), C = I.color, F = CARD_FONT;
  const sets = setSummary(b.echoes);
  const setIcon = n => (n && DATA && DATA.sonata && DATA.sonata[nameKey(n)]) || "";
  const want = { art: ART[I.name] || ICONS[I.name], wpn: b.wpn ? ART[b.wpn] || ICONS[b.wpn] : "", el: typeIcon(I.el), "fi:sp": artsOf(I.name).sp || "" };
  [...b.echoes.map(e => e.set), ...sets.map(s => s.n)].forEach(n => { if (n) want["set:" + n] = setIcon(n); });
  b.echoes.forEach(e => { const x = echoByName(e.echo); if (x && x.i) want["echo:" + x.n] = x.i; });
  const FT = forteOf(I.name); if (FT) for (let j = 0; j < 11; j++) if (j !== 7 && j !== 8) want["fi:" + j] = forteSrc(FT, j);
  for (let i = 0; i < 6; i++) { const p = chainSrc(I.name, i); if (p) want["fi:c" + i] = p; }
  const got = {};
  await Promise.all(Object.entries(want).map(([k, s]) => cardImage(s).then(r => { got[k] = r; })));
  if (seq !== drawSeq) return;
  // a skill or chain icon the page may not export yet (the script saves those copies) falls back to the plain node
  Object.keys(got).forEach(k => { if (k.startsWith("fi:") && !got[k].safe) got[k] = { img: null, safe: true }; });
  const pal = got["fi:sp"].img ? null : await artColors(I.name);   // no splash art: a gradient of their portrait's colours
  if (seq !== drawSeq) return;
  bld.safe = Object.values(got).every(r => r.safe);
  $("bdNote").textContent = bld.safe ? "" : "Run the script once more so the pictures are ready for the PNG (it saves a copy the page is allowed to export).";
  const img = k => got[k] && got[k].img;

  const ctx = cv.getContext("2d"), W = 1920, H = 960;
  if (cv.width !== W || cv.height !== H) { cv.width = W; cv.height = H; }
  ctx.textAlign = "left"; ctx.textBaseline = "alphabetic"; ctx.filter = "none";
  const sp = img("fi:sp"), soft = sp || pal, art = img("art"), wht = a => `rgba(255,255,255,${a})`, GOLD = "#ffd36a";
  const spacing = s => { if ("letterSpacing" in ctx) ctx.letterSpacing = s; };
  const glass = (x, y, w, h, r, a) => {
    rr(ctx, x, y, w, h, r == null ? 16 : r); ctx.fillStyle = a == null ? (soft ? "rgba(13,12,19,.3)" : "rgba(255,255,255,.06)") : a; ctx.fill();
    ctx.strokeStyle = wht(.12); ctx.lineWidth = 1; ctx.stroke();
  };
  const right = (s, x, y) => { ctx.textAlign = "right"; ctx.fillText(s, x, y); ctx.textAlign = "left"; };
  const center = (s, x, y) => { ctx.textAlign = "center"; ctx.fillText(s, x, y); ctx.textAlign = "left"; };
  // how good a substat roll is: low green, mid blue, high purple, top roll gold
  const rollColor = (k, v) => {
    const r = ROLLS[k], i = r ? r.indexOf(num(v, NaN)) : -1;
    if (i < 0) return "#fff";
    const f = i / (r.length - 1);
    return f >= 1 ? GOLD : f > .6 ? "#d79bff" : f > .3 ? "#6cc8ff" : "#8fe0a0";
  };

  // background: their splash art, blurred, under a dark gradient (no splash art: the portrait, tinted with the element colour)
  const blurSp = (x, y, w, h, b) => { ctx.save(); ctx.filter = `blur(${b}px) saturate(1.5) brightness(1.2)`; const zw = w * .16, zh = h * .16; drawCover(ctx, sp, x - zw, y - zh, w + zw * 2, h + zh * 2, .34); ctx.restore(); ctx.filter = "none"; };
  ctx.fillStyle = "#0d0c13"; ctx.fillRect(0, 0, W, H);
  if (sp) blurSp(0, 0, W, H, 26);
  else if (pal) {   // a smooth gradient of the art's own colours
    let q = ctx.createLinearGradient(0, 0, W, H); pal.forEach((c, i) => q.addColorStop(i / 2, c)); ctx.fillStyle = q; ctx.fillRect(0, 0, W, H);
  }
  else if (art) { ctx.save(); ctx.globalAlpha = .6; ctx.filter = "blur(48px)"; drawCover(ctx, art, -120, -120, W + 240, H + 240, .3); ctx.restore(); ctx.filter = "none"; }
  let g = ctx.createLinearGradient(0, 0, W, H);
  if (soft) [.22, .46, .68].forEach((a, i) => g.addColorStop(i / 2, `rgba(13,12,19,${pal ? [.2, .34, .48][i] : a})`));
  else { g.addColorStop(0, hexA(C, .3)); g.addColorStop(.5, "rgba(13,12,19,.5)"); g.addColorStop(1, "rgba(13,12,19,.78)"); }
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  if (!soft) [[W * .78, H * .18, 760, .2], [W * .55, H * 1.05, 700, .14]].forEach(([gx, gy, gr, ga]) => {
    g = ctx.createRadialGradient(gx, gy, 10, gx, gy, gr); g.addColorStop(0, hexA(C, ga)); g.addColorStop(1, hexA(C, 0));
    ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  });

  // ---- left column: portrait, weapon, crit value
  const LX = 36, LW = 470;
  ctx.save(); rr(ctx, LX, 36, LW, 590, 18); ctx.clip();
  if (soft) {   // the same again, brighter and darkening towards the bottom, so they stand out from it
    if (sp) blurSp(LX, 36, LW, 590, 14);
    else { g = ctx.createLinearGradient(LX, 36, LX + LW * .5, 626); pal.forEach((c, i) => g.addColorStop(i / 2, c)); ctx.fillStyle = g; ctx.fillRect(LX, 36, LW, 590); }
    g = ctx.createLinearGradient(0, 36, 0, 626); g.addColorStop(0, "rgba(13,12,19,.05)"); g.addColorStop(.55, "rgba(13,12,19,.2)"); g.addColorStop(1, "rgba(13,12,19,.7)");
    ctx.fillStyle = g; ctx.fillRect(LX, 36, LW, 590);
  } else { ctx.fillStyle = hexA(C, .18); ctx.fillRect(LX, 36, LW, 590); }
  if (art) drawCover(ctx, art, LX, 36, LW, 590, .12);
  else { ctx.fillStyle = hexA(C, .4); ctx.font = `900 260px ${F}`; center(I.name.slice(0, 1), LX + LW / 2, 420); }
  ctx.restore();
  rr(ctx, LX, 36, LW, 590, 18); ctx.strokeStyle = wht(.25); ctx.lineWidth = 1.5; ctx.stroke();

  const wc = I.wq === 4 ? "#c883ec" : I.wq === 3 ? "#6fa8ff" : GOLD;
  glass(LX, 646, LW, 176);
  g = ctx.createRadialGradient(LX + LW - 100, 734, 6, LX + LW - 100, 734, 100); g.addColorStop(0, hexA(wc, .3)); g.addColorStop(1, hexA(wc, 0));
  ctx.fillStyle = g; ctx.fillRect(LX + LW - 210, 650, 206, 168);
  if (img("wpn")) drawContain(ctx, img("wpn"), LX + LW - 182, 660, 164, 148);
  if (b.wpn) {
    ctx.font = `400 20px ${F}`; ctx.fillStyle = wc; spacing("4px"); ctx.fillText(STAR.repeat(I.wq || 5), LX + 26, 684); spacing("0px");
    ctx.font = `700 26px ${F}`; ctx.fillStyle = "#fff";
    wrapLines(ctx, b.wpn, 250, 2).forEach((l, i) => ctx.fillText(l, LX + 26, 722 + i * 32));
    ctx.font = `500 19px ${F}`; ctx.fillStyle = wht(.8); ctx.fillText("Lv. " + I.wlv, LX + 26, 798);
    const rx = LX + 26 + ctx.measureText("Lv. " + I.wlv).width + 16, rt = "Rank " + I.wr;
    ctx.font = `600 16px ${F}`; const rw = ctx.measureText(rt).width + 20;
    rr(ctx, rx, 777, rw, 28, 6); ctx.fillStyle = hexA(wc, .14); ctx.fill(); ctx.strokeStyle = hexA(wc, .7); ctx.stroke();
    ctx.fillStyle = "#fff"; ctx.fillText(rt, rx + 10, 797);
  } else { ctx.font = `600 22px ${F}`; ctx.fillStyle = wht(.4); ctx.fillText("No weapon", LX + 26, 742); }

  const cvTot = b.echoes.reduce((a, e) => a + echoCV(e), 0);
  glass(LX, 842, LW, 82);
  ctx.font = `700 17px ${F}`; ctx.fillStyle = wht(.75); spacing("3px"); ctx.fillText("CRIT VALUE", LX + 26, 890); spacing("0px");
  ctx.font = `800 38px ${F}`; ctx.fillStyle = GOLD; right(cvTot.toFixed(1), LX + LW - 26, 897);

  // ---- header: element, name, level / sequence; watermark
  const RX = 552, RW = W - 36 - RX;
  ctx.beginPath(); ctx.arc(RX + 26, 84, 24, 0, Math.PI * 2); ctx.fillStyle = hexA(C, .16); ctx.fill(); ctx.strokeStyle = C; ctx.lineWidth = 2.5; ctx.stroke();
  if (img("el")) drawContain(ctx, img("el"), RX + 11, 69, 30, 30);
  else { ctx.font = `800 22px ${F}`; ctx.fillStyle = C; center(I.el.slice(0, 1), RX + 26, 92); }
  let ns = 46; ctx.font = `800 ${ns}px ${F}`;
  while (ns > 30 && ctx.measureText(I.name).width > 820) { ns -= 2; ctx.font = `800 ${ns}px ${F}`; }
  ctx.fillStyle = "#fff"; ctx.fillText(I.name, RX + 66, 92);
  ctx.font = `500 20px ${F}`; ctx.fillStyle = wht(.78);
  ctx.fillText("Lv. " + I.lv + DOT + I.el + DOT + (I.seq < 0 ? "Not owned" : "S" + I.seq), RX + 68, 124);
  ctx.font = `700 15px ${F}`; ctx.fillStyle = wht(.6); spacing("3px"); right("WUWA COMPANION", W - 36, 58); spacing("0px");

  // the game's nodes: unlocked ones white with a dark icon, the others dark and faded
  const INK = "#17141f";
  const shape = (cx, y, r, dia) => { if (!dia) { ctx.beginPath(); ctx.arc(cx, y, r, 0, Math.PI * 2); return; }
    ctx.save(); ctx.translate(cx, y); ctx.rotate(Math.PI / 4); const h = r * .74; rr(ctx, -h, -h, h * 2, h * 2, 5); ctx.restore(); };
  const icon = (im, cx, y, sz, col, a) => {   // the game's white icon in another colour
    const t = document.createElement("canvas"), q = t.getContext("2d"); t.width = t.height = 96;
    drawContain(q, im, 0, 0, 96, 96); q.globalCompositeOperation = "source-in"; q.fillStyle = col; q.fillRect(0, 0, 96, 96);
    ctx.save(); ctx.globalAlpha = a; ctx.drawImage(t, cx - sz / 2, y - sz / 2, sz, sz); ctx.restore();
  };
  const node = (im, cx, y, r, dia, on, sz) => {
    shape(cx, y, r, dia); ctx.save(); if (on) { ctx.shadowColor = "rgba(255,255,255,.4)"; ctx.shadowBlur = 14; }
    ctx.fillStyle = on ? "#fff" : "rgba(13,12,19,.6)"; ctx.fill(); ctx.restore();
    shape(cx, y, r + 4, dia); ctx.strokeStyle = on ? hexA(C, .85) : wht(.25); ctx.lineWidth = 2; ctx.stroke();
    if (im) icon(im, cx, y, sz, on ? INK : "#fff", on ? .95 : .5);
    else { ctx.beginPath(); ctx.moveTo(cx, y - 8); ctx.lineTo(cx + 3, y - 3); ctx.lineTo(cx + 8, y); ctx.lineTo(cx + 3, y + 3); ctx.lineTo(cx, y + 8);
      ctx.lineTo(cx - 3, y + 3); ctx.lineTo(cx - 8, y); ctx.lineTo(cx - 3, y - 3); ctx.closePath(); ctx.fillStyle = on ? INK : wht(.3); ctx.fill(); }
  };
  // ---- stats panel with the Resonance Chain down its left side
  const SY = 150, SW = 880, SH = 330;
  glass(RX, SY, SW, SH, 18, soft ? "rgba(13,12,19,.3)" : "rgba(255,255,255,.07)");
  for (let i = 0; i < 6; i++) {
    const cy = SY + 40 + i * 50, on = i < I.seq, ci = img("fi:c" + i);
    if (ci) { node(ci, RX + 44, cy, 19, false, on, 34); continue; }
    ctx.beginPath(); ctx.arc(RX + 44, cy, 18, 0, Math.PI * 2);
    ctx.fillStyle = on ? hexA(C, .3) : "rgba(13,12,19,.35)"; ctx.fill();
    ctx.strokeStyle = on ? C : wht(.18); ctx.lineWidth = on ? 2 : 1.5; ctx.stroke();
    ctx.font = `700 15px ${F}`; ctx.fillStyle = on ? "#fff" : wht(.3); center(String(i + 1), RX + 44, cy + 5);
  }
  ctx.fillStyle = wht(.12); ctx.fillRect(RX + 88, SY + 22, 1, SH - 44);
  // what they typed from the Attributes screen; otherwise the worked-out stats (or, without base stats, what the echoes add, with a +)
  const S0 = b.stats || {}, has0 = k => S0[k] !== "" && S0[k] != null, CS = calcStats(I.name, b, I.wr, I.el);
  const S = Object.assign({}, Object.fromEntries(Object.entries(CS).filter(([, v]) => v !== "" && +v !== 0)), Object.fromEntries(Object.keys(S0).filter(has0).map(k => [k, S0[k]]))), has = k => S[k] !== "" && S[k] != null, tot = {};
  b.echoes.forEach(e => Object.entries(echoVec(e, I.el)).forEach(([k, v]) => { tot[k] = (tot[k] || 0) + v; }));
  const pct = v => (+v.toFixed(1)) + "%";
  const flatPct = (k) => {
    if (has(k)) return fmt(Math.round(num(S[k])));
    const p = tot[k + "P"] || 0, f = tot[k + "F"] || 0;
    return p || f ? [p ? "+" + pct(p) : "", f ? "+" + fmt(Math.round(f)) : ""].filter(Boolean).join("  ") : "";
  };
  const pctOf = (k, t) => has(k) ? pct(num(S[k])) : tot[t] ? "+" + pct(tot[t]) : "";
  const cols = [
    [["HP", flatPct("hp")], ["ATK", flatPct("atk")], ["DEF", flatPct("def")], ["Energy Regen", pctOf("er", "er")], ["Crit. Rate", pctOf("cr", "cr")], ["Crit. DMG", pctOf("cd", "cd")]],
    [["Skill DMG", pctOf("skillD", "skill")], ["Basic Attack DMG", pctOf("basicD", "basic")], ["Heavy Attack DMG", pctOf("heavyD", "heavy")],
     ["Liberation DMG", pctOf("libD", "lib")], [I.el + " DMG Bonus", pctOf("elem", "elem")], ["Healing Bonus", pctOf("heal", "heal")]],
  ];
  const colW = (SW - 110 - 60) / 2;
  cols.forEach((rows, c) => rows.forEach(([l, v], j) => {
    const x = RX + 112 + c * (colW + 36), y = SY + 47 + j * 50;
    ctx.font = `600 19px ${F}`; ctx.fillStyle = v ? "#fff" : wht(.35); ctx.fillText(l, x, y);
    const lw = ctx.measureText(l).width;
    ctx.font = `600 19px ${F}`; const vt = v || (!c && j < 3 ? "0" : "0%"), vw = ctx.measureText(vt).width;
    ctx.fillStyle = v ? GOLD : wht(.3); right(vt, x + colW, y);
    if (x + lw + 14 < x + colW - vw - 14) { ctx.fillStyle = wht(.14); ctx.fillRect(x + lw + 14, y - 7, colW - lw - vw - 28, 1); }
  }));

  // ---- skill levels as the game's skill tree, like the one under the card: unlocked nodes white with a dark icon
  const TX = RX + SW + 24, TW = W - 36 - TX;
  const tree = [["na", "Normal", [196, 282]], ["skill", "Skill", [172, 258]], ["forte", "Forte", [150, 236]], ["lib", "Liberation", [172, 258]], ["intro", "Intro", [196, 282]]];
  tree.forEach(([k, label, ys], i) => {
    const cx = TX + TW / 10 + i * TW / 5, lv = b.skills[k] || 10, forte = k === "forte", SKY = 354, nr = forte ? 24 : 20;
    const seg = (y0, y1) => { ctx.strokeStyle = wht(.35); ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(cx, y0); ctx.lineTo(cx, y1); ctx.stroke(); };
    seg(ys[0] + nr + 5, ys[1] - nr - 5); seg(ys[1] + nr + 5, SKY - 35);
    ys.forEach((y, yi) => node(img("fi:" + (forte ? (yi ? 5 : 6) : 9 + TREE_COL[k])), cx, y, nr, forte, nodeOn(b, k + (yi ? "0" : "1")), forte ? 27 : 28));
    node(img("fi:" + i), cx, SKY, 30, true, true, 36);
    ctx.font = `700 19px ${F}`; ctx.fillStyle = lv >= 10 ? "#fff" : wht(.75); center("Lv. " + lv, cx, 416);
    ctx.font = `500 16px ${F}`; ctx.fillStyle = wht(.7); center(label, cx, 439);
  });

  // ---- crit value pill + active Sonata sets
  const PY = 496;
  ctx.font = `600 18px ${F}`;
  const cvT = "CV: ", cvV = cvTot.toFixed(1), cvW = ctx.measureText(cvT + cvV).width + 28;
  rr(ctx, RX, PY, cvW, 38, 8); ctx.fillStyle = "rgba(13,12,19,.35)"; ctx.fill(); ctx.strokeStyle = hexA(GOLD, .7); ctx.lineWidth = 1.5; ctx.stroke();
  ctx.fillStyle = "#fff"; ctx.fillText(cvT, RX + 14, PY + 26); ctx.fillStyle = GOLD; ctx.fillText(cvV, RX + 14 + ctx.measureText(cvT).width, PY + 26);
  let px = W - 36;
  sets.slice(0, 3).forEach(s => {
    ctx.font = `600 17px ${F}`; const t = s.n + " (" + s.on + ")", tw = ctx.measureText(t).width + 58;
    px -= tw;
    rr(ctx, px, PY, tw, 38, 8); ctx.fillStyle = "rgba(13,12,19,.35)"; ctx.fill(); ctx.strokeStyle = wht(.3); ctx.lineWidth = 1.5; ctx.stroke();
    setBadge(ctx, s.n, img("set:" + s.n), px + 10, PY + 6, 26);
    ctx.fillStyle = "#fff"; ctx.fillText(t, px + 44, PY + 26);
    px -= 12;
  });
  if (!sets.length) { ctx.font = `500 17px ${F}`; ctx.fillStyle = wht(.4); right("No Sonata set bonus yet", W - 36, PY + 26); }

  // ---- the five echoes
  const EY = 548, EH = 372, EW = (RW - 4 * 14) / 5;
  b.echoes.forEach((e, i) => {
    const x = RX + i * (EW + 14), x2 = x + EW;
    glass(x, EY, EW, EH, 12, "rgba(13,12,19,.38)");
    ctx.save(); rr(ctx, x, EY, EW, EH, 12); ctx.clip();
    ctx.fillStyle = wht(.07); ctx.fillRect(x, EY, EW, 30);
    ctx.font = `600 12px ${F}`; ctx.fillStyle = wht(.78); spacing("1px");
    center(fitText(ctx, (e.echo || "No echo").toUpperCase() + (echoLv(e) < 25 ? "  +" + echoLv(e) : ""), EW - 24), x + EW / 2, EY + 20); spacing("0px");
    // picture, set icon, main stat
    g = ctx.createRadialGradient(x + 70, EY + 96, 4, x + 70, EY + 96, 80); g.addColorStop(0, hexA(C, .22)); g.addColorStop(1, hexA(C, 0));
    ctx.fillStyle = g; ctx.fillRect(x, EY + 30, EW, 124);
    const eImg = img("echo:" + e.echo);
    if (eImg) drawContain(ctx, eImg, x + 6, EY + 34, 120, 110);
    else setBadge(ctx, e.set || "?", e.set ? img("set:" + e.set) : null, x + 34, EY + 62, 60);
    if (e.set && eImg) {
      ctx.beginPath(); ctx.arc(x2 - 32, EY + 56, 18, 0, Math.PI * 2); ctx.fillStyle = "rgba(13,12,19,.7)"; ctx.fill();
      ctx.strokeStyle = wht(.25); ctx.lineWidth = 1; ctx.stroke();
      setBadge(ctx, e.set, img("set:" + e.set), x2 - 46, EY + 42, 28);
    }
    ctx.font = `500 17px ${F}`; ctx.fillStyle = wht(.85); right(fitText(ctx, statName(e.main), EW - 140), x2 - 14, EY + 104);
    ctx.font = `800 30px ${F}`; ctx.fillStyle = "#fff"; right(statVal(e.main, e.mainV), x2 - 14, EY + 138);
    // substats in striped rows, values coloured by roll
    e.subs.forEach((s, j) => {
      const y = EY + 150 + j * 34;
      ctx.fillStyle = j % 2 ? wht(.025) : wht(.06); ctx.fillRect(x + 4, y, EW - 8, 32);
      if (j >= subCap(e)) { ctx.font = `500 14px ${F}`; ctx.fillStyle = wht(.3); ctx.fillText("Unlocks at +" + (j + 1) * 5, x + 14, y + 21); return; }
      if (!s.k) { ctx.font = `500 15px ${F}`; ctx.fillStyle = wht(.22); ctx.fillText("-", x + 14, y + 22); return; }
      const hv = s.v !== "" && s.v != null, vt = hv ? statVal(s.k, s.v) : "?";
      ctx.font = `700 16px ${F}`; const vw = ctx.measureText(vt).width;
      ctx.font = `500 16px ${F}`; ctx.fillStyle = s.k === "cr" || s.k === "cd" ? "#fff" : wht(.82);
      ctx.fillText(fitText(ctx, statName(s.k), EW - 40 - vw), x + 14, y + 22);
      ctx.font = `700 16px ${F}`; ctx.fillStyle = hv ? rollColor(s.k, s.v) : wht(.4); right(vt, x2 - 14, y + 22);
    });
    ctx.restore();
    // crit value of this echo
    const cvE = echoCV(e);
    ctx.fillStyle = wht(.1); ctx.fillRect(x + 12, EY + EH - 44, EW - 24, 1);
    ctx.font = `700 13px ${F}`; ctx.fillStyle = wht(.6); spacing("2px"); ctx.fillText("CV", x + 14, EY + EH - 17); spacing("0px");
    ctx.font = `800 22px ${F}`; ctx.fillStyle = cvE ? GOLD : wht(.3); right(cvE.toFixed(1), x2 - 14, EY + EH - 15);
  });
}
$("bdPng").onclick = async () => {
  if (!bld.b) return;
  await drawBuild();
  if (!bld.safe) return;
  try {
    $("bdCanvas").toBlob(blob => {
      if (!blob) return;
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = buildInfo().name.replace(/[^\w &'-]+/g, "") + " build.png";
      document.body.appendChild(a); a.click(); a.remove();
      setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    }, "image/png");
  } catch (err) { $("bdNote").textContent = "The browser blocked the export: run the script once more so the pictures are ready."; }
};

