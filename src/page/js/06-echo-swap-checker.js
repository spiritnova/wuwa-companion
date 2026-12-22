// ================================================================== echo swap checker
const ELEMENTS = ["Glacio", "Fusion", "Electro", "Aero", "Spectro", "Havoc"];
// substats: key, label, max roll (max roll is only used for the "rolls" count)
const SUBS = [["cr", "Crit Rate %", 10.5], ["cd", "Crit DMG %", 21], ["atkP", "ATK %", 11.6], ["atkF", "ATK", 60],
  ["hpP", "HP %", 11.6], ["hpF", "HP", 580], ["defP", "DEF %", 14.7], ["defF", "DEF", 70], ["er", "Energy Regen %", 12.4],
  ["basic", "Basic Attack DMG %", 11.6], ["heavy", "Heavy Attack DMG %", 11.6], ["skill", "Resonance Skill DMG %", 11.6],
  ["lib", "Resonance Liberation DMG %", 11.6]];
// every value a substat can roll: they come in fixed steps (wutheringwaves.fandom.com/wiki/Echo/Stats)
const P8 = [6.4, 7.1, 7.9, 8.6, 9.4, 10.1, 10.9, 11.6];
const ROLLS = { cr: [6.3, 6.9, 7.5, 8.1, 8.7, 9.3, 9.9, 10.5], cd: [12.6, 13.8, 15, 16.2, 17.4, 18.6, 19.8, 21],
  atkP: P8, hpP: P8, basic: P8, heavy: P8, skill: P8, lib: P8, atkF: [30, 40, 50, 60], defF: [40, 50, 60, 70],
  hpF: [320, 360, 390, 430, 470, 510, 540, 580], defP: [8.1, 9, 10, 10.9, 11.8, 12.8, 13.8, 14.7], er: [6.8, 7.6, 8.4, 9.2, 10, 10.8, 11.6, 12.4] };
function rollOpts(k, v) {
  if (!ROLLS[k]) return [["", "-"]];
  const pct = /%$/.test((SUBS.find(x => x[0] === k) || [0, ""])[1]);
  const lab = x => pct ? x.toFixed(1) + "%" : String(x);
  const out = [["", "Value"], ...ROLLS[k].map(x => [String(x), lab(x)])];
  if (v !== "" && v != null && !ROLLS[k].includes(num(v, NaN))) out.push([String(v), lab(num(v))]);   // an older typed-in value
  return out;
}
// main stats per cost at +25 (5-star echo), and the fixed second main stat
const MAINS = {
  4: [["cr", 22], ["cd", 44], ["atkP", 33], ["hpP", 33], ["defP", 41.8], ["heal", 26.4]],
  3: [["atkP", 30], ["hpP", 30], ["defP", 38], ["er", 32], ...ELEMENTS.map(e => ["el:" + e, 30])],
  1: [["atkP", 18], ["hpP", 22.8], ["defP", 18]],
};
const SECOND = { 4: ["atkF", 150], 3: ["atkF", 100], 1: ["hpF", 2280] };
const STAT_LABEL = Object.assign({ heal: "Healing Bonus %" }, ...SUBS.map(([k, l]) => ({ [k]: l })),
  ...ELEMENTS.map(e => ({ ["el:" + e]: e + " DMG %" })));
const SCALE_LABEL = { atk: "ATK", hp: "HP", def: "DEF" };

