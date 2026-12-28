// ================================================================== motion
// Entrance animations run only when something new appears (a page opens, a filter or banner changes), never while typing.
const REDUCED = matchMedia("(prefers-reduced-motion: reduce)").matches;
// every window closes on a click on the dark backdrop, but only when the press started there too: pressing inside the
// window and letting go outside it (a slipped finger, selecting text) leaves it open
let pressAt = null;
document.addEventListener("pointerdown", e => { pressAt = e.target; }, true);
document.addEventListener("click", e => { const t = e.target; if (t && t.classList && t.classList.contains("modal") && pressAt && pressAt !== t) e.stopImmediatePropagation(); }, true);
const motion = { first: false };
function popIn(els, clip) {   // fresh cards fade and rise in, one after another
  if (REDUCED) return;
  els = [...els]; els.forEach(el => el.classList.remove("pop-in"));
  // only cards you can see animate; ones further down are left alone, so nothing appears late in a batch
  const box = clip ? clip.getBoundingClientRect() : { top: 0, bottom: innerHeight };
  const seen = els.filter(el => { const r = el.getBoundingClientRect(); return r.bottom > box.top && r.top < box.bottom; });
  if (!seen.length) return;
  seen.forEach((el, i) => el.style.setProperty("--i", Math.min(i, 16)));
  void seen[0].offsetWidth;
  seen.forEach(el => el.classList.add("pop-in"));
}
function replayClass(el, cls) { if (!el || REDUCED) return; el.classList.remove(cls); void el.offsetWidth; el.classList.add(cls); }
// numbers count from their old value to the new one (from 0 when a page opens); bars grow the same way
const NUM_SEL = ".wr-num, .tile .v, .kv b, .meter .top b, .verdict .num, .chip b, .bcard .big, .diff.types td.num";
const NUM_RE = /\d[\d,]*(?:\.\d+)?/g;
const tweens = new WeakMap();
function tweenText(el, from) {
  // a count still running (the page drew itself and then played its entrance again) keeps its real end number, not the 0 it shows now
  const run = tweens.get(el), to = run && !run.done ? run.to : el.textContent;
  if (run && !run.done) { run.done = true; el.textContent = to; }
  if (REDUCED || from === to || el.children.length) return;
  const tNums = to.match(NUM_RE);
  if (!tNums) return;
  let fNums;
  if (from == null) fNums = tNums.map(() => "0");
  else { if (from.replace(NUM_RE, "#") !== to.replace(NUM_RE, "#")) return; fNums = from.match(NUM_RE); }
  const parse = s => parseFloat(s.replace(/,/g, "")), parts = to.split(NUM_RE);
  const show = (v, tok) => { const d = (tok.split(".")[1] || "").length; return tok.includes(",") ? v.toLocaleString("en-US", { minimumFractionDigits: d, maximumFractionDigits: d }) : v.toFixed(d); };
  const id = { to, done: false }, t0 = performance.now(), D = 650;
  tweens.set(el, id);
  const step = now => {
    if (tweens.get(el) !== id || !el.isConnected) return;
    const k = Math.min(1, Math.max(0, (now - t0) / D)), e = 1 - Math.pow(1 - k, 3);
    if (k >= 1) id.done = true;
    el.textContent = k >= 1 ? to : parts.map((p, i) => i < tNums.length ? p + show(parse(fNums[i]) + (parse(tNums[i]) - parse(fNums[i])) * e, tNums[i]) : p).join("");
    if (k < 1) requestAnimationFrame(step);
  };
  step(t0);
}
function snapMotion(root) {
  return root ? { nums: [...root.querySelectorAll(NUM_SEL)].map(e => e.textContent), bars: [...root.querySelectorAll(".track i")].map(e => e.style.width) } : null;
}
function playMotion(root, snap) {
  if (!root || REDUCED) return;
  root.querySelectorAll(NUM_SEL).forEach((el, i) => tweenText(el, !snap ? null : i < snap.nums.length ? snap.nums[i] : el.textContent));
  const bars = [...root.querySelectorAll(".track i")].filter((el, i) => {
    const from = !snap ? "0%" : snap.bars[i];
    if (from == null || from === el.style.width) return false;
    el.dataset.to = el.style.width; el.style.transition = "none"; el.style.width = from; return true;
  });
  if (!bars.length) return;
  void root.offsetWidth;
  bars.forEach(el => { el.style.transition = ""; el.style.width = el.dataset.to; });
}
function enterView() {
  pageBg();
  const v = $("view-" + state.view);
  if (!v || REDUCED) return;
  playMotion(v, null);
  popIn(v.querySelectorAll(".bcard, #recent .cell, .coll .cv, .coll .ci, .tile, .bd-slotw, .wb-row, .hb, .pn-card, .hn-up, .cnx, .cnx-tz, .hn-chance, .td, .hm-step, .hm-l, .wr-cover, .wr-card, .ach-card, .sim-panel"));
}
// the gold underline glides between the page tabs
const navInk = (() => { const n = document.querySelector(".nav"); if (!n) return null; const i = document.createElement("i"); i.className = "nav-ink"; n.appendChild(i); return i; })();
function moveInk(instant) {
  const a = document.querySelector(".nav a.on");
  if (!navInk || !a) return;
  if (instant) navInk.style.transition = "none";
  navInk.style.width = a.offsetWidth * .8 + "px";
  navInk.style.transform = `translateX(${a.offsetLeft + a.offsetWidth * .1}px)`;
  if (instant) { void navInk.offsetWidth; navInk.style.transition = ""; }
  // narrow windows: the nav scrolls sideways, so keep the current page's link in view
  const n = a.parentElement;
  if (n.scrollWidth > n.clientWidth + 1 && (a.offsetLeft < n.scrollLeft || a.offsetLeft + a.offsetWidth > n.scrollLeft + n.clientWidth))
    n.scrollTo({ left: Math.max(0, a.offsetLeft - (n.clientWidth - a.offsetWidth) / 2), behavior: instant ? "auto" : "smooth" });
}
addEventListener("resize", () => moveInk(true));
addEventListener("load", () => moveInk(true));

