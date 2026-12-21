// ================================================================== Endstate Matrix: this phase's bosses, buffs and boosted
// resonators (from game8's Matrix pages), and the teams you can field for it. A team fights until it falls or runs out of
// time, then the next one carries on against the same boss (its HP carries over). Everyone has 1 Vigor (one team) except
// the 2-Vigor supports and this phase's emergency resonator. No damage simulation: teams are ranked by how good game8
// rates their members, how built yours are, the buff they're listed under, boosts and the boss they'll likely meet; the
// points you log after a run take over from that guess.
const MX = () => DATA && DATA.mx && arr(DATA.mx.bosses).length && arr(DATA.mx.buffs).length ? DATA.mx : null;
const mxAll = (() => { try { return JSON.parse(store.get("wuwa.mx") || "{}") || {}; } catch (e) { return {}; } })();
const mxSave = () => store.set("wuwa.mx", JSON.stringify(mxAll));
const mxS = () => { const v = (MX() || {}).ver || "?"; const s = mxAll[v] = mxAll[v] || {}; s.sc = s.sc || {}; s.used = arr(s.used); if (s.at == null) s.at = -1; return s; };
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
  const left = new Map(); own.forEach((x, k) => left.set(k, vig2.has(k) ? 2 : 1));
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
  const free = (n, not) => { const k = nameKey(n); return own.has(k) && (left.get(k) || 0) > 0 && !not.includes(k); };
  const first = (L, not) => L.find(n => free(n, not));
  const out = [];
  for (;;) {
    let best = null;
    rows.forEach(r => {
      if (r.done || !free(r.m, [])) return;
      const mk = nameKey(r.m), sub = first(r.sub, [mk]); if (!sub) return;
      const sup = first(r.sup, [mk, nameKey(sub)]); if (!sup) return;
      const mem = [r.m, sub, sup], boosts = mem.map(n => mxBoost(M, n)).filter(x => x && x.dmg);
      let pow = (.6 * P(r.m) + .2 * P(sub) + .2 * P(sup)) * r.f;
      boosts.forEach(x => { pow *= 1 + x.dmg; });
      if (!best || pow > best.pow) best = { r, mem, pow, boosts };
    });
    if (!best) break;
    rows.filter(r => nameKey(r.m) === nameKey(best.r.m)).forEach(r => { r.done = true; });
    best.mem.forEach(n => left.set(nameKey(n), left.get(nameKey(n)) - 1));
    const key = best.mem.map(nameKey).sort().join("+") + "@" + best.r.bi;
    out.push({ key, mem: best.mem, bi: best.r.bi, note: best.r.note, pow: best.pow, boosts: best.boosts, g8: best.r.g8 });
  }
  // your logged points take over: the others are scaled by how your logged teams did against their guess
  const S = mxS(), logged = out.filter(T => S.sc[T.key] > 0);
  const rat = logged.map(T => S.sc[T.key] / T.pow).sort((a, b) => a - b), ratio = rat.length ? rat[Math.floor(rat.length / 2)] : 0;
  out.forEach(T => { T.pts = S.sc[T.key] > 0 ? S.sc[T.key] : 0; T.val = T.pts || (ratio ? T.pow * ratio : T.pow); });
  out.sort((a, b) => b.val - a.val);
  // a rough running order: whoever suits the bosses that are likely up next goes in; a team of middling strength gets
  // through about one and a half bosses (so later teams' bosses are only a guess)
  const N = M.bosses.length, med = out.length ? out.map(T => T.val).sort((a, b) => a - b)[Math.floor(out.length / 2)] : 1;
  const span = (T, pos) => { const cap = Math.max(.5, Math.min(4, 1.5 * T.val / med)), a = Math.floor(pos), z = Math.max(a, Math.ceil(pos + cap) - 1), L = [];
    for (let i = a; i <= z && L.length < 4; i++) L.push(i); return { cap, L }; };
  const worth = (T, pos) => { const { L } = span(T, pos); return T.val * L.reduce((a, i) => a + mxFit(M, T, M.bosses[i % N]).f, 0) / L.length; };
  const todo = out.slice(), seq = []; let pos = 0;
  while (todo.length) {
    todo.sort((x, y) => worth(y, pos) - worth(x, pos));
    const T = todo.shift(), sp = span(T, pos);
    T.faces = sp.L; pos += sp.cap; seq.push(T);
  }
  return { teams: seq, logged: logged.length, own };
}
function mxBossName(M, i) { const N = M.bosses.length, r = Math.floor(i / N); return (r ? "R" + (r + 1) + " " : "") + M.bosses[i % N].n; }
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
  const fxTip = b => [arr(b.sum).join("\n"), b.tip ? "\n" + b.tip + (b.tipP ? ": " + b.tipP : "") : ""].join("").trim();
  const bossHtml = (b, i) => {
    const mech = mxMech(b), weak = MX_KEYS.filter(([k, w]) => mech.includes(w)).map(([k, w]) => [k.replace(/\b\w/g, c => c.toUpperCase()), w]);
    const other = weak.length ? [] : arr(b.mech);
    return `<div class="mx-boss${S.at === i ? " on" : ""}" role="button" tabindex="0" data-mxat="${i}" aria-pressed="${S.at === i}">
      <span class="mx-bn">${i + 1}</span>${b.pic ? `<img class="mx-bp" src="${esc(b.pic)}" alt="">` : `<span class="mx-bp"></span>`}
      <b class="mx-bt">${esc(b.n)}${qi(fxTip(b))}</b>
      <span class="mx-chips">${b.el ? `<span class="mx-c bad">${typeIcon(b.el) ? `<img src="${esc(typeIcon(b.el))}" alt="">` : ""}Resists ${esc(b.el)}</span>` : ""}
        ${weak.map(([w, k]) => `<span class="mx-c good">${mxIc(k)}Weak to ${esc(w)}</span>`).join("")}${other.map(w => `<span class="mx-c">${esc(w)}</span>`).join("")}</span></div>`;
  };
  const buffHtml = bf => `<div class="mx-buff"><b>${bf.pic ? `<img src="${esc(bf.pic)}" alt="">` : ""}${esc(mxBuffL(bf.n))}</b><ul>${arr(bf.fx).map(x => `<li>${esc(x)}</li>`).join("")}</ul></div>`;
  const P = mxPlan(M);
  const boostHtml = x => { const B = mxBoost(M, x.c), has = P.own.has(nameKey(x.c)), lab = B && B.dmg ? "+" + Math.round(B.dmg * 100) + "%" : B && B.vig ? "+1 Vigor" : "";
    return `<span class="mx-bo${has ? "" : " miss"}" data-tip="${esc(x.c + (x.n ? " \u00b7 " + x.n : "") + "\n" + x.fx + (has ? "" : "\n\nYou don't have them."))}"><span class="tm-pic">${resPic(x.c) ? `<img src="${esc(resPic(x.c))}" alt="">` : ""}</span>${lab ? `<i>${lab}</i>` : ""}${x.new ? `<em>New</em>` : ""}</span>`; };
  box1.innerHTML = `${stale ? `<p class="mx-stale">Version ${esc(eg.v)}'s bosses aren't in the guide yet. Showing Version ${esc(M.ver)}'s.</p>` : ""}
    <div class="panel-head"><h2 class="hq">Bosses${qi("They come in this order. After the last one, round 2 starts: the same bosses again, much stronger.\n\nThe boss's HP carries over when your team falls and the next one goes in.\n\nPick the boss you're on during a run to see your best teams left for it.")}</h2></div>
    <div class="mx-bosses">${M.bosses.map(bossHtml).join("")}</div>
    <div class="mx-two">
      <div><h3 class="hq">Buffs${qi("Each team picks one of these Power Circuit buffs before it goes in.")}</h3><div class="mx-buffs">${M.buffs.map(buffHtml).join("")}</div></div>
      ${arr(M.boost).length ? `<div><h3 class="hq">Boosted resonators${qi("Older resonators get extra damage in the Matrix, and this phase's emergency resonator gets 2 Vigor (they can go in two teams). Greyed out: you don't have them.")}</h3><div class="mx-boosts">${arr(M.boost).map(boostHtml).join("")}</div></div>` : ""}
    </div>`;
  // ---- your lineup
  const T = P.teams, used = new Set(S.used), maxV = Math.max(...T.map(t => t.val), 1);
  const memHtml = n => { const k = nameKey(n), pic = resPic(n), b = mxBoost(M, n);
    return `<a class="mx-m" href="#build/${esc(k)}"><span class="tm-pic">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span><span>${esc(n)}</span>${b && b.dmg ? `<i class="mx-up" data-tip="${esc(b.b.n + ": " + b.b.fx)}">+${Math.round(b.dmg * 100)}%</i>` : ""}</a>`; };
  const vsHtml = t => {
    const good = [], bad = [];
    M.bosses.forEach(b => { const F = mxFit(M, t, b); if (F.f > 1.01) good.push([b, F.good]); if (F.bad.length) bad.push([b, F.bad]); });
    return (good.length ? `<span class="mx-c good" data-tip="${esc(good.map(([b, w]) => b.n + ": " + w.join(", ")).join("\n"))}">Good vs ${esc(good.map(([b]) => b.n).join(", "))}</span>` : "")
      + (bad.length ? `<span class="mx-c bad" data-tip="${esc(bad.map(([b, w]) => b.n + " " + w.join(", ")).join("\n"))}">Avoid ${esc(bad.map(([b]) => b.n).join(", "))}</span>` : "");
  };
  const teamHtml = (t, i) => { const u = used.has(t.key);
    return `<div class="mx-t${u ? " used" : ""}"><div class="mx-tin">
      <span class="mx-no">${i + 1}</span>
      <div class="mx-ms">${t.mem.map(memHtml).join("")}</div>
      <div class="mx-inf">
        <div class="mx-row"><span class="mx-buffc">${esc(mxBuffL(M.buffs[t.bi].n))}</span>${t.note ? `<span class="tm-chip">${esc(t.note)}</span>` : ""}
          <span class="mx-str" data-tip="${esc(t.pts ? "Your logged score" : P.logged ? "A guess, scaled from the teams you've logged" : "How strong this team should be, from game8's ratings, your builds and boosts")}">${t.pts ? `<b>${fmt(Math.round(t.pts))}</b> points` : P.logged ? `~<b>${fmt(Math.round(t.val / 100) * 100)}</b> points` : `Strength <span class="track"><i style="width:${Math.round(t.val / maxV * 100)}%"></i></span>`}</span></div>
        <div class="mx-row">${vsHtml(t)}</div>
        <div class="mx-row mx-face">Likely faces ${t.faces.map(f => `<b>${esc(mxBossName(M, f))}</b>`).join(" \u2192 ")}</div>
      </div>
      <div class="mx-act">
        <label class="mx-pts"><span>Points</span><input class="inp" type="text" inputmode="numeric" placeholder="\u2013" value="${S.sc[t.key] > 0 ? S.sc[t.key] : ""}" data-mxsc="${esc(t.key)}" aria-label="Points this team scored"></label>
        <button type="button" class="btn-sm${u ? " on" : ""}" data-mxused="${esc(t.key)}" aria-pressed="${u}">${u ? "Used" : "Mark used"}</button>
      </div></div></div>`; };
  let next = "";
  if (S.at >= 0 && M.bosses[S.at]) {
    const b = M.bosses[S.at], left = T.filter(t => !used.has(t.key)).map(t => ({ t, F: mxFit(M, t, b) })).sort((x, y) => y.t.val * y.F.f - x.t.val * x.F.f).slice(0, 3);
    next = `<div class="mx-next"><div class="mx-nh">${b.pic ? `<img src="${esc(b.pic)}" alt="">` : ""}<div><b>Up now: ${esc(b.n)}</b><span>Your best teams left for it</span></div></div>
      ${left.length ? `<ol>${left.map(({ t, F }) => `<li><span class="mx-nm">${t.mem.map(n => `<span class="tm-pic">${resPic(n) ? `<img src="${esc(resPic(n))}" alt="" data-tip="${esc(n)}">` : ""}</span>`).join("")}</span>
        <span><b>${esc(t.mem[0])}</b> with ${esc(mxBuffL(M.buffs[t.bi].n))}${F.good.length ? ` <span class="mx-c good">${esc(F.good[0])}</span>` : ""}${F.bad.length ? ` <span class="mx-c bad">${esc(F.bad[0])}</span>` : ""}</span></li>`).join("")}</ol>` : `<p class="note" style="margin:0">Every team is marked used.</p>`}</div>`;
  }
  box2.innerHTML = `<div class="panel-head"><h2 class="hq">Your lineup${qi("The teams you can field this phase, in a suggested order. No resonator is in two teams, except the 2-Vigor ones.\n\nEach team uses the buff game8 recommends for it, and resonators come from game8's teams for that buff (then the teams on each character's guide).\n\nThe order is a guess: whoever suits the boss that's likely up goes next. Strength comes from game8's ratings, how good your builds are and this phase's boosts.\n\nAfter a run, type each team's points: those replace the guess and make the rest more accurate.")}</h2>
      <div class="tm-tools">${S.used.length || S.at >= 0 ? `<button type="button" class="btn-sm" data-mxnew>New run</button>` : ""}</div></div>
    ${next}
    ${T.length ? `<div class="mx-ts">${T.map(teamHtml).join("")}</div>` : `<p class="note" style="margin:0">None of the recommended teams can be made from your resonators yet.</p>`}`;
  playMotion(box1, mE1); playMotion(box2, mE2);
  const sig = M.ver + "|" + T.map(t => t.key).join(",");
  if (box2.dataset.sig !== sig) { box2.dataset.sig = sig; popIn(document.querySelectorAll("#view-matrix .mx-boss, #view-matrix .mx-t")); }
}
$("view-matrix").addEventListener("click", e => {
  const b = e.target.closest("[data-mxat]");
  if (b && !e.target.closest(".qi")) { const S = mxS(), i = +b.dataset.mxat; S.at = S.at === i ? -1 : i; mxSave(); renderMatrix(); return; }
  const u = e.target.closest("[data-mxused]");
  if (u) { const S = mxS(), k = u.dataset.mxused; S.used = S.used.includes(k) ? S.used.filter(x => x !== k) : S.used.concat(k); mxSave(); renderMatrix(); return; }
  if (e.target.closest("[data-mxnew]")) { const S = mxS(); S.used = []; S.at = -1; mxSave(); renderMatrix(); }
});
$("view-matrix").addEventListener("change", e => {
  const i = e.target.closest("[data-mxsc]"); if (!i) return;
  const S = mxS(), v = parseInt(String(i.value).replace(/[^\d]/g, ""), 10);
  if (v > 0) S.sc[i.dataset.mxsc] = v; else delete S.sc[i.dataset.mxsc];
  mxSave(); renderMatrix();
});
$("view-matrix").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-mxat]")) { e.preventDefault(); e.target.click(); } });