// Each resonator's element and Lv 90 base HP / ATK / DEF (newer guides' numbers are read live, see defaultKit).
// Everything else about how they're built (scaling stat, healer, damage split, Energy Regen, weapon) comes from their build guide.
const KITS = {
  "Aalto": ["Aero", 9850, 262, 1075],
  "Aemeath": ["Fusion", 11025, 425, 1148],
  "Augusta": ["Electro", 10300, 462, 1112],
  "Baizhi": ["Glacio", 12812, 212, 1002],
  "Brant": ["Fusion", 11675, 375, 1307],
  "Buling": ["Electro", 10625, 225, 1258],
  "Calcharo": ["Electro", 10500, 437, 1185],
  "Camellya": ["Havoc", 10325, 450, 1161],
  "Cantarella": ["Havoc", 11600, 400, 1099],
  "Carlotta": ["Glacio", 12450, 462, 1197],
  "Cartethyia": ["Aero", 14800, 312, 611],
  "Changli": ["Fusion", 10387, 462, 1099],
  "Chisa": ["Havoc", 10775, 437, 1136],
  "Chixia": ["Fusion", 9087, 300, 953],
  "Ciaccona": ["Aero", 12237, 375, 1197],
  "Danjin": ["Havoc", 9437, 262, 1148],
  "Denia": ["Fusion", 11025, 425, 1148],
  "Encore": ["Fusion", 10512, 425, 1246],
  "Galbrena": ["Fusion", 10300, 462, 1112],
  "Hiyuki": ["Glacio", 10300, 462, 1112],
  "Hsin": ["Electro", 10300, 462, 1112],
  "Iuno": ["Aero", 10525, 450, 1124],
  "Jianxin": ["Aero", 14112, 337, 1124],
  "Jingran": ["Fusion", 15375, 312, 0],
  "Jinhsi": ["Spectro", 10825, 412, 1258],
  "Jiyan": ["Aero", 10487, 437, 1185],
  "Lily": ["Spectro", 16712, 287, 1099],
  "Lingyang": ["Glacio", 10387, 437, 1209],
  "Lucilla": ["Glacio", 12237, 375, 1197],
  "Lucy": ["Spectro", 11025, 425, 1148],
  "Lumi": ["Electro", 8500, 337, 879],
  "Lupa": ["Fusion", 11912, 387, 1185],
  "Luuk Herssen": ["Spectro", 10300, 462, 1112],
  "Lynae": ["Spectro", 12237, 375, 1197],
  "Mornye": ["Fusion", 15375, 287, 1356],
  "Mortefi": ["Fusion", 10025, 250, 1136],
  "Phoebe": ["Spectro", 10825, 412, 1258],
  "Phrolova": ["Havoc", 10775, 437, 1136],
  "Qingxiao": ["Aero", 10300, 462, 1112],
  "Qiuyuan": ["Aero", 12237, 375, 1197],
  "Rebecca": ["Electro", 11600, 400, 1173],
  "Roccia": ["Havoc", 12250, 375, 1197],
  "Rover (Aero)": ["Aero", 10775, 437, 1136],
  "Rover (Electro)": ["Electro", 10775, 437, 1136],
  "Rover (Havoc)": ["Havoc", 10825, 412, 1258],
  "Rover (Spectro)": ["Spectro", 11400, 375, 1368],
  "Sanhua": ["Glacio", 10062, 275, 941],
  "Shorekeeper": ["Spectro", 16712, 287, 1099],
  "Sigrika": ["Aero", 10775, 437, 1136],
  "Suisui": ["Glacio", 16712, 287, 1099],
  "Suoming": ["Electro", 10300, 462, 1112],
  "Taoqi": ["Havoc", 8950, 225, 1564],
  "Verina": ["Spectro", 14237, 337, 1099],
  "Xiangli Yao": ["Electro", 10625, 425, 1222],
  "Yangyang: Xuanling": ["Havoc", 11025, 425, 1148],
  "Yangyang": ["Aero", 10200, 250, 1099],
  "Yinlin": ["Electro", 11000, 400, 1283],
  "Youhu": ["Glacio", 9975, 262, 1051],
  "Yuanwu": ["Electro", 8525, 225, 1637],
  "Zani": ["Spectro", 10775, 437, 1136],
  "Zhezhi": ["Glacio", 12250, 375, 1197],
};
// someone newer than the list above: their element from the game files (encore.moe) and Lv 90 stats from their guide
// (or the game files), so every page treats them like the rest (setData calls this)
function kitsFill() {
  const els = (DATA && DATA.els) || {}, g8 = (DATA && DATA.g8 && DATA.g8.chars) || {}, have = new Set(Object.keys(KITS).map(nameKey));
  // the same name spelled another way ("Yangyang: Xuanling" / "Yangyang Xuanling") is the same resonator
  Object.keys(g8).forEach(n => { if (have.has(nameKey(n))) return; const el = els[nameKey(n)], b = (g8[n].base || []).map(Number);
    if (el && b.length === 3 && b[0] > 0) KITS[n] = [el, ...b]; });
}
function defaultKit(name) {
  const k = KITS[name], c = g8Char(name), gb = g8Build(name), ge = g8Er(name);   // e.g. Suisui: HP, healer, 260% Energy Regen
  const base = c && (c.base || []).length === 3 ? c.base.map(Number) : k ? k.slice(1, 4) : null;
  const heal = !!(gb && gb.mains && gb.mains.some(g => g.includes("heal")));   // their guide puts Healing Bonus on an echo
  const wpn = ownWeapon(name) || (gb && gb.wpn[0]) || "", ws = wpn ? wStats(wpn) : null;
  return Object.assign({ el: k ? k[0] : "Spectro", stat: (gb && gb.scale) || "atk", role: heal ? "heal" : "dps", b: 25, h: 25, s: 25, l: 25,
    er: ge || "", erRef: ge || 0, hp: base ? base[0] : 0, atk: base ? base[1] : 0, def: base ? base[2] : 0,
    wpn: ws ? wpn : "", wpnAtk: ws ? +ws.atk || 0 : 0, sig: !!ownWeapon(name), known: !!(k && base) }, g8Shares(name) || {});
}
// base stat = the character's own stat at Lv 90 (+ the weapon's ATK for ATK scalers); no echoes
function ecBaseParts(kit, S) {
  const d = KITS[EC.cur] ? defaultKit(EC.cur) : kit;
  const ownDef = d.known ? (kit.stat === "hp" ? d.hp : kit.stat === "def" ? d.def : d.atk) || 0 : 0;
  const own = S.cbase != null && S.cbase !== "" ? num(S.cbase) : ownDef;
  const hasSig = kit.stat === "atk" && !!d.known && !!d.wpn, sigOn = hasSig && S.sig !== false;
  const w = kit.stat !== "atk" ? 0 : sigOn ? num(d.wpnAtk) : num(S.wpnAtk);
  return { d, own, ownDef, hasSig, sigOn, w, base: own + w };
}
// an echo's level, +0 to +25 (none saved = +25). A substat unlocks at +5, +10, +15, +20 and +25. Main stats grow
// in even steps from a fifth of their +25 value at +0 (the flat ATK / HP one too).
const echoLv = e => { const v = parseInt(e && e.lv, 10); return isNaN(v) ? 25 : Math.max(0, Math.min(25, v)); };
const subCap = e => Math.floor(echoLv(e) / 5);
const lvVal = (max, lv, flat) => { if (!(max > 0)) return ""; const v = max * (.2 + .032 * lv); return flat ? Math.round(v) : +v.toFixed(1); };
const mainAt = (e, k) => lvVal((MAINS[e.cost].find(m => m[0] === k) || [0, 0])[1], echoLv(e));
const secAt = e => lvVal(SECOND[e.cost][1], echoLv(e), true);
const fixVals = e => { if (e && SECOND[e.cost]) { e.mainV = mainAt(e, e.main); e.secV = secAt(e); } return e; };
const ECHO_LV_OPTS = Array.from({ length: 26 }, (_, j) => 25 - j).map(v => [String(v), "+" + v + (v % 5 === 0 ? DOT + (v / 5) + (v === 5 ? " substat" : " substats") : "")]);
const lvClip = e => { const cap = subCap(e); e.subs.forEach((x, j) => { if (j >= cap) { x.k = ""; x.v = ""; } }); };
const mainBox = e => `<span class="fixv main" data-tip="Set by the echo's cost, level and main stat">${e.mainV === "" ? "-" : e.mainV + "%"}</span>`;
const newEcho = cost => ({ cost, main: MAINS[cost][0][0], mainV: MAINS[cost][0][1], secV: SECOND[cost][1], subs: [0, 1, 2, 3, 4].map(() => ({ k: "", v: "" })) });
// a substat can only be on an echo once (the game never rolls the same one twice)
const subTaken = (e, k, j) => !!k && e.subs.some((s, i) => i !== j && s.k === k);
const subOptsFor = (e, j) => [["", "(empty)"], ...SUBS.filter(([k]) => !subTaken(e, k, j)).map(([k, l]) => [k, l])];
// echoes saved before that rule: a repeat is cleared (the first one stays)
const dedupeSubs = e => { let ch = false; (e && e.subs || []).forEach((s, j) => { if (subTaken({ subs: e.subs.slice(0, j) }, s.k, -1)) { s.k = ""; s.v = ""; ch = true; } }); return ch; };
let EC = {};
try { EC = JSON.parse(store.get("wuwa.echo") || "{}") || {}; } catch (e) {}
EC.chars = EC.chars || {}; EC.kits = EC.kits || {};
if (Object.values(EC.chars).map(c => [dedupeSubs(c && c.A), dedupeSubs(c && c.B)].some(Boolean)).some(Boolean)) store.set("wuwa.echo", JSON.stringify(EC));
EC.cur = EC.cur || "Jiyan";
const ecSave = () => store.set("wuwa.echo", JSON.stringify(EC));
const ecKey = () => nameKey(EC.cur);
const ecKit = () => EC.kits[ecKey()] || defaultKit(EC.cur);
function ecChar() {
  const k = ecKey();
  const c = EC.chars[k] = EC.chars[k] || { S: {}, A: newEcho(4), B: newEcho(4) };
  fixVals(c.A); fixVals(c.B);
  return c;
}
function ecNames() {
  const m = new Map();   // one entry per character, preferring the spelling used in KITS
  const add = n => { if (n && !m.has(nameKey(n))) m.set(nameKey(n), n); };
  Object.keys(KITS).forEach(add);
  Object.values((DATA && DATA.roster) || {}).forEach(v => { if (!v.weapon && !NOT_UNITS.test(v.name) && !/rover/i.test(v.name)) add(v.name); });
  Object.keys(EC.kits).forEach(k => { const c = EC.kits[k]; if (c && c.name) add(c.name); });
  add(EC.cur);
  return [...m.values()].sort((a, b) => a.localeCompare(b));
}