// ---------- header
function renderHeader() {
const allPulls = pools.reduce((a, p) => a + p.total, 0);
const mChips = snapMotion($("chips"));
const me = profCur(), acc = acctOf(me.uid);
$("sub").textContent = DATA ? [profLabel(me), me.name && me.uid ? "UID " + me.uid : "", acc ? "updated " + acc.updated : ""].filter(Boolean).join("  \u00b7  ") : "Waiting for data...";
$("chips").innerHTML = !DATA ? "" : [
  [fmt(allPulls), "Pulls", "", '<i class="it" data-ico="rt"></i>'],
  [fmt(allAst()), "Astrites", "", '<i class="it" data-ico="ast"></i>'],
  [pools.reduce((a, p) => a + p.fives.length, 0), "5" + STAR, "g", '<svg class="chip-star" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2.5c.7 5.3 4.2 8.8 9.5 9.5-5.3.7-8.8 4.2-9.5 9.5-.7-5.3-4.2-8.8-9.5-9.5 5.3-.7 8.8-4.2 9.5-9.5Z"/></svg>'],
].map(([b, s, c, ic]) => `<div class="chip ${c}">${ic}<b>${b}</b><small>${s}</small></div>`).join("");
itemIcons($("chips"));
playMotion($("chips"), mChips);
}

// ---------- colour theme picker (top bar); the choice is saved and applied before the page paints
(function themes() {
  // [value, name, background, main colour]
  const T = [["resonance", "Resonance", "#141920", "#d3b57c"], ["homebound", "Homebound", "#f6f2ea", "#b98a3c"], ["discord", "Discord", "#2b2d31", "#5865f2"], ["navy", "Navy", "#111f38", "#f5c451"],
    ["abyss", "Abyss", "#111827", "#6ea8ff"], ["midnight", "Midnight", "#0d1119", "#8fb4ff"], ["obsidian", "Obsidian", "#000000", "#ffd000"],
    ["graphite", "Graphite", "#18191c", "#f1f1f1"], ["tidal", "Tidal", "#111d20", "#4fd1c5"], ["twilight", "Twilight", "#181424", "#a98bff"],
    ["aurora", "Aurora", "#1b1638", "aurora"],
    ["light", "Light", "#ffffff", "#5865f2"], ["paper", "Paper", "#fbf8f2", "#a86a12"], ["frost", "Frost", "#f9fbfd", "#2b78d0"], ["blossom", "Blossom", "#fffafc", "#c94f86"]];
  const LIGHT = ["homebound", "light", "paper", "frost", "blossom"];
  // a little round swatch: the background with the main colour as a ring (Aurora gets its gradient)
  const swatch = v => {
    const t = T.find(x => x[0] === v) || T[0];
    const ring = t[3] === "aurora" ? "url(#g)" : t[3];
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7c5cff"/><stop offset=".55" stop-color="#ff5fa2"/><stop offset="1" stop-color="#ffb86b"/></linearGradient></defs>` +
      `<circle cx="10" cy="10" r="8" fill="${t[2]}" stroke="${ring}" stroke-width="3.5"/>${LIGHT.includes(t[0]) ? `<circle cx="10" cy="10" r="6.25" fill="none" stroke="#000" stroke-opacity=".12" stroke-width=".75"/>` : ""}</svg>`;
    return "data:image/svg+xml," + encodeURIComponent(svg);
  };
  const cur = document.documentElement.dataset.theme || "resonance";   // the head script already checked the saved one
  $("themeBox").innerHTML = csel('id="theme" title="Colour theme"', T.map(x => [x[0], x[1]]), cur, { cls: "srv-dd theme-dd", icon: swatch, search: false });
  window.THEME_SW = { T, swatch };
  window.themePick = v => {   // same as choosing it in the dropdown
    const el = $("theme"), li = el && el.querySelector('li[data-v="' + v + '"]');
    if (!li) return;
    el.dataset.v = v; el.value = v;
    const lab = li.querySelector(".li-l"), sp = el.querySelector(".dd-btn span");
    if (lab) sp.innerHTML = lab.innerHTML; else sp.textContent = li.textContent;
    el.querySelectorAll("li").forEach(x => x.classList.toggle("sel", x === li));
    el.dispatchEvent(new Event("change", { bubbles: true }));
  };
  $("theme").addEventListener("change", e => {
    const root = document.documentElement;
    if (!REDUCED) { root.classList.add("theme-fade"); clearTimeout(themes.t); themes.t = setTimeout(() => root.classList.remove("theme-fade"), 450); }
    root.dataset.theme = e.target.value; root.classList.toggle("light", LIGHT.includes(e.target.value)); root.classList.toggle("ww", WW_TH.includes(e.target.value)); store.set("wuwa.theme", e.target.value); onpSync(); wwBg(); pageBg(); if ($("stBg")) { $("stBg").outerHTML = stBgHtml(); segGo($("stBg")); }
    homeWelcomeSync();
    document.querySelectorAll("#pfBody .st-th").forEach(b => b.classList.toggle("on", b.dataset.theme === e.target.value));
    stDirty();
  });
})();

