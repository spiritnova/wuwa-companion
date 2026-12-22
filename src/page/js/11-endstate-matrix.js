// ================================================================== Endstate Matrix: this phase's bosses, buffs and boosted
// resonators (from game8's Matrix pages), and the teams you can field for it. A team fights until it falls or runs out of
// time, then the next one carries on against the same boss (its HP carries over). Everyone has 1 Vigor (one team) except
// the 2-Vigor supports and this phase's emergency resonator. No damage simulation: teams are ranked by how good game8
// rates their members, how built yours are, the buff they're listed under, boosts and the boss they'll likely meet; the
// points you log after a run take over from that guess.
const MX = () => DATA && DATA.mx && arr(DATA.mx.bosses).length && arr(DATA.mx.buffs).length ? DATA.mx : null;
const mxAll = (() => { try { return JSON.parse(store.get("wuwa.mx") || "{}") || {}; } catch (e) { return {}; } })();
const mxSave = () => store.set("wuwa.mx", JSON.stringify(mxAll));
// per Matrix version: run = the teams sent in this run ({ k: their character keys, pts }), sc = points per trio of characters
// (kept across runs), reach = the furthest boss you got to (a position: 0 is the first boss, N the first one of round 2)
const mxS = () => { const v = (MX() || {}).ver || "?"; const s = mxAll[v] = mxAll[v] || {}; s.sc = s.sc || {}; if (s.at == null) s.at = -1;
  // older saves: teams marked used by their key ("a+b+c@buff"), points by that key
  if (s.used) { if (!s.run) s.run = arr(s.used).map(k => ({ k: String(k).split("@")[0].split("+"), pts: +s.sc[k] || 0 })); delete s.used; }
  Object.keys(s.sc).forEach(k => { if (k.includes("@")) { const n = k.split("@")[0]; s.sc[n] = Math.max(s.sc[n] || 0, s.sc[k]); delete s.sc[k]; } });
  s.run = arr(s.run); return s; };