// sum of the stats one echo gives (element DMG only counts if it matches the character)
function echoVec(e, el) {
  const v = {};
  const add = (k, x) => {
    x = parseFloat(x);
    if (!k || !isFinite(x)) return;
    if (k.indexOf("el:") === 0) { if (k.slice(3) === el) v.elem = (v.elem || 0) + x; return; }
    v[k] = (v[k] || 0) + x;
  };
  add(e.main, e.mainV); add(SECOND[e.cost][0], e.secV === 0 ? 0 : secAt(e));   // secV 0: main stat only
  e.subs.forEach(s => add(s.k, s.v));
  return v;
}
// damage (or healing) of the build, with one echo's stats taken off and another's put on
function evalBuild(S, kit, minus, plus) {
  const g = k => num(S[k]) - (minus[k] || 0) + (plus[k] || 0);
  const st = kit.stat, base = ecBaseParts(kit, S).base;
  const total = num(S.total) - (minus[st + "F"] || 0) - base * (minus[st + "P"] || 0) / 100 + (plus[st + "F"] || 0) + base * (plus[st + "P"] || 0) / 100;
  const cr = g("cr"), cd = g("cd"), er = g("er"), heal = g("heal"), elem = g("elem");
  const sh = [["basic", num(kit.b)], ["heavy", num(kit.h)], ["skill", num(kit.s)], ["lib", num(kit.l)]];
  const sum = sh.reduce((a, x) => a + Math.max(0, x[1]), 0);
  const typed = sum ? sh.reduce((a, x) => a + Math.max(0, x[1]) * g(x[0]), 0) / sum : 0;
  const crit = 1 + Math.min(100, Math.max(0, cr)) / 100 * (cd / 100 - 1);
  let out;
  if (kit.role === "heal") out = total * (1 + heal / 100);
  else out = total * (1 + (elem + typed) / 100) * crit;
  // one hit of each attack type at a 100% multiplier (average crit, before enemy DEF and RES)
  const types = sh.map(([k, share]) => ({ k, share: sum ? Math.max(0, share) / sum * 100 : 0, own: g(k), bonus: elem + g(k), hit: total * (1 + (elem + g(k)) / 100) * crit }));
  return { out, total, cr, cd, er, heal, elem, dmg: elem + typed, types };
}

// ---------- Sonata sets: which piece counts give a bonus, what it does, and which bonuses are plain stats
const setFx = n => (n && DATA && DATA.setFx && DATA.setFx[n]) || null;
function setTiers(n) {   // e.g. [2, 5] for Havoc Eclipse, [3] for Dream of the Lost
  const fx = setFx(n);
  if (fx) { const t = Object.keys(fx).map(Number).filter(x => x > 0).sort((a, b) => a - b); if (t.length) return t; }
  const p = (SONATAS.find(s => s[0] === n) || [n, 2])[1];
  return p === 2 ? [2, 5] : [p];
}
const FX_STAT = [[/^(Glacio|Fusion|Electro|Aero|Spectro|Havoc) DMG( Bonus)?$/i, s => "el:" + s.split(" ")[0][0].toUpperCase() + s.split(" ")[0].slice(1).toLowerCase()],
  [/^ATK$/i, "atkP"], [/^HP$/i, "hpP"], [/^DEF$/i, "defP"], [/^Energy Regen$/i, "er"], [/^Healing( Bonus)?$/i, "heal"],
  [/^Crit\.? Rate$/i, "cr"], [/^Crit\.? DMG$/i, "cd"], [/^Basic Attack DMG( Bonus)?$/i, "basic"], [/^Heavy Attack DMG( Bonus)?$/i, "heavy"],
  [/^Resonance Skill DMG( Bonus)?$/i, "skill"], [/^Resonance Liberation DMG( Bonus)?$/i, "lib"]];