// ---------- daily / weekly reset (04:00 server time; weekly on Monday)
(function resets() {
  const SRV = [["-5", "America"], ["1", "Europe"], ["8", "Asia"], ["8.1", "SEA"], ["8.2", "HMT"]];
  let saved = store.get("wuwa.server");
  if (!saved) {
    const off = -new Date().getTimezoneOffset() / 60;   // guess from this PC's time zone
    saved = off <= -3 ? "-5" : off <= 4 ? "1" : "8";
  }
  if (!SRV.some(x => x[0] === saved)) saved = "8";
  $("srvBox").innerHTML = csel('id="srv" title="Your game server (sets the reset times)"', SRV, saved, { cls: "srv-dd", lead: '<svg class="lead" width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3a14 14 0 0 1 0 18a14 14 0 0 1 0-18Z"/></svg>' });
  $("srv").addEventListener("change", e => { saved = e.target.value; store.set("wuwa.server", saved); tick(); if (pools.length) { renderBanners(); renderView(); } });
  const pad = n => String(n).padStart(2, "0");
  function tick() {
    const hNow = Math.trunc(parseFloat(saved));
    if (hNow !== srvHours) { srvHours = hNow; officialTimes(); }
    const off = srvHours * 36e5;
    const now = Date.now(), srv = new Date(now + off);          // "server wall clock" in UTC fields
    const day = Date.UTC(srv.getUTCFullYear(), srv.getUTCMonth(), srv.getUTCDate(), 4) - off;
    let daily = day > now ? day : day + 864e5;
    const dow = new Date(daily + off).getUTCDay();               // weekday of the next daily reset
    const weekly = daily + ((8 - dow) % 7) * 864e5;              // next Monday 04:00
    const d = Math.floor((daily - now) / 1000), w = Math.floor((weekly - now) / 1000);
    $("rDaily").textContent = `${pad(Math.floor(d / 3600))}h ${pad(Math.floor(d / 60) % 60)}m ${pad(d % 60)}s`;
    $("rWeekly").textContent = `${pad(Math.floor(w / 86400))}d ${pad(Math.floor(w / 3600) % 24)}h ${pad(Math.floor(w / 60) % 60)}m`;
    // endgame: the bar shows the soonest; the card lists all three
    const cd = ms => { const s = Math.max(0, Math.floor((ms - now) / 1000)); return `${pad(Math.floor(s / 86400))}d ${pad(Math.floor(s / 3600) % 24)}h ${pad(Math.floor(s / 60) % 60)}m`; };
    const when = ms => { const t = new Date(ms + off); return `${["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][t.getUTCDay()]}, ${MON[t.getUTCMonth()]} ${t.getUTCDate()}, ${pad(t.getUTCHours())}:${pad(t.getUTCMinutes())}`; };
    const EG = egList(now), soon = EG.filter(x => x.at).sort((a, b) => a.at - b.at)[0];
    if ($("egPop") && !$("egPop").dataset.built) try {   // qi is defined further down: build on the first tick after it is
      $("egPop").innerHTML = `<div class="eg-head">Endgame resets${qi("In your server's time (pick it at the left).\n\nTower of Adversity: the Hazard Zone resets every 28 days. The Stable and Experimental Zones don't reset.\n\nWhimpering Wastes: resets every 28 days, two weeks after the Tower.\n\nEndstate Matrix: each phase lasts one game version. It opens a week after the version starts and ends when the version does, from the official banner dates. Its times are the same moment on every server (04:00 on the Asia server), so on other servers it isn't at 04:00.")}</div>`
        + EG.map((x, i) => `<div class="eg-row"><svg class="eg-ico" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${EG_ICO[i]}</svg>
          <span class="eg-n"><b>${x.n}</b><small id="egS${i}"></small></span><span class="eg-t"><b id="egT${i}"></b><small id="egD${i}"></small></span></div>`).join("");
      $("egPop").dataset.built = "1";
    } catch (e) { }
    EG.forEach((x, i) => {
      if (!$("egT" + i)) return;
      $("egS" + i).textContent = x.sub;
      $("egT" + i).textContent = x.at ? cd(x.at) : "-";
      $("egD" + i).textContent = x.at ? x.verb + " " + when(x.at) : "";
    });
    if ($("egNext")) { $("egLbl").textContent = soon ? soon.s : "Endgame"; $("egNext").textContent = soon ? cd(soon.at) : "--"; }
  }
  tick(); setInterval(tick, 1000);
})();

// number fields: the mouse wheel scrolls the page and never changes the value (a focused field would step it)
document.addEventListener("wheel", e => { const t = e.target; if (t && t.tagName === "INPUT" && t.type === "number" && document.activeElement === t) t.blur(); }, { passive: true });

// ---------- state
const state = {
  pool: null, luck: 5,
  recentQ: { 4: false, 5: true }, recentPage: 0, recentPer: 40,
  histPool: "", histQ: { 5: true, 4: true, 3: false }, histSearch: "", histPage: 0, histPer: 10,
};
// star filters, rows per page and the history banner are remembered between visits
const FILTERS = (() => { try { return JSON.parse(store.get("wuwa.filters") || "{}") || {}; } catch (e) { return {}; } })();
["recentQ", "recentPer", "histQ", "histPer", "histPool"].forEach(k => { if (FILTERS[k] != null && typeof FILTERS[k] === typeof state[k]) state[k] = FILTERS[k]; });
function saveFilters() {
  ["recentQ", "recentPer", "histQ", "histPer"].forEach(k => FILTERS[k] = state[k]);
  store.set("wuwa.filters", JSON.stringify(FILTERS));
}
const cur = () => pools.find(p => p.type === state.pool);

