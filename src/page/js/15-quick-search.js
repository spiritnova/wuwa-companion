// ================================================================== Quick search (Ctrl+K or /): jump to any page, tab, resonator or weapon
const QS_SVG = {
  page: '<path d="M4 5.5h16M4 12h16M4 18.5h10" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
  act: '<path d="M13 2.5 4.5 13.5H12l-1 8 8.5-11H12Z"/>',
  wpn: '<path d="M14.5 3.5h6v6L10 20l-2-2-2.5 2.5-1-1L7 17l-2-2ZM12.5 9.5l2 2" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/>',
  find: '<circle cx="11" cy="11" r="6.5" fill="none" stroke="currentColor" stroke-width="2.2"/><path d="m16 16 4.5 4.5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>'
};
const qsIco = k => `<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${QS_SVG[k]}</svg>`;
const qs = { q: "", i: 0, list: [] };
function qsIndex() {
  const L = [], page = (t, s, go, kw) => L.push({ t, s, k: "Page", ic: "page", go, kw: kw || "" });
  const hash = h => () => { location.hash = h; };
  page("Home", "What's on now and your account", hash("#home"));
  page("Pull Tracker", "Pity, luck and Convene history", hash("#tracker"), "pulls pity history luck convene");
  page("Planner", "Pull plans and odds", hash("#planner"), "astrite plan odds goal");
  page("Redemption codes", "Planner", hash("#planner/codes"), "codes redeem");
  page("Collection", "Resonators and weapons", hash("#collection"), "roster chains");
  page("Inventory", "Collection: Astrites, Lunite, Tides and Corals", hash("#collection/inv"), "astrite lunite coral tides currency");
  $("ecTabs").querySelectorAll(".pill[data-t]").forEach(b => page(b.textContent, "Echoes", hash("#echoes/" + b.dataset.t), "echoes"));
  page("Bag", "Echoes you own but aren't wearing", hash("#echoes/bag"), "echoes bag spare");
  page("Echo Management plan", "Echoes: which echoes the game locks or discards", hash("#echoes/plan"), "echo management plan lock discard code share import data bank");
  L.push({ t: "Import pull history", s: "From another pull tracker's export", k: "Action", ic: "act", kw: "import export json wuwatracker pulls history old", go: () => impPick() });
  page("Leaderboard", "Your builds and echoes ranked with your friends'", hash("#leaderboard"), "leaderboard friends ranking best builds echoes");
  page("Teams", "Focus next and your teams", hash("#teams"), "team comps");
  page("Endstate Matrix", "Bosses, buffs and teams for this phase", hash("#matrix"), "matrix endgame bosses buffs lineup vigor");
  EX_TABS.forEach(([t, l]) => page(l, t === "sim" || t === "wrap" ? "Convene" : "Resonators", hash("#extras/" + t), "extras fun"));
  L.push({ t: "Convene \u00d710", s: "Convene Simulator", k: "Action", ic: "act", kw: "simulator pull gacha ten", go: () => { location.hash = "#extras/sim"; setTimeout(() => simPull(10), 120); } });
  L.push({ t: "Compare builds", s: "Two builds side by side", k: "Action", ic: "act", kw: "compare versus vs side by side setup snapshot", go: () => vsOpen(state.view === "build" ? bld.key : "") });
  L.push({ t: "Echoes from screenshots", s: "Paste, drop or pick them", k: "Action", ic: "act", kw: "import ocr screenshot picture echo bag", go: () => eiOpen(null, state.view === "build" && bld.edit ? "build" : "bag") });
  L.push({ t: "What's new", s: "This version's changes", k: "Action", ic: "act", kw: "changelog update news", go: () => wnOpen() });
  collItems().filter(x => x.count > 0).forEach(x => {
    if (x.weapon) L.push({ t: x.name, s: `R${wRank(x)}${DOT}${x.q}${STAR} weapon`, k: "Weapon", ic: "wpn", img: ICONS[x.name], kw: "weapon",
      go: () => { coll.kind = "wp"; coll.q = x.name; location.hash = "#collection"; setTimeout(() => { const i = $("coSearch"); if (i) i.value = x.name; renderCollection(); }, 60); } });
    else L.push({ t: x.name, s: [`S${Math.min(6, x.count - 1)}`, x.el || elOf(x.name), BUILDS[x.k] ? "Build" : "No build yet"].filter(Boolean).join(DOT), k: "Resonator", img: ICONS[x.name] || resPic(x.name), kw: "resonator build " + (x.el || elOf(x.name)), go: hash("#build/" + x.k) });
  });
  return L;
}
// best first: the whole name, then the start of it, then the start of a word, then anywhere, then letters in order
function qsScore(x, q) {
  const t = x.t.toLowerCase(), all = (t + " " + x.s + " " + x.kw).toLowerCase();
  if (t === q) return 100;
  if (t.startsWith(q)) return 90 - t.length / 100;
  if (new RegExp("\\b" + q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).test(t)) return 75;
  if (t.includes(q)) return 60;
  if (q.split(/\s+/).every(w => all.includes(w))) return 45;
  let i = 0; for (const c of t) if (c === q[i]) i++;
  return i === q.length && q.length > 1 ? 20 : 0;
}
const qsRecent = () => { try { return JSON.parse(store.get("wuwa.qsRecent") || "[]"); } catch (e) { return []; } };
function qsRender() {
  const q = qs.q.trim().toLowerCase(), I = qs.all || (qs.all = qsIndex());
  let list, head = "";
  if (!q) {
    const R = qsRecent().map(t => I.find(x => x.k + ":" + x.t === t)).filter(Boolean).slice(0, 5);
    list = R.concat(I.filter(x => x.k === "Page" && !R.includes(x)).slice(0, 8 - R.length));
    head = R.length ? "Recent" : "Pages";
  } else {
    const sc = I.map(x => [x, qsScore(x, q)]), real = sc.some(p => p[1] >= 45);
    list = sc.filter(p => p[1] >= (real ? 45 : 1)).sort((a, b) => b[1] - a[1] || a[0].t.localeCompare(b[0].t)).slice(0, 40).map(p => p[0]);
  }
  qs.list = list; qs.i = Math.min(qs.i, Math.max(0, list.length - 1));
  const mark = t => { if (!q) return esc(t); const i = t.toLowerCase().indexOf(q); return i < 0 ? esc(t) : esc(t.slice(0, i)) + "<mark>" + esc(t.slice(i, i + q.length)) + "</mark>" + esc(t.slice(i + q.length)); };
  $("qsList").innerHTML = (head ? `<div class="qs-head">${head}</div>` : "") + (list.length ? list.map((x, i) => `<button type="button" class="qs-it${i === qs.i ? " on" : ""}" data-qi="${i}" role="option" aria-selected="${i === qs.i}">
      <span class="qs-ic${x.img ? " pic" : ""}">${x.img ? `<img src="${esc(x.img)}" alt="">` : qsIco(x.ic || "page")}</span>
      <span class="qs-t"><b>${mark(x.t)}</b><small>${esc(x.s)}</small></span><span class="qs-k">${x.k}</span></button>`).join("")
    : `<div class="qs-none">Nothing matches &ldquo;${esc(qs.q)}&rdquo;</div>`);
}
function qsOpen() {
  const m = $("qsModal"); if (!m.hidden) return;
  qs.q = ""; qs.i = 0; qs.all = null; $("qsInp").value = "";
  m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  qsRender(); setTimeout(() => $("qsInp").focus(), 0);
}
function qsClose() {
  const m = $("qsModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 160);
}
function qsGo(i) {
  const x = qs.list[i]; if (!x) return;
  const key = x.k + ":" + x.t, R = qsRecent().filter(t => t !== key); R.unshift(key);
  store.set("wuwa.qsRecent", JSON.stringify(R.slice(0, 6)));
  qsClose(); x.go();
}
$("qsInp").addEventListener("input", e => { qs.q = e.target.value; qs.i = 0; qsRender(); $("qsList").scrollTop = 0; });
$("qsInp").addEventListener("keydown", e => {
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault(); if (!qs.list.length) return;
    qs.i = (qs.i + (e.key === "ArrowDown" ? 1 : qs.list.length - 1)) % qs.list.length;
    $("qsList").querySelectorAll(".qs-it").forEach((b, i) => { b.classList.toggle("on", i === qs.i); b.setAttribute("aria-selected", i === qs.i); if (i === qs.i) b.scrollIntoView({ block: "nearest" }); });
  } else if (e.key === "Enter") { e.preventDefault(); qsGo(qs.i); }
});
$("qsList").addEventListener("click", e => { const b = e.target.closest("[data-qi]"); if (b) qsGo(+b.dataset.qi); });
$("qsList").addEventListener("mousemove", e => {
  const b = e.target.closest("[data-qi]"); if (!b || +b.dataset.qi === qs.i) return;
  qs.i = +b.dataset.qi; $("qsList").querySelectorAll(".qs-it").forEach((x, i) => x.classList.toggle("on", i === qs.i));
});
$("qsModal").addEventListener("click", e => { if (e.target === $("qsModal")) qsClose(); });
$("qsBtn").onclick = qsOpen;
document.addEventListener("keydown", e => {
  const typing = /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement && document.activeElement.tagName) || (document.activeElement && document.activeElement.isContentEditable);
  if ((e.ctrlKey || e.metaKey) && !e.altKey && e.key.toLowerCase() === "k") { e.preventDefault(); if ($("qsModal").hidden) qsOpen(); else qsClose(); }
  else if (e.key === "/" && !typing && $("qsModal").hidden && $("cfModal").hidden) { e.preventDefault(); qsOpen(); }
  else if (e.key === "Escape" && !$("qsModal").hidden) { e.stopImmediatePropagation(); qsClose(); }
}, true);