// a bonus that is only stats with no condition ("Havoc DMG +10%.") becomes a stat vector; anything else returns null
function fxVec(text, el) {
  const parts = String(text || "").trim().replace(/\.$/, "").split(/\.\s+|;\s*|,\s*(?:and\s+)?|\s+and\s+/);
  const v = {};
  for (const p of parts) {
    const m = /^(.+?)\s*\+\s*(\d+(?:\.\d+)?)%$/.exec(p.trim());
    const hit = m && FX_STAT.find(([re]) => re.test(m[1].trim()));
    if (!hit) return null;
    const k = typeof hit[1] === "function" ? hit[1](m[1].trim()) : hit[1];
    if (k.indexOf("el:") === 0) { if (k.slice(3) === el) v.elem = (v.elem || 0) + parseFloat(m[2]); }
    else v[k] = (v[k] || 0) + parseFloat(m[2]);
  }
  return v;
}
const addVec = (a, b) => { const o = Object.assign({}, a); Object.entries(b || {}).forEach(([k, x]) => o[k] = (o[k] || 0) + x); return o; };
// a build's Sonata pieces as the game counts them: a second copy of the same echo doesn't count toward its set
function setPieces(echoes) {
  const seen = new Set();
  return (echoes || []).filter(q => { if (!q || !q.set) return false; if (!q.echo) return true; const k = q.set + "|" + q.echo; if (seen.has(k)) return false; seen.add(k); return true; }).map(q => ({ n: q.set, c: 1 }));
}
// echoes worn twice (or more) with a set: names, for a warning
function dupEchoes(echoes) {
  const c = {}; (echoes || []).forEach(q => { if (q && q.set && q.echo) c[q.echo] = (c[q.echo] || 0) + 1; });
  return Object.keys(c).filter(k => c[k] > 1);
}
const dupWarn = echoes => dupEchoes(echoes).map(n => { const x = echoByName(n); return `Two ${x ? x.n : n}: the game counts the same echo only once toward its Sonata set, so one of them adds nothing to the set bonus. Swap one for a different echo of that set.`; });
function setCounts(list) { const c = {}; list.forEach(x => { const k = num(x.c); if (x.n && k > 0) c[x.n] = (c[x.n] || 0) + k; }); return c; }
const onTiers = cnt => Object.entries(cnt).flatMap(([n, c]) => setTiers(n).filter(t => c >= t).map(t => [n, t]));
// echoes whose set adds nothing (past a 3-piece set's 3rd, or 3-4 pieces of a 2/5-piece set)
function setWaste(cnt) {
  const notes = [], total = Object.values(cnt).reduce((a, x) => a + x, 0);
  if (total > 5) notes.push(`That's ${total} echoes, but a Resonator only wears 5.`);
  Object.entries(cnt).forEach(([n, c]) => {
    const tiers = setTiers(n), max = tiers[tiers.length - 1], used = tiers.filter(t => t <= c).pop() || 0;
    if (c > max) notes.push(`${n} only has a ${tiers.join("- and ")}-piece bonus, so ${c - max} of these ${c} echoes ${c - max === 1 ? "gives" : "give"} nothing from the set.`
      + (max === 3 ? ` The usual setup is 3 ${n} + 2 echoes of a 2-piece set, so both bonuses are on.` : ""));
    else if (used && c > used) notes.push(`${c} ${n}: the ${used}-piece bonus is on and the next one needs ${tiers.find(t => t > c)}, so ${c - used} of them ${c - used === 1 ? "gives" : "give"} nothing from the set yet.`);
  });
  return notes;
}

const fld = (path, label, val, opts = {}) => `<label class="field">${opts.help ? labelQ(label, opts.help) : `<span title="${esc(label)}">${label}</span>`}<input class="inp" type="number" step="any" data-p="${path}" value="${esc(val == null ? "" : val)}" placeholder="${opts.ph || ""}"></label>`;
const sel = (path, options, val, attrs = "", opts = {}) => csel(`data-p="${path}" ${attrs}`, options, val, opts);