// ---------- custom dropdown
function dropdown(el, items, value, onChange, opts = {}) {
  if (opts.up) el.classList.add("up");
  const label = () => (items.find(i => String(i.v) === String(value)) || items[0] || { l: "" }).l;
  el.innerHTML = `<button class="dd-btn" type="button"><span>${esc(label())}</span>${ICON.down}</button>
    <ul class="dd-menu">${items.map(i => `<li data-v="${esc(i.v)}" class="${String(i.v) === String(value) ? "sel" : ""}">${esc(i.l)}</li>`).join("")}</ul>`;
  el.querySelector(".dd-btn").onclick = e => {
    e.stopPropagation();
    const was = el.classList.contains("open");
    document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open"));
    if (!was) el.classList.add("open");
  };
  el.querySelectorAll("li").forEach(li => li.onclick = e => {
    e.stopPropagation();
    el.classList.remove("open");
    value = li.dataset.v;
    el.querySelector(".dd-btn span").textContent = li.textContent;
    el.querySelectorAll("li").forEach(x => x.classList.toggle("sel", x === li));
    onChange(value);
  });
}
// ---------- custom select (used everywhere instead of the native select element)
// csel(attrs, [[value, label], ...], value): fires a bubbling "change" event with el.value set
function csel(attrs, options, val, opts = {}) {
  const cur = options.find(o => String(o[0]) === String(val)) || options[0] || ["", ""];
  const find = (options.length > 12 && opts.search !== false) || opts.search ? `<li class="find"><input class="inp" type="text" placeholder="Search..." autocomplete="off"></li><li class="none hide">No matches</li>` : "";
  // opts.icon(value) -> picture shown before the label (e.g. Sonata set icons); opts.lead: a fixed icon at the start of the button
  const lab = (v, l) => { if (!opts.icon) return esc(l); const s = opts.icon(v); return `<span class="li-l">${s ? `<img src="${esc(s)}" alt="">` : ""}${esc(l)}</span>`; };
  return `<div class="dd cs ${opts.cls || ""}" ${attrs} data-v="${esc(cur[0])}"><button class="dd-btn" type="button">${opts.lead || ""}${opts.icon ? lab(cur[0], cur[1]) : `<span>${esc(cur[1])}</span>`}${ICON.down}</button>` +
    `<ul class="dd-menu">${opts.head || ""}${find}${options.map(([v, l]) => `<li data-v="${esc(v)}" class="${String(v) === String(cur[0]) ? "sel" : ""}${opts.rec && opts.rec[v] ? " is-rec" : ""}">${lab(v, l)}${opts.rec && opts.rec[v] ? `<em class="rec">${esc(opts.rec[v])}</em>` : ""}</li>`).join("")}</ul></div>`;
}
// themes with light text on the accent colour: pictures on selected pills are drawn white there
function onpSync() {
  const c = getComputedStyle(document.documentElement).getPropertyValue("--on-primary").trim(), m = c.match(/^#([0-9a-f]{6})$/i);
  let lt = false; if (m) { const v = parseInt(m[1], 16); lt = (0.299 * (v >> 16) + 0.587 * (v >> 8 & 255) + 0.114 * (v & 255)) / 255 > .55; }
  document.documentElement.classList.toggle("onp-lt", lt);
}
onpSync();
function cselOpen(el) {
  document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open"));
  const btn = el.querySelector(".dd-btn"), menu = el.querySelector(".dd-menu"), r = btn.getBoundingClientRect();
  // room above and below inside whatever clips it (a window's scrolling body, or the page): open towards the bigger side if it doesn't fit below
  let top = 0, bot = innerHeight;
  for (let p = el.parentElement; p && p !== document.body; p = p.parentElement) {
    if (/(auto|scroll|hidden)/.test(getComputedStyle(p).overflowY)) { const q = p.getBoundingClientRect(); top = Math.max(top, q.top); bot = Math.min(bot, q.bottom); break; }
  }
  const below = bot - r.bottom - 12, above = r.top - top - 12, need = Math.min(300, menu.scrollHeight), up = below < need && above > below;
  el.classList.toggle("up", up);
  if (el.classList.contains("cs")) menu.style.maxHeight = (need > (up ? above : below) ? Math.max(150, up ? above : below) + "px" : "");
  el.classList.toggle("rt", r.left + menu.offsetWidth > document.documentElement.clientWidth - 8);   // no room on the right: open leftwards
  el.classList.add("open");
  menu.querySelectorAll("li").forEach(li => li.classList.remove("hide", "act"));
  menu.querySelectorAll("li.none").forEach(li => li.classList.add("hide"));
  const s = menu.querySelector("li.sel");
  if (s) menu.scrollTop = s.offsetTop - menu.clientHeight / 2 + s.offsetHeight / 2;
  const f = menu.querySelector(".find .inp");
  if (f) { f.value = ""; setTimeout(() => f.focus(), 0); }
}
function cselPick(li) {
  const el = li.closest(".cs");
  el.classList.remove("open");
  el.dataset.v = li.dataset.v; el.value = li.dataset.v;
  const sp = el.querySelector(".dd-btn > span:last-of-type"), lab = li.querySelector(".li-l");   // the label: a lead picture before it can be a span too
  if (lab) sp.innerHTML = lab.innerHTML; else sp.textContent = li.textContent;
  el.querySelectorAll("li").forEach(x => x.classList.toggle("sel", x === li));
  el.querySelector(".dd-btn").focus();
  el.dispatchEvent(new Event("change", { bubbles: true }));
}
document.addEventListener("click", e => {
  const btn = e.target.closest(".cs > .dd-btn");
  if (btn) {
    e.stopPropagation();
    const el = btn.parentElement;
    if (el.classList.contains("open")) el.classList.remove("open"); else cselOpen(el);
    return;
  }
  const li = e.target.closest(".cs li[data-v]");
  if (li) { e.stopPropagation(); cselPick(li); return; }
  if (e.target.closest(".cs .dd-menu")) e.stopPropagation();   // clicks on the search box / gaps keep it open
}, true);
document.addEventListener("input", e => {
  if (!e.target.closest || !e.target.closest(".cs .find")) return;
  e.stopPropagation();
  const q = e.target.value.trim().toLowerCase(), menu = e.target.closest(".dd-menu");
  let first = true;
  menu.querySelectorAll("li[data-v]").forEach(li => {
    const show = !q || li.textContent.toLowerCase().includes(q);
    li.classList.toggle("hide", !show);
    li.classList.toggle("act", show && first && !!q);
    if (show) first = false;
  });
  const none = menu.querySelector("li.none");
  if (none) none.classList.toggle("hide", !first);   // nothing left to show
}, true);
// keyboard: arrows move, Enter picks, Escape closes (the shared Escape handler closes .dd.open)
document.addEventListener("keydown", e => {
  const el = e.target.closest && e.target.closest(".cs");
  if (!el) return;
  const open = el.classList.contains("open");
  if (!open && (e.key === "ArrowDown" || e.key === "ArrowUp") && e.target.classList.contains("dd-btn")) { e.preventDefault(); cselOpen(el); return; }
  if (!open) return;
  const items = [...el.querySelectorAll("li[data-v]:not(.hide):not(.gone)")];
  let i = items.findIndex(li => li.classList.contains("act"));
  if (i < 0) i = items.findIndex(li => li.classList.contains("sel"));
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault();
    i = Math.max(0, Math.min(items.length - 1, i + (e.key === "ArrowDown" ? 1 : -1)));
    items.forEach((li, k) => li.classList.toggle("act", k === i));
    if (items[i]) items[i].scrollIntoView({ block: "nearest" });
  } else if (e.key === "Enter") {
    e.preventDefault();
    if (items[i]) cselPick(items[i]);
  } else if (e.key === "Tab") el.classList.remove("open");
});