const mxKey = keys => keys.slice().sort().join("+");
// Vigor belongs to the character, not the element: every Rover is the same one (you just switch its element)
const mxU = k => /^rover/.test(k) ? "rover" : k;
let mxLog = null;   // the "Log a team" form while it's open: { m: [three character keys], pts }
const mxBuffL = n => String(n || "").replace(/^Enhancement:\s*/i, "").replace(/\s*Enhancement$/i, "") || n;
const MX_KEYS = [["tune break", "tune"], ["negative status", "negative"], ["unison", "unison"], ["echo skill", "echo"]];
// the game's icons for those weak points (from the wiki, with the item pictures)
const MX_IC = { tune: "mx-tune", negative: "mx-neg", unison: "mx-unison", echo: "mx-echo" };
const mxIc = w => { const k = MX_IC[w], src = k && DATA && DATA.items && DATA.items[k]; return src ? `<img class="mx-mi${w === "negative" ? " col" : ""}" src="${esc(src)}" alt="">` : ""; };
const mxMech = b => arr(b.mech).join(" ").toLowerCase();
function mxBoost(M, n) {
  const b = arr(M.boost).find(x => nameKey(x.c) === nameKey(n)); if (!b) return null;
  const p = /total DMG/i.test(b.fx) ? /(\d+)%/.exec(b.fx) : null;
  return { b, dmg: p ? +p[1] / 100 : 0, vig: /\+\s*1 Vigor/i.test(b.fx) };
}
// how well team T suits boss b: its main DPS's element against the boss's resistance, its buff against the boss's weak point
function mxFit(M, T, b) {
  let f = 1; const good = [], bad = [];
  const el = elOf(T.mem[0]);
  if (b.el && el && el === b.el) { f *= .75; bad.push(`resists ${el}`); }
  const mech = mxMech(b), bf = M.buffs[T.bi] || { n: "", fx: [] }, bn = bf.n.toLowerCase(), bx = arr(bf.fx).join(" ").toLowerCase(), note = String(T.note || "").toLowerCase();
  MX_KEYS.forEach(([k, w]) => {
    if (!mech.includes(w)) return;
    if (bn.includes(k)) { f *= 1.3; good.push(`weak to ${mxBuffL(bf.n)}`); }
    else if (bx.includes(w)) { const sure = note.includes(w); f *= sure ? 1.3 : 1.12; good.push(sure ? `weak to ${k.replace(/^./, c => c.toUpperCase())}` : `may be weak to this team's ${k.replace(/^./, c => c.toUpperCase())}`); }
  });
  return { f, good, bad };
}
function mxPlan(M) {
  const own = ownedRes(), use = new Map();
  try { buildScores(false).forEach(x => use.set(x.key, x.use)); } catch (e) { }
  const P = n => (TIER_V[g8Tier(n)] || .4) * (use.has(nameKey(n)) ? .7 + .6 * Math.min(1, use.get(nameKey(n)) / .7) : .8);
  const vig2 = new Set(arr(M.vigor2).map(nameKey).concat(arr(M.boost).filter(x => /\+\s*1 Vigor/i.test(x.fx)).map(x => nameKey(x.c))));
  const left = new Map(); own.forEach((x, k) => left.set(mxU(k), vig2.has(k) ? 2 : 1));
  const S = mxS();
  S.run.forEach(r => arr(r.k).forEach(k => { const u = mxU(k); if (left.has(u)) left.set(u, left.get(u) - 1); }));   // used up this run
  const avail = new Map(left);   // what's left before the lineup below shares it out (the Log a team picker)
  const nm = k => (own.get(k) || {}).name || k;
  const powOf = (mem, f) => { let p = (.6 * P(mem[0]) + .2 * P(mem[1]) + .2 * P(mem[2])) * f; mem.forEach(n => { const b = mxBoost(M, n); if (b && b.dmg) p *= 1 + b.dmg; }); return p; };
  // game8's teams for each buff, then every other team from the character guides (under the general buff)
  const rows = [];
  M.buffs.forEach((bf, bi) => arr(bf.teams).forEach((t, i) => rows.push({ m: t.m, sub: arr(t.sub), sup: arr(t.sup), bi, note: t.note || "", f: 1 - .01 * i })));
  const gen = Math.max(0, M.buffs.findIndex(b => /general/i.test(b.n))), listed = new Set(rows.map(r => nameKey(r.m)));
  allTeams().forEach(t => {
    const mem = t.m.map(m => ({ c: m.c, r: m.r || "" })), main = teamCarries({ mem })[0]; if (!main || listed.has(nameKey(main))) return;
    const rest = mem.filter(m => nameKey(m.c) !== nameKey(main)), isSup = r => /support|healer/i.test(r);
    const alt = arr(t.alt);
    const sub = rest.filter(m => !isSup(m.r)).map(m => m.c).concat(alt.filter(a => !isSup(a[1] || "")).map(a => a[0]));
    const sup = rest.filter(m => isSup(m.r)).map(m => m.c).concat(alt.filter(a => isSup(a[1] || "")).map(a => a[0]));
    if (!sub.length) sub.push(...sup.splice(1)); if (!sup.length) sup.push(...sub.splice(1));
    rows.push({ m: main, sub, sup, bi: gen, note: "", f: .92, g8: t.id, n: t.n });
  });
  const free = (n, not) => { const k = nameKey(n), u = mxU(k); return own.has(k) && (left.get(u) || 0) > 0 && !not.some(x => mxU(x) === u); };
  const first = (L, not) => L.find(n => free(n, not));
  const out = [];
  for (;;) {
    let best = null;
    rows.forEach(r => {
      if (r.done || !free(r.m, [])) return;
      const mk = nameKey(r.m), sub = first(r.sub, [mk]); if (!sub) return;
      const sup = first(r.sup, [mk, nameKey(sub)]); if (!sup) return;
      const mem = [r.m, sub, sup], boosts = mem.map(n => mxBoost(M, n)).filter(x => x && x.dmg), pow = powOf(mem, r.f);
      if (!best || pow > best.pow) best = { r, mem, pow, boosts };
    });
    if (!best) break;
    rows.filter(r => nameKey(r.m) === nameKey(best.r.m)).forEach(r => { r.done = true; });
    best.mem.forEach(n => { const u = mxU(nameKey(n)); left.set(u, left.get(u) - 1); });
    const key = mxKey(best.mem.map(nameKey));
    out.push({ key, mem: best.mem, bi: best.r.bi, note: best.r.note, pow: best.pow, boosts: best.boosts, g8: best.r.g8 });
  }
  // your logged points take over: the others are scaled by how every team you've logged (yours or a suggested one) did
  // against its guess
  const logged = Object.keys(S.sc).filter(k => S.sc[k] > 0);
  const rat = logged.map(k => S.sc[k] / powOf(k.split("+").map(nm), 1)).filter(x => x > 0 && isFinite(x)).sort((a, b) => a - b), ratio = rat.length ? rat[Math.floor(rat.length / 2)] : 0;
  out.forEach(T => { T.pts = S.sc[T.key] > 0 ? S.sc[T.key] : 0; T.val = T.pts || (ratio ? T.pow * ratio : T.pow); });
  out.sort((a, b) => b.val - a.val);
  // a rough running order: whoever suits the bosses that are likely up next goes in. A team of middling strength gets
  // through about one and a half bosses, unless you've said how far you get: then the whole lineup is spread to end there
  // (players get very different distances out of the same teams). Mid-run, the next team starts at the boss you're on.
  const N = M.bosses.length, med = out.length ? out.map(T => T.val).sort((a, b) => a - b)[Math.floor(out.length / 2)] : 1;
  const per = S.reach >= 0 && out.length + S.run.length ? Math.max(.25, Math.min(3, (S.reach + .5) / (out.length + S.run.length))) : 1.5;
  const span = (T, pos) => { const cap = Math.max(per / 3, Math.min(per * 2.7, per * T.val / med)), a = Math.floor(pos), z = Math.max(a, Math.ceil(pos + cap) - 1), L = [];
    for (let i = a; i <= z && L.length < 4; i++) L.push(i); return { cap, L }; };
  const worth = (T, pos) => { const { L } = span(T, pos); return T.val * L.reduce((a, i) => a + mxFit(M, T, M.bosses[i % N]).f, 0) / L.length; };
  let pos = S.run.length * per;
  if (S.at >= 0) pos = Math.max(S.at, S.at + N * Math.round((pos - S.at) / N));
  const todo = out.slice(), seq = [];
  while (todo.length) {
    todo.sort((x, y) => worth(y, pos) - worth(x, pos));
    const T = todo.shift(), sp = span(T, pos);
    T.faces = sp.L; pos += sp.cap; seq.push(T);
  }
  return { teams: seq, logged: logged.length, own, avail, nm, per };
}
function mxBossName(M, i) { const N = M.bosses.length, r = Math.floor(i / N); return (r ? "R" + (r + 1) + " " : "") + M.bosses[i % N].n; }
// with no boss picked, the details go through the bosses one by one; picking one stops it there (clicking it again lets
// it go on). It waits while the pointer is over the bosses or a points box has the keyboard, and doesn't run at all
// with reduced motion.
const MX_AUTO_MS = 6000;
let mxAuto = 0, mxAutoT = Date.now(), mxShown = -1;
function mxAutoPaused(v) { const a = document.activeElement; return !!(mxLog || v.querySelector(".mx-stage:hover, .dd.open") || (a && v.contains(a) && a.matches("input"))); }
if (!REDUCED) setInterval(() => {
  const v = $("view-matrix"), M = MX();
  if (!M || !v || !v.classList.contains("on") || mxS().at >= 0) return;
  if (document.hidden || mxAutoPaused(v)) { mxAutoT += 200; return; }   // the time paused doesn't count
  if (Date.now() - mxAutoT < MX_AUTO_MS) return;
  mxAuto = (mxAuto + 1) % M.bosses.length; renderMatrix();
}, 200);
function renderMatrix() {
  const box1 = $("mxPhase"), box2 = $("mxTeams"), M = MX();
  if (!box1 || !box2) return;
  if (!M) {
    box1.innerHTML = `<p class="note" style="margin:0">The Endstate Matrix guide hasn't loaded yet. It's read from the guides each time the app updates its data (run-wuwa.bat).</p>`;
    box2.innerHTML = ""; box2.hidden = true; return;
  }
  box2.hidden = false;
  const mE1 = snapMotion(box1), mE2 = snapMotion(box2), S = mxS(), now = Date.now(), eg = egMatrix(now);
  // the phase: when it ends, and whether game8 has the new one yet
  let when = "";
  if (eg && !eg.off && eg.at) when = eg.opens ? `Version ${esc(eg.v)}'s phase opens in ${hmLeft(eg.at - now)}` : `Ends in ${hmLeft(eg.at - now)}`;
  const stale = eg && eg.v && M.ver && eg.v !== M.ver && (eg.off || eg.opens || eg.v > M.ver);
  $("mxSub").innerHTML = `${M.cycle ? esc(M.cycle) + DOT : ""}${M.phase ? "Phase " + esc(M.phase) + DOT : ""}Version ${esc(M.ver)}${when ? DOT + when : ""}`;
  // one boss is always shown on the right: the one you picked, or the first
  const auto = !(S.at >= 0 && M.bosses[S.at]), at = auto ? mxAuto % M.bosses.length : S.at, swap = mxShown >= 0 && at !== mxShown;
  mxShown = at; if (auto) mxAutoT = Date.now();
  const autoC = auto && !REDUCED ? " auto" : "";
  const weakOf = b => { const mech = mxMech(b), weak = MX_KEYS.filter(([k, w]) => mech.includes(w)).map(([k, w]) => [k.replace(/\b\w/g, c => c.toUpperCase()), w]); return { weak, other: weak.length ? [] : arr(b.mech) }; };
  const chipsHtml = b => { const { weak, other } = weakOf(b);
    return `${b.el ? `<span class="mx-c bad">${typeIcon(b.el) ? `<img src="${esc(typeIcon(b.el))}" alt="">` : ""}Resists ${esc(b.el)}</span>` : ""}`
      + weak.map(([w, k]) => `<span class="mx-c good">${mxIc(k)}Weak to ${esc(w)}</span>`).join("") + other.map(w => `<span class="mx-c">${esc(w)}</span>`).join(""); };
  // the backdrop: their splash art or poster when they're a resonator (Denia), otherwise their picture blurred, with a glow in
  // the colour of the element they resist
  const bgHtml = b => { const ar = artsOf(b.n), big = ar.sp || ar.po, bg = big || b.pic; return bg ? `<span class="mx-bbg"><img class="${big ? "big" : "bl"}" src="${esc(bg)}" alt=""></span>` : ""; };
  const ecOf = b => EL_COLOR[b.el] || "#9a9ab4";
  const bossHtml = (b, i) => `<div class="mx-boss${at === i ? " on" + autoC : ""}" role="button" tabindex="0" data-mxat="${i}" aria-pressed="${!auto && at === i}" style="--ec:${ecOf(b)}">
      ${bgHtml(b)}<span class="mx-bn">${i + 1}</span>${b.pic ? `<img class="mx-bp" src="${esc(b.pic)}" alt="">` : `<span class="mx-bp"></span>`}
      <span class="mx-bi"><b class="mx-bt">${esc(b.n)}</b><span class="mx-chips">${chipsHtml(b)}</span></span></div>`;
  const buffHtml = bf => `<div class="mx-buff"><b>${bf.pic ? `<img src="${esc(bf.pic)}" alt="">` : ""}${esc(mxBuffL(bf.n))}</b><ul>${arr(bf.fx).map(x => `<li>${esc(x)}</li>`).join("")}</ul></div>`;
  const P = mxPlan(M);
  const boostHtml = x => { const B = mxBoost(M, x.c), has = P.own.has(nameKey(x.c)), lab = B && B.dmg ? "+" + Math.round(B.dmg * 100) + "%" : B && B.vig ? "+1 Vigor" : "";
    return `<span class="mx-bo${has ? "" : " miss"}" data-tip="${esc(x.c + (x.n ? " \u00b7 " + x.n : "") + "\n" + x.fx + (has ? "" : "\n\nYou don't have them."))}"><span class="tm-pic">${resPic(x.c) ? `<img src="${esc(resPic(x.c))}" alt="">` : ""}</span>${lab ? `<i>${lab}</i>` : ""}${x.new ? `<em>New</em>` : ""}</span>`; };
  // ---- your lineup
  const T = P.teams, maxV = Math.max(...T.map(t => t.val), 1);
  // the shown boss: what it does, and your best teams left for it (each can be marked used from here, so a run never
  // needs the page scrolled)
  const B = M.bosses[at], left = T.map(t => ({ t, F: mxFit(M, t, B) })).sort((x, y) => y.t.val * y.F.f - x.t.val * x.F.f).slice(0, 3);
  const det = `<div class="mx-det${swap && !REDUCED ? " swap" : ""}" id="mxDet" style="--ec:${ecOf(B)}">${bgHtml(B)}
    <div class="mx-dh">${B.pic ? `<img class="mx-bp" src="${esc(B.pic)}" alt="">` : ""}<div>
      <span class="mx-dn">Boss ${at + 1} of ${M.bosses.length}</span><h3>${esc(B.n)}</h3><span class="mx-chips">${chipsHtml(B)}</span></div></div>
    ${arr(B.sum).length ? `<ul class="mx-fx">${arr(B.sum).map(x => `<li>${esc(x)}</li>`).join("")}</ul>` : ""}
    ${B.tip ? `<p class="mx-tip"><b>Tip</b>${esc(B.tip)}${B.tipP ? qi(B.tipP) : ""}</p>` : ""}
    <div class="mx-next"><h4>Your best teams left for it</h4>
      ${left.length ? `<ol>${left.map(({ t, F }) => `<li><span class="mx-nr"><span class="mx-nm">${t.mem.map(n => `<span class="tm-pic">${resPic(n) ? `<img src="${esc(resPic(n))}" alt="" data-tip="${esc(n)}">` : ""}</span>`).join("")}</span>
          <button type="button" class="btn-sm" data-mxused="${esc(t.key)}">Mark used</button></span>
        <span class="mx-nt"><b>${esc(t.mem.join(", "))}</b><span>with ${esc(mxBuffL(M.buffs[t.bi].n))}</span></span>
        ${F.good.length || F.bad.length ? `<span class="mx-chips">${F.good.length ? `<span class="mx-c good">${esc(F.good[0])}</span>` : ""}${F.bad.length ? `<span class="mx-c bad">${esc(F.bad[0])}</span>` : ""}</span>` : ""}</li>`).join("")}</ol>` : `<p class="note" style="margin:0">Every team is marked used.</p>`}</div>
  </div>`;
  box1.innerHTML = `${stale ? `<p class="mx-stale">Version ${esc(eg.v)}'s bosses aren't in the guide yet. Showing Version ${esc(M.ver)}'s.</p>` : ""}
    <div class="panel-head"><h2 class="hq">Bosses${qi("They come in this order. After the last one, round 2 starts: the same bosses again, much stronger.\n\nThe boss's HP carries over when your team falls and the next one goes in.\n\nPick a boss to see what it does and your best teams left for it. With none picked, they take turns; pick the one you're on to keep it there, and click it again to let them go on.")}</h2></div>
    <div class="mx-stage"><div class="mx-bosses">${M.bosses.map(bossHtml).join("")}</div>${det}</div>
    <div class="mx-two">
      <div><h3 class="hq">Buffs${qi("Each team picks one of these Power Circuit buffs before it goes in.")}</h3><div class="mx-buffs">${M.buffs.map(buffHtml).join("")}</div></div>
      ${arr(M.boost).length ? `<div><h3 class="hq">Boosted resonators${qi("Older resonators get extra damage in the Matrix, and this phase's emergency resonator gets 2 Vigor (they can go in two teams). Greyed out: you don't have them.")}</h3><div class="mx-boosts">${arr(M.boost).map(boostHtml).join("")}</div></div>` : ""}
    </div>`;
  const memHtml = n => { const k = nameKey(n), pic = resPic(n), b = mxBoost(M, n);
    return `<a class="mx-m" href="#build/${esc(k)}"><span class="tm-pic">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span><span>${esc(n)}</span>${b && b.dmg ? `<i class="mx-up" data-tip="${esc(b.b.n + ": " + b.b.fx)}">+${Math.round(b.dmg * 100)}%</i>` : ""}</a>`; };
  // the bosses a team will likely fight, as their pictures in order: a green ring where it's good against them, red where it
  // should stay away (the reason is in the hover text)
  const faceHtml = (t, x) => { const N = M.bosses.length, b = M.bosses[x % N], r = Math.floor(x / N) + 1, F = mxFit(M, t, b), why = [...F.good, ...F.bad].join(", ");
    return `<span class="mx-fc${F.bad.length ? " bad" : F.f > 1.01 ? " good" : ""}" data-tip="${esc(mxBossName(M, x) + (why ? "\n" + why.replace(/^./, c => c.toUpperCase()) : ""))}">${b.pic ? `<img src="${esc(b.pic)}" alt="${esc(b.n)}">` : ""}${r > 1 ? `<i>R${r}</i>` : ""}</span>`; };
  const strTip = t => t.pts ? "Your logged score" : P.logged ? "A guess, scaled from the teams you've logged" : "How strong this team should be, from game8's ratings, your builds and boosts";
  const teamHtml = (t, i) => { const bf = M.buffs[t.bi] || {};
    return `<div class="mx-t"><div class="mx-tin">
      <span class="mx-no">${i + 1}</span>
      <div class="mx-ms">${t.mem.map(memHtml).join("")}</div>
      <div class="mx-bf">
        <span class="mx-bfh">${bf.pic ? `<img src="${esc(bf.pic)}" alt="">` : ""}<b>${esc(mxBuffL(bf.n || ""))}</b>${t.note ? `<span class="mx-tag">${esc(t.note)}</span>` : ""}</span>
        <span class="mx-str" data-tip="${esc(strTip(t))}">${t.pts ? `<b>${fmt(Math.round(t.pts))}</b> points` : P.logged ? `~<b>${fmt(Math.round(t.val / 100) * 100)}</b> points`
          : `<span class="track"><i style="width:${Math.round(t.val / maxV * 100)}%"></i></span>`}</span>
      </div>
      <div class="mx-fcs"><span class="mx-fl">Fights</span><span class="mx-fr">${t.faces.map(x => faceHtml(t, x)).join('<svg class="mx-ar" width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 6 6 6-6 6"/></svg>')}</span></div>
      <div class="mx-act">
        <button type="button" class="btn-sm" data-mxused="${esc(t.key)}">Mark used</button>
      </div></div></div>`; };
  // ---- this run
  const ownL = [...P.own.keys()].map(k => [k, P.nm(k)]).sort((a, b) => a[1].localeCompare(b[1]));
  const picHtml = k => { const n = P.nm(k), pic = resPic(n); return `<span class="mx-rp"><span class="tm-pic">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span><span>${esc(n)}</span></span>`; };
  const runTot = S.run.reduce((a, r) => a + (+r.pts || 0), 0);
  const runRow = (r, i) => `<div class="mx-rr"><span class="mx-no">${i + 1}</span><span class="mx-rms">${arr(r.k).map(picHtml).join("")}</span>
      <input class="inp mx-pi" type="text" inputmode="numeric" placeholder="Points" value="${r.pts > 0 ? r.pts : ""}" data-mxrp="${i}" aria-label="Points this team scored">
      <button type="button" class="mx-rx" data-mxrm="${i}" aria-label="Remove this team from the run" data-tip="Remove"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18"/></svg></button></div>`;
  const logHtml = () => {
    // only characters with Vigor left, and each one once
    const L = ownL.filter(([k]) => (P.avail.get(mxU(k)) || 0) > 0);
    const slot = j => csel(`data-mxpk="${j}" aria-label="Character ${j + 1}"`, [["", "Pick a character"], ...L.filter(([k]) => k === mxLog.m[j] || !mxLog.m.some(x => x && mxU(x) === mxU(k)))], mxLog.m[j], { search: true, icon: k => k ? resPic(P.nm(k)) : "" });
    const ok = mxLog.m.every(Boolean);
    return `<div class="mx-lg">${[0, 1, 2].map(slot).join("")}
      <input class="inp mx-pi" type="text" inputmode="numeric" placeholder="Points" value="${esc(mxLog.pts || "")}" data-mxlogp aria-label="Points this team scored">
      <button type="button" class="btn-pri" data-mxlogok${ok ? "" : " disabled"}>Add</button><button type="button" class="btn-sm" data-mxlogx>Cancel</button></div>`;
  };
  const N3 = M.bosses.length * 3, reachL = [["", "Not set"], ...Array.from({ length: N3 }, (_, i) => [String(i), mxBossName(M, i)])];
  const runHtml = `<div class="mx-run">
    <div class="mx-rh"><h3 class="hq">This run${qi("The teams you've sent in this run, whether they're from the lineup below or your own. Their characters are used up, so the lineup and the boss panel only suggest what you have left.\n\nType each team's points when it's done: they're kept for that trio of characters, and they make every guess more accurate.\n\nNew run clears this list. Points stay.")}</h3>
      ${runTot ? `<span class="mx-tot">Total <b>${fmt(runTot)}</b></span>` : ""}
      <span class="mx-reach"><span>Furthest you get${qi("The furthest boss you usually reach in a run. Everyone gets a different distance out of the same teams, so the lineup's Fights are spread to end there.")}</span>${csel('data-mxreach aria-label="Furthest boss you get to"', reachL, S.reach >= 0 ? String(S.reach) : "", { search: true })}</span>
      <span class="mx-rbt">${mxLog ? "" : `<button type="button" class="btn-sm" data-mxlog>Log a team</button>`}${S.run.length || S.at >= 0 ? `<button type="button" class="btn-sm" data-mxnew>New run</button>` : ""}</span></div>
    ${mxLog ? logHtml() : ""}
    ${S.run.length ? `<div class="mx-rl">${S.run.map(runRow).join("")}</div>` : ""}
  </div>`;
  box2.innerHTML = `${runHtml}<div class="panel-head mx-lh"><h2 class="hq">Your lineup${qi("The teams you can still field this run, in a suggested order. No resonator is in two teams, except the 2-Vigor ones.\n\nEach team uses the buff game8 recommends for it, and resonators come from game8's teams for that buff (then the teams on each character's guide).\n\nThe order is a guess: whoever suits the boss that's likely up goes next. Strength comes from game8's ratings, how good your builds are and this phase's boosts, and your logged points once you have some.\n\nMark used puts a team in This run.\n\nFights: the bosses each team will likely face, in order. A green ring means it's good against that boss, red means it should stay away from it. R2 is the second round.")}</h2></div>
    ${T.length ? `<div class="mx-ts">${T.map(teamHtml).join("")}</div>` : `<p class="note" style="margin:0">${S.run.length ? "No full team left from the characters you have." : "None of the recommended teams can be made from your resonators yet."}</p>`}`;
  playMotion(box1, mE1); playMotion(box2, mE2);
  const sig = M.ver + "|" + T.map(t => t.key).join(",");
  if (box2.dataset.sig !== sig) { box2.dataset.sig = sig; popIn(document.querySelectorAll("#view-matrix .mx-boss, #view-matrix .mx-t")); }
}
$("view-matrix").addEventListener("click", e => {
  const b = e.target.closest("[data-mxat]");
  if (b && !e.target.closest(".qi")) { const S = mxS(), i = +b.dataset.mxat; if (S.at === i) { S.at = -1; mxAuto = i; } else S.at = i;
    mxSave(); renderMatrix();
    if (matchMedia("(max-width:760px)").matches && $("mxDet")) $("mxDet").scrollIntoView({ block: "start", behavior: REDUCED ? "auto" : "smooth" });
    return; }
  const u = e.target.closest("[data-mxused]");
  if (u) { const S = mxS(), k = u.dataset.mxused; S.run.push({ k: k.split("+"), pts: 0 }); mxSave(); renderMatrix(); return; }
  const rm = e.target.closest("[data-mxrm]");
  if (rm) { const S = mxS(); S.run.splice(+rm.dataset.mxrm, 1); mxSave(); renderMatrix(); return; }
  if (e.target.closest("[data-mxlog]")) { mxLog = { m: ["", "", ""], pts: "" }; renderMatrix(); const b = document.querySelector("#mxTeams [data-mxpk] .dd-btn"); if (b) b.focus(); return; }
  if (e.target.closest("[data-mxlogx]")) { mxLog = null; renderMatrix(); return; }
  if (e.target.closest("[data-mxlogok]") && mxLog && mxLog.m.every(Boolean)) {
    const S = mxS(), v = parseInt(String(mxLog.pts).replace(/[^\d]/g, ""), 10) || 0;
    S.run.push({ k: mxLog.m.slice(), pts: v }); if (v > 0) S.sc[mxKey(mxLog.m)] = v;
    mxLog = null; mxSave(); renderMatrix(); return;
  }
  if (e.target.closest("[data-mxnew]")) { const S = mxS(); S.run = []; S.at = -1; mxLog = null; mxSave(); renderMatrix(); }
});
$("view-matrix").addEventListener("change", e => {
  const S = mxS(), t = e.target;
  const pk = t.closest("[data-mxpk]"); if (pk && mxLog) { mxLog.m[+pk.dataset.mxpk] = pk.dataset.v || ""; renderMatrix(); return; }
  if (t.closest("[data-mxlogp]")) return;
  const re = t.closest("[data-mxreach]"); if (re) { const v = re.dataset.v; if (v === "") delete S.reach; else S.reach = +v; mxSave(); renderMatrix(); return; }
  const rp = t.closest("[data-mxrp]"); if (!rp) return;
  const r = S.run[+rp.dataset.mxrp]; if (!r) return;
  const v = parseInt(String(rp.value).replace(/[^\d]/g, ""), 10) || 0, k = mxKey(arr(r.k));
  r.pts = v; if (v > 0) S.sc[k] = v; else if (!S.run.some(x => x !== r && mxKey(arr(x.k)) === k && x.pts > 0)) delete S.sc[k];
  mxSave(); renderMatrix();
});
$("view-matrix").addEventListener("input", e => { if (e.target.matches("[data-mxlogp]") && mxLog) mxLog.pts = e.target.value; });
$("view-matrix").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-mxat]")) { e.preventDefault(); e.target.click(); } });

