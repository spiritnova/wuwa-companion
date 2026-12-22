let DATA = null;

// Standard-banner 5-star resonators: getting one of these on the featured resonator banner = lost 50/50.
const STANDARD_5 = ["Verina", "Encore", "Calcharo", "Lingyang", "Jianxin"];   // fallback when no official notice covers the date
const FEATURED_RES = 1;
const STAR = "\u2726";
const nameKey = s => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
// lookups by display name, matched on a normalized key (e.g. "Yangyang: Xuanling" == "Yangyang Xuanling")
// image files spell "&" as "and" (e.g. Lux & Umbra -> lux-and-umbra)
// Rover has one picture per look; "Rover" and "Rover (Spectro)" etc. use the one picked on the Build page
const roverLook = () => store.get("wuwa.rover") === "m" ? "m" : "f";
const imgFor = (map, n) => { map = map || {}; if (/^Rover( \(|$)/.test(String(n || ""))) n = roverLook() === "m" ? "Male Rover" : "Female Rover"; return map[nameKey(n)] || map[nameKey(String(n || "").replace(/&/g, " and "))]; };
const ICONS = new Proxy({}, { get: (_, n) => imgFor(DATA && DATA.icons, n) });
const ART = new Proxy({}, { get: (_, n) => imgFor(DATA && DATA.art, n) });

// ---------- official banner notices (wutheringwaves.kurogames.com); all their times are server time
let srvHours = 8;   // UTC offset of the player's server, set by the server picker
const srvNow = () => new Date(Date.now() + srvHours * 36e5).toISOString().slice(0, 19).replace("T", " ");
const srvToMs = s => Date.parse(String(s).replace(" ", "T") + "Z") - srvHours * 36e5;
const MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const fmtSrv = s => { const m = /(\d{4})-(\d\d)-(\d\d) (\d\d:\d\d)/.exec(s || ""); return m ? `${MON[+m[2] - 1]} ${+m[3]}, ${m[4]}` : String(s || ""); };
// which official banners feed each pull pool (Anniversary banners share the featured resonator pity)
const OFFICIAL_POOL = { 1: ["resonator", ["featured"]], 2: ["weapon", ["featured"]], 10: ["resonator", ["collab"]], 11: ["weapon", ["collab"]], 12: ["resonator", ["reverb"]], 13: ["weapon", ["reverb"]] };
function officialAt(item, kinds, t) {
  const o = DATA && DATA.official, tt = String(t).slice(0, 16);
  return arr(o && o.banners).filter(b => b.item === item && kinds.includes(b.kind) && String(b.start).slice(0, 16) <= tt && tt <= String(b.end).slice(0, 16));
}
// banners that start with a version update have their start in UTC+8 (start8: the update is the same moment on every server):
// turn it into the player's server time. Runs when the data comes in and when the server is changed.
function officialTimes() {
  arr(DATA && DATA.official && DATA.official.banners).forEach(b => {
    if (!b.start8) return;
    const t = new Date(Date.parse(String(b.start8).replace(" ", "T") + "Z") + (srvHours - 8) * 36e5);
    if (!isNaN(t)) b.start = t.toISOString().slice(0, 19).replace("T", " ");
  });
}
function liveBanners(type) { const m = OFFICIAL_POOL[type]; return m ? officialAt(m[0], m[1], srvNow()) : []; }
// ---------- endgame resets (server time). Tower of Adversity's Hazard Zone and Whimpering Wastes each reset every 28 days,
// on a Monday at 04:00, two weeks apart. The Endstate Matrix runs with the game version: it opens a week after the version
// starts and ends at the first 04:00 after the version's last banner (both read from the official banner notices). Unlike
// the others, its times are 04:00 UTC+8 on every server (the Asia server's), matching the in-game countdown.
const EG_CYCLE = 28 * 864e5;
const egAt = (y, m, d) => Date.UTC(y, m - 1, d, 4) - srvHours * 36e5;
const egNext = (anchor, now) => anchor + Math.ceil((now - anchor + 1) / EG_CYCLE) * EG_CYCLE;
const egDay4 = ms => { const off = 8 * 36e5, t = new Date(ms + off); return Date.UTC(t.getUTCFullYear(), t.getUTCMonth(), t.getUTCDate(), 4) - off; };
const egMs8 = str => Date.parse(String(str).replace(" ", "T") + "Z") - 8 * 36e5;   // a notice time read as UTC+8
function egMatrix(now) {
  const vers = {};
  arr(DATA && DATA.official && DATA.official.banners).filter(b => b.version && b.kind === "featured" && b.start && b.end).forEach(b => {
    const v = vers[b.version] = vers[b.version] || { s: Infinity, e: 0 };
    v.s = Math.min(v.s, egMs8(b.start8 || b.start)); v.e = Math.max(v.e, egMs8(b.end));
  });
  // the second phase's banners aren't announced until it's close: the version ends with the last phase on the schedule
  Object.keys(vers).forEach(v => arr(((DATA && DATA.phases) || {})[v]).forEach(p => { if (p && p.end) vers[v].e = Math.max(vers[v].e, egMs8(p.end + " 11:59:00")); }));
  const L = Object.entries(vers).map(([v, x]) => { let close = egDay4(x.e); if (close <= x.e) close += 864e5; return { v, open: egDay4(x.s) + 7 * 864e5, close }; }).sort((a, b) => a.open - b.open);
  if (!L.length) return null;
  const cur = L.find(x => now < x.close);
  if (!cur) return { v: L[L.length - 1].v, off: true };
  return now < cur.open ? { v: cur.v, at: cur.open, opens: true } : { v: cur.v, at: cur.close };
}
function egList(now) {
  const m = egMatrix(now);
  return [
    { n: "Tower of Adversity", s: "Tower", sub: "Hazard Zone", at: egNext(egAt(2026, 12, 7), now), verb: "Resets" },
    { n: "Whimpering Wastes", s: "Wastes", sub: "Chasm and Torrents", at: egNext(egAt(2026, 12, 21), now), verb: "Resets" },
    !m ? { n: "Endstate Matrix", s: "Matrix", sub: "No version info yet", at: 0 }
      : m.off ? { n: "Endstate Matrix", s: "Matrix", sub: "Opens a week into the next version", at: 0 }
      : { n: "Endstate Matrix", s: "Matrix", sub: m.opens ? `Version ${m.v} phase` : `Version ${m.v} phase`, at: m.at, verb: m.opens ? "Opens" : "Ends" }
  ];
}
const EG_ICO = [
  '<path d="M8 21V9l4-5 4 5v12"/><path d="M5 21h14"/><path d="M10 13h4M10 17h4"/>',
  '<path d="M3 15c2.5 0 2.5-2 5-2s2.5 2 5 2 2.5-2 5-2 2 1 3 1.5"/><path d="M3 19c2.5 0 2.5-2 5-2s2.5 2 5 2 2.5-2 5-2 2 1 3 1.5"/><path d="M12 3v7M9 7l3 3 3-3"/>',
  '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><rect x="14" y="14" width="6" height="6" rx="1"/>'
];
const uniqNames = l => l.filter((x, i) => l.findIndex(y => nameKey(y) === nameKey(x)) === i);
const OFFICIAL_NEWS = "https://wutheringwaves.kurogames.com/en/main/news/detail/";
function officialReview(name) {
  const r = (DATA && DATA.official && DATA.official.reviews) || {};
  const k = Object.keys(r).find(x => nameKey(x) === nameKey(name));
  return k ? OFFICIAL_NEWS + r[k] : "";
}

const arr = x => Array.isArray(x) ? x : (x == null ? [] : [x]);
const esc = s => String(s == null ? "" : s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const fmt = n => Number(n).toLocaleString("en-US");
const tier = (p, q) => q === 4 ? (p <= 6 ? "good" : p <= 8 ? "mid" : "bad") : (p <= 45 ? "good" : p <= 65 ? "mid" : "bad");
const $ = id => document.getElementById(id);
// ---------- pop-up windows (.modal): one shared open and close for all of them
// modalOpen shows one and stops the page behind it from scrolling. modalClose fades it out, gives the keyboard back to
// whatever opened it, and lets the page scroll again once no other pop-up is still open. Escape closes only the pop-up on
// top (an open dropdown goes first); modalEsc(id, fn) says what Escape does for one that needs more than closing.
const MODAL = { open: [], esc: {} };
function modalOpen(id) {
  const m = $(id);
  m.classList.remove("closing");
  if (m.hidden || !MODAL.open.some(x => x.id === id)) {
    MODAL.open = MODAL.open.filter(x => x.id !== id);
    MODAL.open.push({ id, back: m.hidden ? document.activeElement : null });
  }
  m.hidden = false;
  document.body.classList.add("noscroll");
  return m;
}
function modalClose(id) {
  const m = $(id);
  if (m.hidden || m.classList.contains("closing")) return false;
  const i = MODAL.open.findIndex(x => x.id === id), was = i >= 0 ? MODAL.open.splice(i, 1)[0] : null;
  if (!document.querySelector(`.modal:not([hidden]):not(.closing):not(#${id})`)) document.body.classList.remove("noscroll");
  // the keyboard goes back where it was, unless the code closing it already moved it somewhere else
  const a = document.activeElement, back = was && was.back;
  if (back && back !== document.body && back.isConnected && back.offsetParent && (!a || a === document.body || m.contains(a))) back.focus({ preventScroll: true });
  if (typeof REDUCED !== "undefined" && REDUCED) { m.hidden = true; return true; }
  m.classList.add("closing");
  // opened again while it was fading out: it stays
  setTimeout(() => { if (m.classList.contains("closing")) { m.hidden = true; m.classList.remove("closing"); } }, 180);
  return true;
}
const modalTop = () => { const L = MODAL.open.filter(x => !$(x.id).hidden && !$(x.id).classList.contains("closing")); return L.length ? L[L.length - 1].id : ""; };
const modalEsc = (id, fn) => { MODAL.esc[id] = fn; };
document.addEventListener("keydown", e => {
  if (e.key !== "Escape" || e.defaultPrevented) return;
  const id = modalTop(); if (!id || document.querySelector(".dd.open")) return;
  e.preventDefault();
  (MODAL.esc[id] || (() => modalClose(id)))();
});
const store = { get(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }, set(k, v) { try { localStorage.setItem(k, v); } catch (e) {} } };
// ---------- profiles: several people on one PC. A profile is a name plus the UID of a game account: it shows that
// account's pulls, and keeps its own settings, Collection edits, builds and plans. The profile in use keeps its things
// in the usual wuwa.* keys; the others are packed away in wuwa.prof.<id> (all of it goes to saved.js).
const PROF_SHARED = /^wuwa\.(theme$|bg$|profiles$|prof\.|_)/;
function profs() {
  let P = null; try { P = JSON.parse(store.get("wuwa.profiles") || "null"); } catch (e) { }
  if (!P || !Array.isArray(P.list) || !P.list.length) P = { list: [{ id: "p1", name: "", uid: "" }], cur: "p1", seen: "" };
  if (!P.list.some(p => p.id === P.cur)) P.cur = P.list[0].id;
  return P;
}
const profSave = P => store.set("wuwa.profiles", JSON.stringify(P));
const profCur = (P = profs()) => P.list.find(p => p.id === P.cur);
const profLabel = p => p.name || (p.uid ? "UID " + p.uid : "New profile");
function profNew(uid) { const P = profs(), id = "p" + Date.now().toString(36); P.list.push({ id, name: "", uid: uid || "" }); profSave(P); return id; }
// swap the profile in use: pack this one's keys away (or, when it's being deleted, drop it), unpack the other's, reload
function profSwitch(id, drop) {
  const P = profs(); if (id === P.cur || !P.list.some(p => p.id === id)) return;
  if (drop) { olForget(P.cur); P.list = P.list.filter(p => p.id !== P.cur); }
  const ls = localStorage, keys = [];
  for (let i = 0; i < ls.length; i++) { const k = ls.key(i); if (/^wuwa\./.test(k) && !PROF_SHARED.test(k)) keys.push(k); }
  if (!drop) { const bag = {}; keys.forEach(k => bag[k] = ls.getItem(k)); ls.setItem("wuwa.prof." + P.cur, JSON.stringify(bag)); }
  keys.forEach(k => ls.removeItem(k));
  let nb = {}; try { nb = JSON.parse(ls.getItem("wuwa.prof." + id) || "{}") || {}; } catch (e) { }
  Object.keys(nb).forEach(k => ls.setItem(k, nb[k]));
  ls.removeItem("wuwa.prof." + id);
  P.cur = id; profSave(P);
  location.reload();
}
const acctOf = uid => (uid && DATA && DATA.accounts && DATA.accounts[String(uid)]) || null;
const acctPulls = uid => { const a = acctOf(uid); return a ? arr(a.pools).reduce((n, p) => n + arr(p.records).length, 0) : 0; };
function acctPools() {
  const u = String(profCur().uid || ""), a = acctOf(u);
  return a ? arr(a.pools) : DATA && u && String(DATA.player) === u ? arr(DATA.pools) : [];
}
// after the tracker fetched an account's pulls, show that account: its profile, the empty profile in use, or a new one
function profOnData() {
  const P = profs(), me = profCur(P), u = String((DATA && DATA.player) || "");
  if (!u || DATA.t === P.seen) return false;
  const first = !P.seen; P.seen = DATA.t;
  const own = P.list.find(p => p.uid === u);
  if ((first || DATA.fresh) && !me.uid && !own) { me.uid = u; profSave(P); return false; }
  profSave(P);
  if (!DATA.fresh || me.uid === u) return false;
  profSwitch(own ? own.id : profNew(u));
  return true;
}
const chev = d => `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
const ICON = {
  first: chev('<path d="m17 18-6-6 6-6"/><path d="M7 6v12"/>'),
  prev: chev('<path d="m15 18-6-6 6-6"/>'),
  next: chev('<path d="m9 18 6-6-6-6"/>'),
  last: chev('<path d="m7 18 6-6-6-6"/><path d="M17 6v12"/>'),
  down: chev('<path d="m6 9 6 6 6-6"/>'),
};