// ---------- tooltips (replaces the browser's title tooltips)
(function tooltips() {
  const tip = document.createElement("div");
  tip.id = "tip";
  document.body.appendChild(tip);
  let cur = null;
  const hide = () => { tip.classList.remove("on"); cur = null; };
  const show = el => {
    cur = el;
    if (!el || !(el.dataset.tip || el.dataset.tiph || el.dataset.hc) || el.closest(".dd.open")) { tip.classList.remove("on"); return; }
    const rich = (el.dataset.hc && hcHtml(el.dataset.hc)) || el.dataset.tiph || "";
    if (rich) tip.innerHTML = rich; else if (el.dataset.tip) tip.textContent = el.dataset.tip; else { tip.classList.remove("on"); return; }
    tip.classList.toggle("rich", !!rich);
    tip.classList.toggle("hc", /^<div class="hc-top/.test(rich));
    const r = el.getBoundingClientRect(), t = tip.getBoundingClientRect();
    let y = r.top - t.height - 8;
    if (y < 4) y = r.bottom + 8;
    if (rich) y = Math.max(4, Math.min(y, innerHeight - t.height - 4));   // a tall card never runs off the bottom
    let x = Math.max(4, Math.min(innerWidth - t.width - 4, r.left + r.width / 2 - t.width / 2));
    // a rich card goes beside what you point at when there's room, so it never covers it or slides under the top bar
    if (rich && r.right + t.width + 14 < innerWidth) { x = r.right + 10; y = Math.max(70, Math.min(innerHeight - t.height - 8, r.top + r.height / 2 - t.height / 2)); }
    tip.style.left = x + "px"; tip.style.top = y + "px";
    tip.classList.add("on");
  };
  document.addEventListener("mouseover", e => {
    let el = e.target.closest && e.target.closest("[title],[data-tip],[data-tiph],[data-hc]");
    // a resonator or weapon picture anywhere gets its hover card (not big art, menus, echo slots or cards that have their own)
    // (the picture itself, or a small frame around one picture)
    const t0 = e.target, t = t0 && (t0.tagName === "IMG" ? t0 : t0.querySelector && t0.children.length <= 3 && t0.offsetWidth <= 120 ? t0.querySelector(":scope > img") : null);
    if (t && !t.dataset.hc && t.width <= 120 && !t.closest("#tip, .dd, [data-tiph], [data-nohc], .bd-slot, .modal")) {
      const h = hcFromSrc(t.getAttribute("src")); if (h) { t.dataset.hc = h; el = t; }
    } else if (t && t.dataset.hc) el = t;
    if (el && el.hasAttribute("title")) { el.dataset.tip = el.getAttribute("title"); el.removeAttribute("title"); }
    if (el !== cur) show(el);
  });
  // "?" icons also open on tap (phones have no hover) and on keyboard focus
  document.addEventListener("click", e => { const q = e.target.closest && e.target.closest(".qi, .meter[data-tip]"); if (q) { e.preventDefault(); show(q); } });
  document.addEventListener("focusin", e => { if (e.target.classList && (e.target.classList.contains("qi") || e.target.matches(".meter[data-tip]"))) show(e.target); });
  document.addEventListener("focusout", e => { if (e.target === cur) hide(); });
  document.addEventListener("mouseleave", hide);
  window.addEventListener("hashchange", hide);   // switching pages removes the element under it
  document.addEventListener("mousedown", hide, true);
  window.addEventListener("scroll", hide, true);
})();
document.addEventListener("click", () => document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open")));
document.addEventListener("keydown", e => { if (e.key === "Escape") document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open")); });

function pager(el, total, page, per, perOptions, onPage, onPer, label = "Rows per page") {
  const pages = Math.max(1, Math.ceil(total / per));
  const from = total ? page * per + 1 : 0, to = Math.min(total, (page + 1) * per);
  el.innerHTML = `
    <div class="left">${label} <div class="dd"></div></div>
    <div class="right">
      <span class="info">${from}-${to} <span>of</span> ${fmt(total)}</span>
      <button class="pbtn" data-p="0" ${page === 0 ? "disabled" : ""} title="First">${ICON.first}</button>
      <button class="pbtn" data-p="${page - 1}" ${page === 0 ? "disabled" : ""} title="Previous">${ICON.prev}</button>
      <button class="pbtn" data-p="${page + 1}" ${page >= pages - 1 ? "disabled" : ""} title="Next">${ICON.next}</button>
      <button class="pbtn" data-p="${pages - 1}" ${page >= pages - 1 ? "disabled" : ""} title="Last">${ICON.last}</button>
    </div>`;
  dropdown(el.querySelector(".dd"), perOptions.map(n => ({ v: n, l: String(n) })), per, v => onPer(+v), { up: true });
  el.querySelectorAll(".pbtn").forEach(b => b.onclick = () => onPage(+b.dataset.p));
}

// ---------- banner cards
// art for banners without a featured unit (permanent / beginner)
const PITY_CAP = { 5: 50, 7: 1 };   // Novice Convene: 50, Giveback (selector): 1, everything else: 80
// Astrites a banner's pulls are worth: the Giveback Event Convene runs on a free voucher, so it counts as nothing
const FREE_POOLS = [7];
const astOf = p => FREE_POOLS.includes(p.type) ? 0 : p.total * 160;
const allAst = () => pools.reduce((a, p) => a + astOf(p), 0);
// The Novice and Beginner's Choice Convenes close for good with the first 5-star (or their last pull), and the Giveback one after its only pull
const CLOSES = { 5: 50, 6: 80, 7: 1 }, poolDone = p => !!CLOSES[p.type] && (p.fives.length > 0 || p.total >= CLOSES[p.type]);
const DEFAULT_ART = { 3: "Encore", 4: "Lustrous Razor", 5: "Jianxin", 6: "Calcharo" };
function bannerInfo(type) { const b = (DATA && DATA.banners) || {}; return b[type] || b[String(type)] || null; }
function timeLeft(end, official) {
  if (!end || end > "2100") return "";
  const ms = (official ? srvToMs(end) : Date.parse(end.replace(" ", "T") + "+08:00")) - Date.now();
  if (!(ms > 0)) return "";
  const d = Math.floor(ms / 864e5), h = Math.floor(ms / 36e5) % 24;
  return d > 0 ? `${d}d ${h}h left` : `${h}h left`;
}
function updateMore() {
  const b = $("banners");
  $("more").classList.toggle("hide", b.scrollTop + b.clientHeight >= b.scrollHeight - 4);
}
$("banners").addEventListener("scroll", updateMore);
window.addEventListener("resize", updateMore);
// the banner card's hover card: who's featured, with their faces, element and whether you have them yet
function bannerTip(name, feat, left, isWpn) {
  let H = null; try { H = isWpn ? null : resHaveAll(); } catch (e) { }
  const rows = feat.map(n => {
    const pic = ICONS[n] || resPic(n), el = isWpn ? "" : elOf(n), ei = el && typeIcon(el);
    const h = H ? H(n) : -2;
    const own = h >= 0 ? `<span class="bt-own">S${h}</span>` : h === -1 ? `<span class="bt-own no">Not owned</span>` : "";
    return `<div class="bt-row"><span class="bt-pic">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span>
      <span class="bt-nm"><b>${esc(n)}</b>${el ? `<small>${ei ? `<img src="${esc(ei)}" alt="">` : ""}${esc(el)}</small>` : ""}</span>${own}</div>`;
  }).join("");
  return `<div class="bt-h"><b>${esc(name)}</b>${left ? `<span>${esc(left)}</span>` : ""}</div>${rows ? `<div class="bt-list">${rows}</div>` : ""}`;
}
// banner cards with several featured units: which one is showing, per banner type, and the slow rotation
const bnSlide = {};
function bnSet(card, i) {
  const imgs = card.querySelectorAll(".art.sl"), n = imgs.length;
  if (n < 2) return;
  const old = imgs.length ? [...imgs].findIndex(im => im.classList.contains("cur")) : -1;
  i = ((i % n) + n) % n;
  if (old === i) return;
  imgs.forEach((im, k) => { im.classList.toggle("was", k === old); im.classList.toggle("cur", k === i); });
  card.querySelectorAll(".bdots i").forEach((el, k) => el.classList.toggle("cur", k === i));
  card.querySelectorAll(".bwn span").forEach((el, k) => el.classList.toggle("cur", k === i));
}
// a card and the cards linked to it (data-g): the featured resonators and their signature weapons show the same pair
function bnShow(card, i) {
  const g = card.dataset.g;
  bnSlide[g] = i;
  document.querySelectorAll("#banners .bcard").forEach(c => { if (c.dataset.g === g) bnSet(c, i); });
}
if (!REDUCED) setInterval(() => {
  if (document.hidden) return;
  // every 5s; hovering any card of a linked pair holds both
  const cards = [...document.querySelectorAll("#banners .bcard")].filter(c => c.querySelector(".art.sl"));
  const held = new Set(cards.filter(c => c.matches(":hover")).map(c => c.dataset.g));
  new Set(cards.map(c => c.dataset.g)).forEach(g => {
    if (held.has(g)) return;
    bnShow(cards.find(c => c.dataset.g === g), (bnSlide[g] || 0) + 1);
  });
}, 5000);
function renderBanners() {
  const scroll = $("banners").scrollTop, mB = snapMotion($("banners"));
  // the featured resonators shown on the Featured Resonator card, so its weapon card can follow the same order
  const lv1 = liveBanners(1), leadFeat = lv1.length ? uniqNames(lv1.flatMap(b => arr(b.five))).filter(n => ART[n]).slice(0, 4) : [];
  $("banners").innerHTML = pools.map(p => {
    // featured units running right now: official notices first, wuwatracker's list as a fallback
    const bn = bannerInfo(p.type), live = liveBanners(p.type);
    const feat = live.length ? uniqNames(live.flatMap(b => arr(b.five))) : bn && bn.featured ? [bn.featured] : [];
    const end = live.length ? live.map(b => b.end).sort()[0] : bn && bn.end;
    const isWpn = (OFFICIAL_POOL[p.type] || [])[0] === "weapon";
    const slides = feat.filter(n => ART[n]).slice(0, 4);   // several featured units take turns, one at a time
    let g = String(p.type);
    if (p.type === 1 && leadFeat.length > 1) g = "feat";
    if (isWpn && slides.length > 1 && slides.length === leadFeat.length) {
      const pos = w => leadFeat.findIndex(r => ownWeapon(r) && nameKey(ownWeapon(r)) === nameKey(w));
      if (slides.every(w => pos(w) >= 0)) { slides.sort((a, b) => pos(a) - pos(b)); g = "feat"; }
    }
    let arts = slides.slice(0, 1).map(n => ART[n]);
    if (!arts.length && ART[DEFAULT_ART[p.type]]) arts = [ART[DEFAULT_ART[p.type]]];
    if (!arts.length) {
      const lastArt = [...p.fives].reverse().find(r => ART[r.n]) || [...p.fours].reverse().find(r => ART[r.n]);
      if (lastArt) arts = [ART[lastArt.n]];
    }
    const fin = poolDone(p), left = fin ? "Finished" : end ? timeLeft(end, live.length > 0) : "";
    const cap = PITY_CAP[p.type] || 80;
    const multi = slides.length > 1, cur = multi ? (bnSlide[g] || 0) % slides.length : 0;
    const art = multi
      ? slides.map((n, i) => `<img class="art sl${/weapon-/.test(ART[n]) ? " wp" : ""}${i === cur ? " cur" : ""}" src="${esc(ART[n])}" alt="" loading="lazy">`).join("")
      : arts.map(src => `<img class="art ${/weapon-/.test(src) ? "wp" : ""}" src="${esc(src)}" alt="" loading="lazy">`).join("");
    const who = multi ? `<div class="bwho" aria-hidden="true"><span class="bdots">${slides.map((n, i) => `<i data-i="${i}" class="${i === cur ? "cur" : ""}"></i>`).join("")}</span>
      <span class="bwn">${slides.map((n, i) => `<span class="${i === cur ? "cur" : ""}">${esc(n)}</span>`).join("")}</span></div>` : "";
    const tip = bannerTip(p.name, feat, fin ? "" : left, isWpn) + (fin ? `<div class="bt-pity"><small>${p.type === 7 ? "You've picked your 5" + STAR + "." : `This banner closed after ${p.fives.length ? "your 5" + STAR : "its last pull"}, so it has no pity any more.`}</small></div>` : pityTip(p.p5, cap));
    return `<button class="bcard ${p.type === state.pool ? "on" : ""}" data-t="${p.type}" data-g="${g}" data-tiph="${esc(tip)}" aria-label="${esc([p.name, feat.join(", "), left].filter(Boolean).join(", "))}">
      <div class="pity">
        <div class="g">${fin ? `<div class="big">${p.total}</div><div class="lbl">${p.total === 1 ? "Pull" : "Pulls"} Used</div>` : `<div class="big">${p.p5}/${cap}</div><div class="lbl">5${STAR} Pity</div>${pityBar(p.p5, cap)}`}</div>
        <div class="p"${p.type === 7 ? ' style="visibility:hidden" aria-hidden="true"' : ""}><div class="big">${fin ? p.fours.length : p.p4 + "/10"}</div><div class="lbl">4${STAR} ${fin ? "Pulled" : "Pity"}</div></div>
      </div>
      <div class="bfoot"><div class="bname">${esc(p.name)}</div>${who}${left ? `<div class="bleft">${left}</div>` : ""}</div>
      ${art}
    </button>`;
  }).join("") || `<div class="panel empty">No pulls found.</div>`;
  $("banners").innerHTML = `<div class="list">${$("banners").innerHTML}</div>`;
  $("banners").scrollTop = scroll;
  $("banners").querySelectorAll(".bdots i").forEach(d => d.onclick = e => {
    e.stopPropagation(); bnShow(d.closest(".bcard"), +d.dataset.i);
  });
  $("banners").querySelectorAll(".bcard").forEach(b => b.onclick = () => {
    state.pool = +b.dataset.t; state.recentPage = 0;
    state.histPool = String(state.pool); state.histPage = 0;
    renderAll();
    popIn($("recent").querySelectorAll(".cell"));
  });
  playMotion($("banners"), mB);
  requestAnimationFrame(updateMore);
}

// ---------- overview + luck
// tip: what the bar means, shown when you point at (or tap) the bar, like the other ratings
function meter(label, value, pct, cap, capMuted, cls, tip) {
  return `<div class="meter ${cls || ""}"${tip ? ` data-tip="${esc(tip)}" tabindex="0"` : ""}>
    <div class="top"><span>${label}</span><b>${value}</b></div>
    <div class="track"><i style="width:${Math.max(0, Math.min(100, pct))}%"></i></div>
    ${cap ? `<div class="cap ${capMuted ? "muted" : ""}">${cap}</div>` : ""}
  </div>`;
}
function renderPanels() {
  const p = cur(); if (!p) return;
  const mO = snapMotion($("overview")), mL = snapMotion($("luck"));
  $("ovTitle").textContent = p.name;
  $("overview").innerHTML = `
    <div class="kv"><span>Total Pulls</span><b>${fmt(p.total)}</b></div>
    <div class="kv"><span>Total Astrites</span><span class="kv-v">${FREE_POOLS.includes(p.type) ? "" : `<i class="it" data-ico="ast"></i>`}<b>${FREE_POOLS.includes(p.type) ? "Free" : fmt(astOf(p))}</b></span></div>
    <div class="kv g"><span>5${STAR} Pulls</span><b>${p.fives.length}</b></div>
    <div class="kv p"><span>4${STAR} Pulls</span><b>${p.fours.length}</b></div>
    <div class="ov-foot">${poolDone(p) ? "Finished" : `Next 5${STAR} <b>${p.type === FEATURED_RES ? (p.guaranteed ? "Guaranteed" : "50/50") : "-"}</b>`}</div>`;

  const free = FREE_POOLS.includes(p.type), q = free ? 5 : state.luck;   // the free selector has no luck to rate, and no 4-stars
  const none = poolDone(p) ? "Not in your history" : "Pull more to unlock";
  itemIcons($("overview"));
  $("luckTitle").innerHTML = `${q}&#10022; Luck Rating`;
  $("luckPrev").innerHTML = ICON.prev; $("luckNext").innerHTML = ICON.next;
  $("luckPrev").disabled = q === 5; $("luckNext").disabled = q === 4 || free;
  let html;
  if (free) html = meter("5" + STAR + " Picked", String(p.fives.length), Math.min(100, p.fives.length * 100), "Every pull is a 5" + STAR + " of your choice", true, "",
    "This banner runs on a free voucher and lets you pick the 5" + STAR + ", so it has no pity or luck to rate. It doesn't count toward your luck anywhere else either.");
  else if (q === 5) {
    const pities = pk(p.fives).map(f => f.pity);
    const avg = p.avg;
    const rate = p.total ? p.fives.length / p.total * 100 : 0;
    html = meter(p.type === FEATURED_RES ? "Average Featured Pity" : "Average 5" + STAR + " Pity", avg == null ? "???" : avg.toFixed(2),
      avg == null ? 0 : (1 - (avg - 1) / 79) * 100,
      pities.length ? `Best ${Math.min(...pities)} \u00b7 Worst ${Math.max(...pities)}` : none, false, "",
      "How many pulls your 5" + STAR + "s on this banner took, on average. Lower is luckier.\n\nWith the official odds (1.8% a pull on average, soft pity included) a 5" + STAR + " takes about 56 pulls.");
    html += meter("Pull Ratio", p.fives.length ? rate.toFixed(2) + "%" : "???", rate / 2.5 * 100,
      p.fives.length ? `${p.fives.length} in ${fmt(p.total)} pulls` : none, false, "",
      "The share of your pulls on this banner that were 5" + STAR + ". Higher is luckier.\n\nThe official average is 1.8%, about 1 in every 56 pulls. The bar is full at 2.5%.");
    if (p.type === FEATURED_RES) {
      const n = p.won + p.lost, wr = n ? p.won / n * 100 : 0;
      html += meter("50/50 Wins", n ? wr.toFixed(1) + "%" : "???", wr, n ? `${p.won} won \u00b7 ${p.lost} lost` : none, false, "",
        "How many of your 50/50s you won: the featured 5" + STAR + " instead of a standard one. The odds are 50%.\n\nThe 5" + STAR + " after a lost 50/50 is guaranteed, so it isn't counted.");
    } else {
      html += meter("5" + STAR + " Pulled", String(p.fives.length), Math.min(100, p.fives.length * 10),
        p.type === 7 ? "Every pull is a 5" + STAR + " of your choice" : poolDone(p) ? "Finished" : `${(PITY_CAP[p.type] || 80) - p.p5} pulls until hard pity`, true, "",
        poolDone(p) && p.type !== 7 ? "How many 5" + STAR + "s you got on this banner. It closed after that, so there's no next one." : p.type === 7 ? "How many 5" + STAR + "s you picked on this banner." : "How many 5" + STAR + "s you got on this banner. Below: how many pulls are left until the next one is certain.");
    }
    const lp = poolLuck(p);
    if (lp != null) {
      const c = wantedFives(p), what = p.type === FEATURED_RES ? "featured 5" + STAR : "5" + STAR;
      html += meter("Luckier than",
        Math.round(lp * 100) + "%", lp * 100, `of players ${DOT} <b>${luckWord(lp)}</b>`, false, "", `Out of every player who made the same ${fmt(p.total)} pulls on this banner, the share who got fewer ${what}s than your ${c} (a tie counts as half).

Worked out exactly from the official odds: 0.8% a pull, 1.8% on average with soft pity, a 5${STAR} by pull 80${p.type === FEATURED_RES ? ", and a 50/50 with the guarantee after a loss" : ""}.`);
    }
  } else {
    const pities = pk(p.fours).map(f => f.pity);
    const avg4 = pities.length ? pities.reduce((a, b) => a + b, 0) / pities.length : null;
    const rate4 = p.total ? p.fours.length / p.total * 100 : 0;
    const chars = p.fours.filter(f => /resonator/i.test(f.k)).length;
    html = meter("Average 4" + STAR + " Pity", avg4 == null ? "???" : avg4.toFixed(2), avg4 == null ? 0 : (1 - (avg4 - 1) / 9) * 100,
      pities.length ? `Best ${Math.min(...pities)} \u00b7 Worst ${Math.max(...pities)}` : none, false, "p",
      "How many pulls your 4" + STAR + "s on this banner took, on average. Lower is luckier.\n\nA 4" + STAR + " or better is certain at least every 10 pulls.");
    html += meter("Pull Ratio", p.fours.length ? rate4.toFixed(2) + "%" : "???", rate4 / 15 * 100,
      p.fours.length ? `${p.fours.length} in ${fmt(p.total)} pulls` : none, false, "p",
      "The share of your pulls on this banner that were 4" + STAR + ". Higher is luckier. The bar is full at 15%.");
    html += meter("Resonators", p.fours.length ? (chars / p.fours.length * 100).toFixed(1) + "%" : "???", p.fours.length ? chars / p.fours.length * 100 : 0,
      p.fours.length ? `${chars} resonators \u00b7 ${p.fours.length - chars} weapons` : none, false, "p",
      "The share of your 4" + STAR + "s that were resonators rather than weapons.");
  }
  $("luck").innerHTML = html;
  playMotion($("overview"), mO); playMotion($("luck"), mL);
}
$("luckPrev").onclick = () => { state.luck = 5; renderPanels(); };
$("luckNext").onclick = () => { state.luck = 4; renderPanels(); };

// ---------- recent convenes
function renderRecent() {
  const p = cur(); if (!p) return;
  const list = p.rows.filter(r => state.recentQ[r.q]).reverse();
  const pages = Math.max(1, Math.ceil(list.length / state.recentPer));
  state.recentPage = Math.min(state.recentPage, pages - 1);
  const slice = list.slice(state.recentPage * state.recentPer, (state.recentPage + 1) * state.recentPer);
  $("recent").innerHTML = slice.map(r => `
    <button class="cell q${r.q}" type="button" data-i="${r.no - 1}" aria-label="${esc(`${r.n}, ${pityLbl(r)}. Share this pull`)}">
      ${avatar(r.n, r.q, { pity: r.pity, spark: r.status === "won",
        title: `${r.n}\n${r.t}\n${pityLbl(r)}${r.status === "lost" ? " \u00b7 lost 50/50" : r.status === "won" ? " \u00b7 won 50/50" : r.status === "guar" ? " \u00b7 guaranteed" : ""}\n\nClick to share it` })}
    </button>`).join("") || `<div class="empty">(no records to show)</div>`;
  pager($("recentPager"), list.length, state.recentPage, state.recentPer, [20, 40, 80],
    pg => { state.recentPage = pg; renderRecent(); }, per => { state.recentPer = per; state.recentPage = 0; saveFilters(); renderRecent(); }, "Items per page");
}
$("recentPills").querySelectorAll(".pill").forEach(b => b.onclick = () => {
  const q = +b.dataset.q; state.recentQ[q] = !state.recentQ[q];
  if (!state.recentQ[4] && !state.recentQ[5]) state.recentQ[q] = true;
  $("recentPills").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", !!state.recentQ[+x.dataset.q]));
  state.recentPage = 0; saveFilters(); renderRecent();
});

// ---------- history
function renderHistPool() {
  dropdown($("histPool"), [{ v: "", l: "All banners" }, ...pools.map(p => ({ v: String(p.type), l: p.name }))], state.histPool,
    v => { state.histPool = v; state.histPage = 0; FILTERS.histPool = v; saveFilters(); renderHist(); });
}
const TAG = { won: "Won 50/50", lost: "Lost 50/50", guar: "Guaranteed" };
function renderHist() {
  const q = state.histSearch.toLowerCase();
  const list = allRows.filter(r => (!state.histPool || String(r.type) === state.histPool) && state.histQ[r.q] &&
    (!q || String(r.n).toLowerCase().includes(q) || String(r.pool).toLowerCase().includes(q)));
  const pages = Math.max(1, Math.ceil(list.length / state.histPer));
  state.histPage = Math.min(state.histPage, pages - 1);
  const slice = list.slice(state.histPage * state.histPer, (state.histPage + 1) * state.histPer);
  $("histRows").innerHTML = slice.map(r => `
    <tr class="q${r.q}">
      <td class="no">${fmt(r.no)}</td>
      <td class="name"><div class="c">${r.q >= 4 ? avatar(r.n, r.q, { cls: "sm" }) : `<span class="dot"></span>`}<span>${esc(r.n)}</span>${TAG[r.status] ? `<span class="tag ${r.status}">${TAG[r.status]}</span>` : ""}</div></td>
      <td class="muted">${esc(r.pool)}</td>
      <td class="num ${r.q >= 4 && r.pity != null ? "t-" + tier(r.pity, r.q) : "muted"}"${r.q >= 4 && r.pity == null ? ` title="${pityLbl(r)}"` : ""}>${r.q >= 4 ? (r.pity == null ? "?" : r.pity) : ""}</td>
      <td class="muted">${esc(r.t)}</td>
    </tr>`).join("") || `<tr><td colspan="5" class="empty">No results.</td></tr>`;
  pager($("histPager"), list.length, state.histPage, state.histPer, [10, 25, 50, 100],
    pg => { state.histPage = pg; renderHist(); }, per => { state.histPer = per; state.histPage = 0; saveFilters(); renderHist(); });
}
$("histPills").querySelectorAll(".pill").forEach(b => b.onclick = () => {
  const q = +b.dataset.q; state.histQ[q] = !state.histQ[q];
  b.classList.toggle("on", state.histQ[q]); state.histPage = 0; saveFilters(); renderHist();
});
$("histPills").querySelectorAll(".pill").forEach(b => b.classList.toggle("on", !!state.histQ[b.dataset.q]));
$("recentPills").querySelectorAll(".pill").forEach(b => b.classList.toggle("on", !!state.recentQ[b.dataset.q]));

$("histSearch").addEventListener("input", e => { state.histSearch = e.target.value.trim(); state.histPage = 0; renderHist(); });