function renderEchoKit() {
  const kit = ecKit(), names = ecNames();
  const status = !kit.known && !EC.kits[ecKey()] ? `<p class="note warn" style="margin:0 0 16px">I don't know ${esc(EC.cur)}'s kit (they came out after what I know about the game). Set how they deal damage below; it's saved for next time.</p>`
    : "";
  // source links in one short row; what they mean is in the "?" by the title
  const links = [guideBtn(g8Char(EC.cur)),
    officialReview(EC.cur) ? wwBtn(officialReview(EC.cur)) : ""].filter(Boolean);
  const src = `the damage types in ${EC.cur}'s recommended substats`;
  const kitHelp = (KITS[EC.cur] || g8Shares(EC.cur)) && !EC.kits[ecKey()] ? `Defaults: ${src}${g8Er(EC.cur) ? ", and the recommended Energy Regen" : ""}. Change them if you build ${EC.cur} differently.`
    : EC.kits[ecKey()] ? `You changed ${EC.cur}'s kit; it's saved. "Reset to default" brings back the default values.`
    : `Set how ${EC.cur} deals damage; it's saved for next time.`;
  const dmg = kit.role === "heal" ? "" : `<h3 style="margin-top:20px">Where their damage comes from (%)</h3>
    <div class="form">${fld("kit.b", "Basic Attack", kit.b)}${fld("kit.h", "Heavy Attack", kit.h)}${fld("kit.s", "Resonance Skill", kit.s)}${fld("kit.l", "Resonance Liberation", kit.l)}</div>`;
  $("ecKit").innerHTML = `<div class="panel-head"><h2 class="hq">Character${qi(kitHelp)}</h2>${EC.kits[ecKey()] ? `<button class="lnk" id="ecKitReset">Reset to default</button>` : ""}</div>
    <div class="form" style="margin-bottom:16px"><div class="field" style="grid-column:1/-1"><span>Resonator</span>${sel("cur", names.map(n => [n, n + (KITS[n] || EC.kits[nameKey(n)] ? "" : "  (set up)")]), EC.cur, 'data-re="1"')}</div></div>
    ${links.length ? `<div class="src-links">${links.join("")}</div>` : ""}${status}
    <div class="form">
      <div class="field"><span>Element</span>${sel("kit.el", ELEMENTS.map(e => [e, e]), kit.el, 'data-re="1"', { icon: typeIcon })}</div>
      <div class="field"><span>Scales with</span>${sel("kit.stat", [["atk", "ATK"], ["hp", "HP"], ["def", "DEF"]], kit.stat, 'data-re="1"')}</div>
      <div class="field"><span>Role</span>${sel("kit.role", [["dps", "Damage"], ["heal", "Healing"]], kit.role, 'data-re="1"')}</div>
      ${fld("kit.er", "Energy Regen goal %", kit.er, { ph: "optional", help: "The result warns you if a swap drops Energy Regen below this, so their Liberation may not be ready on rotation." + (g8Er(EC.cur) ? "\n\n" + g8Er(EC.cur) + "% is recommended for " + EC.cur + "." : "") })}
    </div>${dmg}`;
  if ($("ecKitReset")) $("ecKitReset").onclick = () => { delete EC.kits[ecKey()]; ecSave(); renderEchoes(); };
}
function renderEchoStats() {
  const kit = ecKit(), S = ecChar().S, sl = SCALE_LABEL[kit.stat];
  // Base: the character's Lv 90 stat, filled in; ATK scalers get a signature-weapon switch (off = type your weapon's ATK)
  const B = ecBaseParts(kit, S);
  const ownVal = S.cbase != null && S.cbase !== "" ? S.cbase : (B.ownDef || "");
  let base = `<div class="field">${labelQ("Base " + sl, "", "ecBaseQ")}
    <input class="inp" type="number" step="any" data-p="S.cbase" value="${esc(ownVal)}" placeholder="Lv 90 ${sl}">`;
  if (kit.stat === "atk") {
    if (B.hasSig) base += `<button type="button" class="sw" role="switch" aria-checked="${B.sigOn}" data-sw="sig"><i></i><span>${B.d.sig ? "Signature weapon" : "Best weapon"}<small>${esc(B.d.wpn)} +${fmt(B.d.wpnAtk)} ATK</small></span></button>`;
    if (!B.sigOn) base += `<input class="inp" type="number" step="any" data-p="S.wpnAtk" value="${esc(S.wpnAtk == null ? "" : S.wpnAtk)}" placeholder="Your weapon's ATK">`;
  }
  base += `</div>`;
  const rows = [["total", "Total " + sl], ["cr", "Crit Rate %"], ["cd", "Crit DMG %"]];
  if (kit.role === "heal") rows.push(["heal", "Healing Bonus %"]);
  else rows.push(["elem", kit.el + " DMG Bonus %"], ["basic", "Basic Attack DMG %"], ["heavy", "Heavy Attack DMG %"], ["skill", "Resonance Skill DMG %"], ["lib", "Resonance Liberation DMG %"]);
  rows.push(["er", "Energy Regen %"]);
  // first visit with an empty sheet: take the stats from their build card if it has them
  const bb = BUILDS[ecKey()];
  if (ecBuild() && !["total", "cr", "cd", "elem", "er"].some(k => S[k] !== "" && S[k] != null)) { fillFromBuild(S, kit, bb); ecSave(); }
  // the Sonata sets worn on all 5 echoes; filled from their build card the first time if there is one
  if (!S.sets) {
    const bb = BUILDS[ecKey()], cnt = bb ? setCounts(setPieces(bb.echoes)) : {};
    S.sets = Object.entries(cnt).sort((a, b) => b[1] - a[1]).map(([n, c]) => ({ n, c: String(c) }));
  }
  while (S.sets.length < 3) S.sets.push({ n: "", c: "" });
  const REC = recSets(EC.cur);
  const setRows = S.sets.slice(0, 3).map((x, i) => `<div class="erow sets">${sel(`S.sets.${i}.n`, recFirst([["", "(none)"], ...SONATAS.map(([n]) => [n, n])], REC), x.n, "", { search: true, icon: setIconSrc, rec: REC })}
    ${sel(`S.sets.${i}.c`, [["", "Pieces"], ...[1, 2, 3, 4, 5].map(k => [String(k), k + (k === 1 ? " echo" : " echoes")])], x.c)}</div>`).join("");
  $("ecStats").innerHTML = `<div class="panel-head"><h2 class="hq">Current Stats${qi("Copy these from the character's Attributes screen, wearing the echo you're thinking of replacing." + (bb ? "\n\n\"Fill from build\" copies the stats and Sonata sets from their build card: the ones you typed there, else the ones worked out from its weapon, echoes and skill tree." : ""))}</h2>
      ${ecBuild() ? `<button class="btn-sm" data-fillb>Fill from build</button>` : ""}</div>
    <div class="form">${base}${rows.map(([k, l, o]) => fld("S." + k, l, S[k], o || {})).join("")}</div>
    <h3 class="hq" style="margin-top:20px">Sonata sets you're wearing${qi("Count all 5 echoes, including the one you're thinking of replacing. Filled in from their build card if you made one.\n\nA set's bonus turns on at its piece count: most sets at 2 and 5, some at 3 (like Dream of the Lost) or 1. Pieces past that do nothing.")}</h3>
    ${setRows}<div id="ecSetNote"></div>`;
}
// the resonator's build card (Collection > click them), if it has anything filled in
// a cost change keeps the main stat when the new cost can have it
const keepMain = (e, k) => { if (k && (MAINS[e.cost] || []).some(m => m[0] === k)) setMain(e, k); return e; };
const ecBuild = () => { const bb = BUILDS[ecKey()]; return bb && bb.echoes && bb.echoes.some(q => q.echo || q.set || q.subs.some(s => s.k)) ? bb : null; };
const buildHasStats = bb => !!(bb && bb.stats && Object.values(bb.stats).some(v => v !== "" && v != null));
const buildCalcFor = (key, b) => { try { const I = buildInfoFor(key, b); return calcStats(I.name, b, I.wr, I.el); } catch (e) { return {}; } };
// copy a build's stats and sets into the checker (Total = the stat the kit scales with): the stats typed on the build,
// else the ones worked out from its weapon, echoes and skill tree (the grey numbers on the Build page)
function fillFromBuild(S, kit, bb) {
  const ty = bb.stats || {}, typed = k => ty[k] !== "" && ty[k] != null;
  let C = {}; try { const I = buildInfoFor(ecKey(), bb); C = calcStats(I.name, bb, I.wr, I.el); } catch (e) { }
  const st = {}; Object.keys(Object.assign({}, C, ty)).forEach(k => { st[k] = typed(k) ? ty[k] : C[k]; });
  const map = { total: st[kit.stat], cr: st.cr, cd: st.cd, elem: st.elem, heal: st.heal, er: st.er, basic: st.basicD, heavy: st.heavyD, skill: st.skillD, lib: st.libD };
  Object.entries(map).forEach(([k, v]) => { if (v !== "" && v != null) S[k] = v; });
  const cnt = setCounts(setPieces(bb.echoes));
  if (Object.keys(cnt).length) S.sets = Object.entries(cnt).sort((a, b) => b[1] - a[1]).map(([n, c]) => ({ n, c: String(c) }));
}
const ecBagAll = { on: false };
function renderEchoCard(which) {
  const e = ecChar()[which], kit = ecKit();
  const sec = SECOND[e.cost];
  // Equipped Echo: pick one of the five echoes on their build card instead of typing it again
  const bb = which === "A" ? ecBuild() : null;
  const fromRow = bb ? `<h3 class="hq">From ${esc(EC.cur)}'s build${qi("Click one of the echoes on their build card to fill this one in. You can still change anything after.\n\nIf the New Echo comes out better, press Equip on it: it goes on their build in place of this one, and the two cards trade places. Stats typed on the build move by the difference.")}</h3>
    <div class="bd-slots ec-from">${bb.echoes.map((q, i) => {
      const xi = echoByName(q.echo), si = setIconSrc(q.set);
      return `<div class="bd-slotw ${e.from === i ? "on" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${e.from === i ? "on" : ""}" data-from="${i}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo " + (i + 1)) + (q.set ? DOT + q.set : ""))}">
        ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">${q.cost}</span>`}<span class="cost">${q.cost}</span>
        ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</button><span>CV ${echoCV(q).toFixed(1)}</span></div>`;
    }).join("")}</div>` : "";
  // New Echo: pick one from the Bag (the same cost as the equipped one, or every cost), graded for this resonator
  let bagRow = "";
  if (which === "B" && BAG.length) {
    const cost = +ecChar().A.cost, mine = BAG.map((q, n) => ({ q, n })).filter(o => o.q.echo || o.q.subs.some(x => x.k)), same = mine.filter(o => +o.q.cost === cost);
    const all = ecBagAll.on || !same.length, L = all ? mine : same, bx = buildCtx()[ecKey()];
    let G = {};
    if (bx) { try { const F = bagFits({ [ecKey()]: bx }); L.forEach(o => { const y = F[o.n][0]; if (y) G[o.n] = y.s; }); } catch (er) { } }
    L.sort((a, b) => (all ? +b.q.cost - +a.q.cost : 0) || (G[b.n] ?? -1) - (G[a.n] ?? -1));
    bagRow = `<div class="ec-bagh"><h3 class="hq">From your Bag${qi("Click one of the echoes in your Bag to fill this one in, graded for " + EC.cur + ". You can still change anything after.\n\nPress Equip if it comes out better: it goes on their build, and the echo it replaces goes into your Bag in its place, like in the game.")}</h3>
      ${same.length && same.length < mine.length ? segSw("ecBagAll", [["same", "Cost " + cost], ["all", "All costs"]], all ? "all" : "same", "data-ecbagall") : ""}</div>
    <div class="bd-slots ec-from ec-frbag">${L.length ? L.map(({ q, n }) => {
      const xi = echoByName(q.echo), si = setIconSrc(q.set), on = e.bag === n;
      return `<div class="bd-slotw ${on ? "on" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${on ? "on" : ""}" data-frombag="${n}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo") + (q.set ? DOT + q.set : ""))}">
        ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">${q.cost}</span>`}<span class="cost">${q.cost}</span>
        ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</button>${n in G ? gradePill(gradeOf(G[n])) : `<span>CV ${echoCV(q).toFixed(1)}</span>`}</div>`;
    }).join("") : `<span class="note">No echoes in your Bag yet.</span>`}</div>`;
  }
  // which echo it is: any echo that can have its Sonata set, 4-costs first
  const eOpts = [["", "Not picked"], ...echoList().filter(x => !e.set || !(x.s || []).length || x.s.includes(e.set) || x.n === e.echo)
    .sort((a, b) => b.c - a.c || a.n.localeCompare(b.n)).map(x => [x.n, x.n + "  (Cost " + x.c + ")"])];
  // New Echo: put it on the build in place of the equipped one (when that one came from the build)
  const eqB = which === "B" ? ecBuild() : null, eA = ecChar().A, slot = eqB && eA.from != null ? eqB.echoes[eA.from] : null;
  const room = slot ? costRoom(eqB, eA.from) : 0, hasSubs = e.subs.some(x => x.k);
  const eqTip = !slot ? "" : +e.cost > room ? `A ${e.cost}-cost echo doesn't fit: ${EC.cur}'s other echoes leave room for cost ${room}.`
    : !e.echo ? "Pick which echo it is first." : !hasSubs ? "Add its substats first."
    : `Puts this echo on ${EC.cur}'s build in place of ${eA.echo || "echo " + (eA.from + 1)}, and moves that one here so you can compare back. ${e.bag != null && BAG[e.bag] && echoSig(BAG[e.bag]) === echoSig(e) ? "It comes out of your Bag, and the one it replaces goes in. " : ""}Undo is at the bottom of the page for a few seconds.`;
  const equip = slot ? `<button class="btn-sm go" data-equip${+e.cost <= room && e.echo && hasSubs ? "" : " disabled"} data-tip="${esc(eqTip)}">Equip on ${esc(EC.cur)}</button>` : "";
  $("ec" + which).innerHTML = `<div class="panel-head"><h2>${which === "A" ? "Equipped Echo" : "New Echo"}</h2><div class="hq"><span class="note" id="ecWorth${which}"></span>${equip}<button class="btn-sm" data-clear="${which}">Clear</button></div></div>
    ${fromRow}${bagRow}<h3>Echo</h3>${sel(which + ".echo", eOpts, e.echo || "", 'data-re="1"', { search: true, icon: v => { const x = echoByName(v); return (x && x.i) || ""; } })}
    <h3 class="hq" style="margin-top:16px">Main stat${qi("Set the echo's level under the cost: a substat unlocks every 5 levels, and the main stat values follow the cost, level and stat.")}</h3>
    <div class="erow three">${sel(which + ".cost", [[4, "Cost 4"], [3, "Cost 3"], [1, "Cost 1"]], e.cost, 'data-re="1"')}
      ${(RM => sel(which + ".main", recFirst(MAINS[e.cost].map(([k]) => [k, STAT_LABEL[k]]), RM), e.main, 'data-re="1"', { search: true, rec: RM }))(recMainMap(EC.cur, ecKit().el, e.cost))}
      ${mainBox(e)}</div>
    <div class="erow three">${sel(which + ".lv", ECHO_LV_OPTS, String(echoLv(e)), 'data-re="1"')}<span class="fixed">${STAT_LABEL[sec[0]]}</span><span class="fixv" data-tip="Set by the echo's cost and level">${fmt(secAt(e))}</span></div>
    <h3 style="margin-top:16px">Sonata</h3>
    ${sel(which + ".set", recFirst([["", "No set"], ...SONATAS.map(([n]) => [n, n])], recSets(EC.cur)), e.set || "", "", { search: true, icon: setIconSrc, rec: recSets(EC.cur) })}
    <h3 style="margin-top:16px">Substats</h3>
    ${e.subs.map((s, i) => i >= subCap(e) ? `<div class="erow"><div class="sub-lock">${LOCK_SVG}<span>Unlocks at +${(i + 1) * 5}</span></div></div>` : `<div class="erow">${sel(`${which}.subs.${i}.k`, subOptsFor(e, i), s.k, 'data-re="1"', { search: true })}${sel(`${which}.subs.${i}.v`, rollOpts(s.k, s.v), s.v === "" || s.v == null ? "" : String(num(s.v)))}</div>`).join("")}
    `;
}
function renderEchoOut() {
  const kit = ecKit(), c = ecChar(), S = c.S;
  if ($("ecSetNote")) $("ecSetNote").innerHTML = setWaste(setCounts(S.sets || [])).map(w => `<p class="note warn" style="margin:8px 0 0">${esc(w)}</p>`).join("");
  const A = echoVec(c.A, kit.el), B = echoVec(c.B, kit.el);
  const rolls = e => e.subs.reduce((a, s) => { const d = SUBS.find(x => x[0] === s.k); return a + (d && num(s.v) > 0 ? num(s.v) / d[2] : 0); }, 0);
  const Bp = ecBaseParts(kit, S);
  const slb = SCALE_LABEL[kit.stat], who = Bp.ownDef ? EC.cur + "'s" : "Your character's";
  if ($("ecBaseQ")) $("ecBaseQ").dataset.tip = `${who} own ${slb} at Lv 90, without weapon or echoes.\n\n`
    + (kit.stat !== "atk" ? `${slb}% boosts this ${fmt(Bp.base)}.` : Bp.w > 0 ? `ATK% boosts ${fmt(Bp.base)} (${fmt(Bp.own)} + ${fmt(Bp.w)} from the weapon).` : "Turn on the signature weapon or enter your weapon's ATK below.");
  if (!(num(S.total) > 0) || !(Bp.base > 0)) {
    $("ecOut").innerHTML = `<div class="panel-head"><h2>Result</h2></div><p class="note" style="margin:0">Enter at least the character's Base and Total ${SCALE_LABEL[kit.stat]} (and their crit stats) to compare the two echoes.</p>`;
    $("ecWorthA").textContent = ""; $("ecWorthB").textContent = "";
    return;
  }
  // Sonata sets: which bonuses the swap turns off or on. Plain stat bonuses go into the numbers;
  // ones with a condition can't be a number, so they decide the verdict instead.
  const worn = setCounts(S.sets || []), aSet = c.A.set || "", bSet = c.B.set || "";
  const after = Object.assign({}, worn);
  if (aSet) after[aSet] = Math.max(0, (after[aSet] || 0) - 1);
  if (bSet) after[bSet] = (after[bSet] || 0) + 1;
  const key = ([n, t]) => n + "|" + t, tb = onTiers(worn), ta = onTiers(after);
  const lostT = tb.filter(x => !ta.some(y => key(y) === key(x))), gainT = ta.filter(x => !tb.some(y => key(y) === key(x)));
  let lostV = {}, gainV = {};
  const setChg = [...lostT.map(x => [x, false]), ...gainT.map(x => [x, true])].map(([[n, t], on]) => {
    const text = (setFx(n) || {})[t] || "", v = fxVec(text, kit.el);
    if (v) { if (on) gainV = addVec(gainV, v); else lostV = addVec(lostV, v); }
    return { n, t, on, text, plain: !!v };
  });
  const condLost = setChg.filter(x => !x.on && !x.plain), condGain = setChg.filter(x => x.on && !x.plain);
  const now = evalBuild(S, kit, {}, {}), bare = evalBuild(S, kit, A, {}), swap = evalBuild(S, kit, addVec(A, lostV), addVec(B, gainV)), mE = snapMotion($("ecOut"));
  const gain = swap.out / now.out - 1;
  const worth = x => (x >= 0 ? "+" : "") + (x * 100).toFixed(1) + "%";
  const noun = kit.role === "heal" ? "healing" : "damage";
  $("ecWorthA").textContent = `Worth ${worth(now.out / bare.out - 1)} ${noun}${DOT}${rolls(c.A).toFixed(1)} sub rolls`;
  $("ecWorthB").textContent = `Worth ${worth(swap.out / bare.out - 1)} ${noun}${DOT}${rolls(c.B).toFixed(1)} sub rolls`;
  let verdict = gain > .005 ? ["t-good", "Swap it in"] : gain < -.005 ? ["t-bad", "Keep the equipped echo"] : ["t-mid", "About the same"];
  // a set bonus with a condition (Dream of the Lost, most 5-piece bonuses) is usually worth more than a few % of stats
  if (condLost.length) verdict = ["t-bad", "Keep the equipped echo"];
  else if (condGain.length && gain > -.05) verdict = ["t-good", "Swap it in"];
  const f1 = x => (Math.round(x * 10) / 10).toLocaleString("en-US");
  const row = (l, a, b, unit = "", o = {}) => {
    const d = b - a, cls = Math.abs(d) < .05 ? "muted" : "";
    const cell = x => o.onlyChange ? `<span class="muted">&ndash;</span>` : f1(x) + unit;
    return `<tr${o.dim ? ` class="dim"` : ""}><td>${l}${o.tip ? qi(o.tip) : ""}</td><td class="num muted">${cell(a)}</td><td class="num">${cell(b)}</td><td class="num ${cls} ${d > .05 ? "t-good" : d < -.05 ? "t-bad" : ""}">${d > 0 ? "+" : ""}${f1(d)}${unit}</td></tr>`;
  };
  // every stat the swap changes, including ones this character has no use for
  const delta = addVec(addVec(B, gainV), Object.fromEntries(Object.entries(addVec(A, lostV)).map(([k, x]) => [k, -x])));
  const TYPE_BONUS = { basic: "Basic Attack DMG Bonus", heavy: "Heavy Attack DMG Bonus", skill: "Resonance Skill DMG Bonus", lib: "Resonance Liberation DMG Bonus" };
  const dmgRows = kit.role === "heal" ? row("Healing Bonus", now.heal, swap.heal, "%") : [
    row(kit.el + " DMG Bonus", now.elem, swap.elem, "%"),
    ...now.types.map((t, i) => row(TYPE_BONUS[t.k], t.own, swap.types[i].own, "%", t.share ? {} : { dim: 1, tip: `${EC.cur}'s ${TYPE_BONUS[t.k].replace(" DMG Bonus", "")} share is 0% (set under Character), so this doesn't change their damage.` })),
    row("DMG Bonus, overall", now.dmg, swap.dmg, "%", { tip: `${kit.el} DMG Bonus plus each attack type's bonus, weighted by how much of ${EC.cur}'s damage that type deals. This is the bonus the damage % above uses.` })].join("");
  const UNUSED = { atkP: "ATK", atkF: "ATK", hpP: "HP", hpF: "HP", defP: "DEF", defF: "DEF" };
  const unusedRows = Object.entries(UNUSED).filter(([k, n]) => n.toLowerCase() !== kit.stat && Math.abs(delta[k] || 0) >= .05)
    .map(([k]) => row(STAT_LABEL[k].replace(/ %$/, k.endsWith("P") ? "%" : ""), 0, delta[k], k.endsWith("P") ? "%" : "", { dim: 1, onlyChange: 1, tip: `${EC.cur}'s damage scales with ${SCALE_LABEL[kit.stat]}, so this stat doesn't change it.` })).join("")
    + (kit.role !== "heal" && Math.abs(delta.heal || 0) >= .05 ? row("Healing Bonus", now.heal, swap.heal, "%", { dim: 1, tip: `Doesn't change ${EC.cur}'s damage.` }) : "");
  const warns = [];
  const erGoal = num(kit.er, 0);
  if (erGoal && swap.er < erGoal) warns.push(`Energy Regen drops to ${f1(swap.er)}%, below your goal of ${f1(erGoal)}%: their Liberation may not be ready on rotation.`);
  if (swap.cr > 100) warns.push(`Crit Rate would be ${f1(swap.cr)}%: anything over 100% is wasted.`);
  if (c.A.cost !== c.B.cost) warns.push(`Different cost (${c.A.cost} vs ${c.B.cost}): check the team still fits the 12-cost limit.`);
  if (B.elem == null && String(c.B.main).indexOf("el:") === 0) warns.push(`The new echo's ${STAT_LABEL[c.B.main]} doesn't match ${esc(EC.cur)}'s element (${kit.el}), so it adds nothing.`);
  const hasSets = Object.keys(worn).length > 0;
  if (hasSets && aSet && !worn[aSet]) warns.push(`The equipped echo is ${esc(aSet)}, but your sets above have no ${esc(aSet)}: add it so the swap is counted right.`);
  if (!hasSets && (aSet || bSet) && aSet !== bSet) warns.push(`Add the Sonata sets you're wearing (under Current Stats) to see what the swap does to your set bonuses.`);
  if (hasSets) setWaste(after).filter(w => !setWaste(worn).includes(w)).forEach(w => warns.push("After the swap: " + esc(w)));
  // where the change lands: one hit of each attack type now and after the swap, weighted rows first
  const TYPE_NAME = { basic: "Basic Attack", heavy: "Heavy Attack", skill: "Resonance Skill", lib: "Resonance Liberation" };
  const typeRows = kit.role === "heal" ? [] : now.types.map((t, i) => ({ t, a: swap.types[i] })).sort((x, y) => y.t.share - x.t.share);
  const pc = (a, b) => { const d = (b / a - 1) * 100; return Math.abs(d) < .05 ? `<span class="muted">0%</span>` : `<span class="${d > 0 ? "t-good" : "t-bad"}">${d > 0 ? "+" : ""}${d.toFixed(1)}%</span>`; };
  const typeHtml = typeRows.length ? `<h3 class="hq" style="margin:22px 0 10px">Damage by attack type${qi("One hit of each type with a 100% skill multiplier, using average crit, before enemy DEF and RES. Your real hits are this times the move's multiplier, so the change % is the part to look at.\n\nThe share is how much of " + EC.cur + "'s damage comes from that type (set under Character); the overall % above is these changes weighted by it.\n\nForte Circuit moves count as Basic, Heavy, Skill or Liberation DMG depending on the move, so they're inside these rows.")}</h3>
    <div class="tw"><table class="diff types"><tbody>
      <tr><td class="muted">Type</td><td class="num muted">Share</td><td class="num muted">Now</td><td class="num muted">After swap</td><td class="num muted">Change</td></tr>
      ${typeRows.map(({ t, a }) => `<tr class="${t.share ? "" : "dim"}"><td>${TYPE_NAME[t.k]}<div class="share"><i style="width:${t.share.toFixed(1)}%"></i></div></td>
        <td class="num muted">${Math.round(t.share)}%</td><td class="num muted">${fmt(Math.round(t.hit))}</td><td class="num">${fmt(Math.round(a.hit))}</td><td class="num">${pc(t.hit, a.hit)}</td></tr>`).join("")}
    </tbody></table></div>` : "";
  // what the swap does to set bonuses
  const setHtml = setChg.length ? `<div class="set-chg">${setChg.map(x => `<div class="sc ${x.on ? "on" : "off"}">
      ${setIconSrc(x.n) ? `<img src="${esc(setIconSrc(x.n))}" alt="">` : ""}<div><b>${x.on ? "Completes" : "Breaks"} ${esc(x.n)} ${x.t}-piece</b>
      <span>${esc(x.text)}${x.plain ? DOT + "counted in the numbers" : DOT + (x.on ? "a reason to swap" : "a reason to keep it")}</span></div></div>`).join("")}</div>` : "";
  $("ecOut").innerHTML = `<div class="panel-head"><h2 class="hq">Result${qi(`Damage = ${SCALE_LABEL[kit.stat]} x (1 + DMG Bonus) x average crit; healing = ${SCALE_LABEL[kit.stat]} x (1 + Healing Bonus).\n\nSonata sets: plain stat bonuses (like Havoc DMG +10%) are counted in the numbers. Bonuses with a condition (like Dream of the Lost's) can't be a number, so breaking one makes the verdict Keep, and completing one makes it Swap.\n\nNot counted: the main echo's active skill and buffs from teammates.`)}</h2></div>
    <div class="verdict"><span class="num ${verdict[0]}">${worth(gain)}</span><span class="what ${verdict[0]}">${verdict[1]}</span><span class="note">${condLost.length ? noun + " from stats, but the swap breaks a set bonus" : condGain.length && gain > -.05 ? noun + " from stats, and the swap completes a set bonus" : noun + " after swapping"}</span></div>
    <div class="tw"><table class="diff"><tbody>
      <tr><td class="muted">Stat</td><td class="num muted">Now</td><td class="num muted">After swap</td><td class="num muted">Change</td></tr>
      ${row("Total " + SCALE_LABEL[kit.stat], now.total, swap.total)}
      ${row("Crit Rate", now.cr, swap.cr, "%")}${row("Crit DMG", now.cd, swap.cd, "%")}
      ${dmgRows}
      ${row("Energy Regen", now.er, swap.er, "%")}
      ${unusedRows}
    </tbody></table></div>
    ${typeHtml}
    ${setHtml}
    ${warns.map(w => `<p class="note warn" style="margin:0 0 6px">${w}</p>`).join("")}`;
  playMotion($("ecOut"), mE);
}
