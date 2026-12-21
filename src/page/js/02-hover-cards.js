// ================================================================== hover cards: resonators, weapons and echoes, wherever they show up
// what the cards read is worked out at most every few seconds, so moving along a row of faces stays smooth
const hcData = () => {
  const now = Date.now();
  if (!hcData.c || now - hcData.c.at > 4000) {
    let ctx = {}, up = []; try { ctx = buildCtx(); } catch (e) { }
    try { up = upcomingItems(); } catch (e) { }
    hcData.c = { at: now, items: collItems(), ctx, up };
  }
  return hcData.c;
};
const hcPct = k => /%$/.test(STAT_LABEL[k] || "");
const hcVal = (k, v) => { const x = num(v, NaN); return isFinite(x) ? (hcPct(k) ? x.toFixed(1) + "%" : fmt(Math.round(x))) : "-"; };
const hcLabel = k => ({ atkP: "ATK%", hpP: "HP%", defP: "DEF%" })[k] || String(STAT_LABEL[k] || k).replace(/ %$/, "");
const hcStars = q => `<span class="hc-st q${q}">${STAR.repeat(q)}</span>`;
function hcRes(name) {
  const D = hcData(), nk = nameKey(name);
  const rover = /^Rover$/i.test(name);
  const it = D.items.find(x => !x.weapon && nameKey(x.name) === nk) || (rover ? null : D.items.find(x => !x.weapon && x.name.startsWith(name + " (")));
  const up = it && it.count > 0 ? null : D.up.find(x => arr(x.res).some(n => nameKey(n) === nk)), uI = up ? upInfo(up, name) : {};   // not out yet
  const el = (it && it.el) || elOf(name) || uI.el, ei = el && typeIcon(el), wt = resWeaponType(name) || uI.wpn, wti = wt && typeIcon(wt);
  const q = it ? it.q : FOUR_STAR_RES.includes(name) ? 4 : 5, pic = ICONS[name] || resPic(name);
  let role = ""; try { role = g8Role(name); } catch (e) { }
  const live = liveBanners(FEATURED_RES).some(b => arr(b.five).some(x => nameKey(x) === nk));
  const seq = it && it.count > 0 ? `<span class="hc-seq">S${Math.min(6, it.count - 1)}</span>` : rover ? "" : `<span class="hc-seq no">${up ? "Not out yet" : "Not owned"}</span>`;
  const rows = [];
  if (rover) {
    const R = D.items.filter(x => x.free && x.count > 0);   // the elements you've unlocked
    rows.push(`<div class="hc-row"><span>Chains</span><b class="hc-els">${R.map(x => { const i = typeIcon(x.el); return `<i>${i ? `<img src="${esc(i)}" alt="">` : ""}S${Math.max(0, Math.min(6, x.count - 1))}</i>`; }).join("")}</b></div>`);
  }
  if (up) rows.push(`<div class="hc-row"><span>Version</span><b>${esc(up.ver)}${up.phase ? " Phase " + (up.phase > 1 ? "II" : "I") : ""}</b></div><div class="hc-row"><span>Banner</span><b>${upDates(up)}${up.exp && up.start ? "<small>expected</small>" : ""}</b></div>`);
  if (role) rows.push(`<div class="hc-row"><span>Role</span><b>${esc(role)}</b></div>`);
  const B = it && D.ctx[it.k];
  if (B) {
    const b = B.b, wi = b.wpn && (ICONS[b.wpn] || "");
    if (b.wpn) rows.push(`<div class="hc-row"><span>Weapon</span><b class="hc-w">${wi ? `<img src="${esc(wi)}" alt="">` : ""}${esc(b.wpn)}<small>R${B.I.wr}</small></b></div>`);
    if (B.GR.some(g => g)) { const g = gradeOf(B.use); rows.push(`<div class="hc-row"><span>Echoes</span><b><span style="color:${g[1]}">${g[0]}</span><small>${gPct(B.use)}% of ideal</small></b></div>`); }
    const ics = b.echoes.map(e => { const x = echoByName(e.echo); return x && x.i ? `<img src="${esc(x.i)}" alt="">` : `<i></i>`; }).join("");
    if (b.echoes.some(e => e.echo)) rows.push(`<div class="hc-ecs">${ics}</div>`);
  } else if (!rover) {   // no build yet: the best weapon they could take now (else the best one there is) and the Sonata set to farm
    const G = g8Build(name), own = it && it.count > 0, w = G && (own && G.wpn.find(x => wFree(x, name)) || G.wpn[0]), S = ((g8Char(name) || {}).sets || [])[0];
    const sug = [];
    if (w) sug.push(`<div class="hc-row"><span>Weapon</span><b class="hc-w">${ICONS[w] ? `<img src="${esc(ICONS[w])}" alt="">` : ""}${esc(w)}<small>${own && wFree(w, name) ? "you have it" : esc(wMissing(w, name))}</small></b></div>`);
    if (S && arr(S.p).length) sug.push(`<div class="hc-row"><span>Sonata</span><b class="hc-w">${S.p.map(([n, pc]) => `${setIconSrc(n) ? `<img src="${esc(setIconSrc(n))}" alt="">` : ""}${esc(n)}<small>${pc}pc</small>`).join(" ")}</b></div>`);
    if (sug.length) rows.push(`<div class="hc-cap">${own ? "Not built yet. A good start:" : "A good build:"}</div>`, ...sug);
  }
  // your latest copy, from the Convene history
  const last = rover ? null : pools.reduce((a, p) => p.fives.reduce((m, x) => nameKey(x.n) === nk && x.t && (!m || x.t > m.t) ? x : m, a), null);
  if (last) rows.push(`<div class="hc-row"><span>Last copy</span><b>${new Date(last.t.replace(" ", "T")).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" })}${last.pity ? `<small>pity ${last.pity}</small>` : ""}</b></div>`);
  const A = ART[name] ? { src: ART[name], c: "pt" } : bigArt(name), aSrc = A.src || pic;   // the whole figure without a background; a poster only for someone who has none yet
  return `<div class="hc-top hc-band" style="--ec:${!rover && EL_COLOR[el] || "var(--five)"}">${artBack(name)}${aSrc ? `<span class="hc-art ${A.src ? A.c : "sq"}"><img src="${esc(aSrc)}" alt=""></span>` : ""}${live ? `<span class="hc-live">On the banner now</span>` : ""}
    <span class="hc-id"><b>${esc(rover ? "Rover" : name)}</b><small>${hcStars(q)}${el && !rover ? `${ei ? `<img src="${esc(ei)}" alt="">` : ""}${esc(el)}` : ""}${wt ? `${wti ? `<img src="${esc(wti)}" alt="">` : DOT}${esc(wt)}` : ""}</small></span>${seq}</div>
    ${rows.length ? `<div class="hc-rows">${rows.join("")}</div>` : ""}`;
}
function hcWpn(name) {
  const D = hcData(), nk = nameKey(name), w = wStats(name), T = weaponTable()[nk] || {};
  const it = D.items.find(x => x.weapon && x.k === nk), own = it && it.count > 0, r = own ? wRank(it) : 1;
  const q = (w && w.q) || T.q || (it && it.q) || 4, pic = ICONS[name], ti = T.t && typeIcon(T.t);
  const rows = [];
  if (w && w.atk) rows.push(`<div class="hc-row"><span>Lv 90</span><b>ATK ${fmt(+w.atk)}${w.st ? `<small>${esc(String(w.st).replace(/Crit\. /, "Crit "))} ${esc(String(w.sv))}${/flat/i.test(w.st) ? "" : "%"}</small>` : ""}</b></div>`);
  if (w && w.fx) {
    let txt = w.fx.replace(/\(var(\d)\)/g, (_, i) => { const x = ((w.v || [])[i - 1] || [])[r - 1]; return x != null ? String(x).replace(/%$/, "") : "?"; });
    if (txt.length > 260) txt = txt.slice(0, 250).replace(/\s+\S*$/, "") + "...";
    rows.push(`<p class="hc-fx"><small>At R${r}</small>${esc(txt)}</p>`);
  }
  const users = Object.values(D.ctx).filter(B => nameKey(B.b.wpn) === nk).map(B => B.I.name);
  if (users.length) rows.push(`<div class="hc-row"><span>Used by</span><b class="hc-users">${users.slice(0, 6).map(n => { const p = ICONS[n] || resPic(n); return p ? `<img src="${esc(p)}" alt="" title="">` : ""; }).join("")}${users.length > 6 ? `<small>+${users.length - 6}</small>` : ""}</b></div>`);
  return `<div class="hc-top hc-band" style="--ec:var(--${q === 5 ? "five" : "four"})">${pic ? `<span class="hc-art wp"><img src="${esc(pic)}" alt=""></span>` : ""}
    <span class="hc-id"><b>${esc(name)}</b><small>${hcStars(q)}${T.t ? `${ti ? `<img src="${esc(ti)}" alt="">` : ""}${esc(T.t)}` : ""}</small></span>
    <span class="hc-seq${own ? "" : " no"}">${own ? "R" + r : "Not owned"}</span></div>${rows.length ? `<div class="hc-rows">${rows.join("")}</div>` : ""}`;
}
// an echo's card: what it is, its main stat and its substats with how high each one rolled
function echoTipHtml(q) {
  if (!q) return "";
  const x = echoByName(q.echo), si = setIconSrc(q.set), subs = (q.subs || []).filter(s => s.k && num(s.v, 0) > 0);
  if (!x && !subs.length) return "";
  const lv = q.lv != null && q.lv !== "" ? +q.lv : 25;
  const main = q.main ? `<div class="hc-main"><span>${esc(hcLabel(q.main))}</span><b>${hcVal(q.main, q.mainV)}</b></div>` : "";
  const sec = SECOND[q.cost] ? `<div class="hc-main sec"><span>${esc(hcLabel(SECOND[q.cost][0]))}</span><b>${hcVal(SECOND[q.cost][0], q.secV != null ? q.secV : SECOND[q.cost][1])}</b></div>` : "";
  const subRows = subs.map(s => {
    const R = ROLLS[s.k] || [], i = R.indexOf(num(s.v, NaN)), f = i < 0 ? 0 : (i + 1) / R.length;
    return `<div class="hc-sub"><span>${esc(hcLabel(s.k))}</span><i class="hc-roll${f >= 1 ? " top" : f >= .75 ? " hi" : ""}"><i style="width:${Math.round(f * 100)}%"></i></i><b>${hcVal(s.k, s.v)}</b></div>`;
  }).join("");
  const cv = echoCV({ subs: q.subs || [] });
  return `<div class="hc-top"><span class="hc-pic ec">${x && x.i ? `<img src="${esc(x.i)}" alt="">` : ""}</span>
    <span class="hc-id"><b>${esc(x ? x.n : "Echo")}</b><small>Cost ${q.cost}${DOT}+${lv}${q.set ? `${DOT}${si ? `<img src="${esc(si)}" alt="">` : ""}${esc(q.set)}` : ""}</small></span></div>
    ${main || sec ? `<div class="hc-mains">${main}${sec}</div>` : ""}${subRows ? `<div class="hc-subs">${subRows}</div>` : ""}${cv > 0 ? `<div class="hc-cv">Crit Value <b>${cv.toFixed(1)}</b></div>` : ""}`;
}
const echoTip = q => { try { const h = echoTipHtml(q); return h ? ` data-tiph="${esc(h)}"` : ""; } catch (e) { return ""; } };
// any resonator or weapon picture on the page, by its file: which one it is ("r:Name" / "w:Name")
function hcFromSrc(src) {
  if (!src || !DATA) return "";
  const n0 = Object.keys(DATA.icons || {}).length;
  if (!hcFromSrc.m || hcFromSrc.n0 !== n0) {
    const names = {}, m = {};
    Object.keys(KITS).forEach(n => names[nameKey(n)] = n);
    Object.values((DATA && DATA.roster) || {}).forEach(v => { if (v && v.name) names[nameKey(v.name)] = v.name; });
    const WT = weaponTable(); Object.entries(WT).forEach(([k, v]) => names[k] = v.n);
    const put = (map, thumbs) => Object.entries(map || {}).forEach(([k, p]) => {
      const nm = /^(male|female)rover$/.test(k) ? "Rover" : names[k]; if (!nm || !p) return;
      const kind = /weapon-/.test(p) || (WT[k] && !KITS[nm]) ? "w" : "r";
      m[p] = kind + ":" + nm; if (thumbs && thumbs[p]) m[thumbs[p]] = kind + ":" + nm;
    });
    put(DATA.icons); put(DATA.art, DATA.thumbs);
    hcFromSrc.m = m; hcFromSrc.n0 = n0;
  }
  return hcFromSrc.m[src] || "";
}
function hcHtml(v) {
  const m = /^([rw]):(.+)$/.exec(v || ""); if (!m) return "";
  try { return m[1] === "w" ? hcWpn(m[2]) : hcRes(m[2]); } catch (e) { return ""; }
}
function avatar(name, q, opts = {}) {
  const src = ICONS[name];
  const wp = src ? /\/weapon-/.test(src) : false;
  const ini = esc(String(name || "?").split(/\s+/).map(w => w[0]).join("").slice(0, 2).toUpperCase());
  const duo = name === "Rover" && DATA ? [imgFor(DATA.icons, "Male Rover"), imgFor(DATA.icons, "Female Rover")] : null;
  const img = duo && duo[0] && duo[1] ? `<i class="rv-l" style="background-image:url(&quot;${esc(duo[0])}&quot;)"></i><i class="rv-r" style="background-image:url(&quot;${esc(duo[1])}&quot;)"></i>`
    : src ? `<i style="background-image:url(&quot;${esc(src)}&quot;)"></i>` : `<span class="ini">${ini}</span>`;
  const badge = opts.pity != null ? `<b class="badge bg-${tier(opts.pity, q)}">${opts.pity}</b>` : "";
  const spark = opts.spark ? `<svg class="spark" viewBox="0 0 24 24" fill="#ffd21f"><path d="M14 3.5c.5 4 3 6.5 7 7-4 .5-6.5 3-7 7-.5-4-3-6.5-7-7 4-.5 6.5-3 7-7Z"/><path d="M6 2c.25 1.9 1.4 3.05 3.3 3.3C7.4 5.55 6.25 6.7 6 8.6 5.75 6.7 4.6 5.55 2.7 5.3 4.6 5.05 5.75 3.9 6 2Z"/></svg>` : "";
  const hc = opts.title || opts.nohc || !name ? "" : ` data-hc="${wp ? "w" : "r"}:${esc(name)}"`;
  return `<div class="av q${q} ${wp ? "wp" : "ch"} ${opts.cls || ""}" title="${esc(opts.title || name)}"${hc}><div class="img">${img}</div>${badge}${spark}</div>`;
}

// ---------- compute stats per banner
let pools = [], allRows = [];
// pulls added by hand from a screenshot: the order inside the ten-pull isn't known, so their 4/5-star pity isn't either
const pk = l => l.filter(f => f.pity != null);
const pityLbl = r => r.pity == null ? "Added by hand, pity unknown" : "Pity " + r.pity;
function computePools() {
pools = acctPools().map(p => {
  const recs = arr(p.records);
  let p5 = 0, p4 = 0, guaranteed = false, won = 0, lost = 0;
  const rows = [];
  recs.forEach((r, i) => {
    p5++; p4++;
    const row = { t: r.t, n: r.n, q: r.q, k: r.k, pool: p.name, type: p.type, idx: i, no: i + 1, pity: p.type === 7 ? 1 : r.m && r.q >= 4 ? null : r.q === 4 ? p4 : p5, status: "" };   // the Giveback selector (FREE_POOLS) is pity 1 every time, even added by hand
    if (r.q === 5) {
      if (p.type === FEATURED_RES) {
        // lost = not featured on any official banner running at that time; no notice for that date -> standard list
        const feat = officialAt("resonator", ["featured", "anniversary"], r.t).flatMap(b => arr(b.five).map(nameKey));
        // after a lost 50/50 the next 5-star is always the featured one, so it's Guaranteed even if a notice is missing
        if (guaranteed) { row.status = "guar"; guaranteed = false; }
        else if (feat.length ? !feat.includes(nameKey(r.n)) : STANDARD_5.includes(r.n)) { row.status = "lost"; lost++; guaranteed = true; }
        else { row.status = "won"; won++; }
      }
      p5 = 0; p4 = 0;
    } else if (r.q === 4) p4 = 0;
    rows.push(row);
  });
  const fives = rows.filter(r => r.q === 5), fours = rows.filter(r => r.q === 4);
  const kf = pk(fives), avg = kf.length ? kf.reduce((a, f) => a + f.pity, 0) / kf.length : null;
  return { type: p.type, name: p.name, total: recs.length, p5, p4, rows, fives, fours, avg, won, lost, guaranteed };
}).filter(p => p.total > 0);
allRows = pools.flatMap(p => p.rows).sort((a, b) => a.t < b.t ? 1 : a.t > b.t ? -1 : b.idx - a.idx);
}

