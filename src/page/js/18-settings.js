// ================================================================== Settings: your profile, sign-in, privacy, profiles on this PC, backup
const OUT_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="m16 17 5-5-5-5"/><path d="M21 12H9"/></svg>';
const stI = d => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ST_IC = {
  gear: stI('<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06A1.65 1.65 0 0 0 4.68 15a1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06A1.65 1.65 0 0 0 9 4.68a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06A1.65 1.65 0 0 0 19.4 9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"/>'),
  user: stI('<circle cx="12" cy="8" r="4"/><path d="M4 21c.8-4 4-6 8-6s7.2 2 8 6"/>'),
  shield: stI('<path d="M12 3 4.5 6v5.5c0 4.6 3.2 8.3 7.5 9.5 4.3-1.2 7.5-4.9 7.5-9.5V6Z"/><path d="m9 12 2 2 4-4"/>'),
  lock: stI('<rect x="4.5" y="10.5" width="15" height="10.5" rx="2"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/><path d="M12 15v2"/>'),
  users: stI('<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.6-3.2 2.9-5 5.5-5s4.9 1.8 5.5 5"/><circle cx="17" cy="9" r="2.6"/><path d="M15.8 14.6c2.4-.3 4.3 1.2 4.8 4.4"/>'),
  cloud: stI('<path d="M7 18.5a4.5 4.5 0 0 1-.6-8.96A6 6 0 0 1 18 8.5a4 4 0 0 1-.5 10Z"/>'),
  pic: stI('<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.6"/><path d="m4 17 5-4 3.5 2.8L16.5 12l4 4"/>'),
  palette: stI('<path d="M12 3a9 9 0 0 0 0 18c1.1 0 1.7-.8 1.7-1.7 0-.5-.2-.9-.5-1.2-.3-.3-.5-.7-.5-1.2 0-.9.8-1.7 1.7-1.7H16a5 5 0 0 0 5-5c0-4-4-7.2-9-7.2Z"/><circle cx="7.5" cy="11" r="1.1" fill="currentColor"/><circle cx="10" cy="7.3" r="1.1" fill="currentColor"/><circle cx="14.5" cy="7.3" r="1.1" fill="currentColor"/><circle cx="17" cy="11" r="1.1" fill="currentColor"/>'),
  pen: stI('<path d="M4 20h4L19 9a2.1 2.1 0 0 0-3-3L5 17Z"/><path d="m14.5 7.5 3 3"/>'),
  hash: stI('<path d="M5 9h15M4 15h15M10 3 8 21M16 3l-2 18"/>'),
  copy: stI('<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4.5A1.5 1.5 0 0 1 3 13.5v-9A1.5 1.5 0 0 1 4.5 3h9A1.5 1.5 0 0 1 15 4.5V5"/>'),
  check: stI('<path d="m5 12.5 4.5 4.5L19 7.5"/>'),
  chev: stI('<path d="m9 6 6 6-6 6"/>'),
  share: stI('<circle cx="18" cy="5" r="2.5"/><circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="19" r="2.5"/><path d="m8.2 10.8 7.6-4.4M8.2 13.2l7.6 4.4"/>'),
  doc: stI('<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8Z"/><path d="M14 3v5h5M9 13h6M9 17h4"/>'),
  trash: stI('<path d="M4 7h16M10 11v6M14 11v6M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12M9 7V4h6v3"/>'),
  down: stI('<path d="M12 4v11M7 10l5 5 5-5M5 20h14"/>'),
  up: stI('<path d="M12 20V9M7 14l5-5 5 5M5 4h14"/>')
};
const ST_TABS = [["profile", "Profile", "user", "Profile Settings", "Update your profile information and preferences"],
  ["account", "Account Security", "shield", "Account Security", "How you sign in to compare builds with friends"],
  ["privacy", "Privacy & Data", "lock", "Privacy & Data", "What your friends can see, and your online data"],
  ["profiles", "Profiles", "users", "Profiles", "Everyone who uses the app on this PC"],
  ["backup", "Backup", "cloud", "Backup", "Move your data to another PC, or keep a copy safe"]];
const st = { tab: "profile", d: null, th0: "", err: "", avOpen: false, avQ: "", avBusy: false };
// the pen on your avatar: pick another one right here (your resonators, like the profile form offers)
function stAvList() {
  let cur = ""; try { cur = (ol.me && ol.me.avatar) || ""; } catch (e) { }
  const own = [...ownedRes().values()].map(x => x.name).filter(n => ICONS[n] || resPic(n)).sort((a, b) => a.localeCompare(b));
  if (cur && !own.includes(cur)) own.unshift(cur);
  return { cur, own };
}
function stAvGrid() {
  const { cur, own } = stAvList(), q = st.avQ.trim().toLowerCase(), l = q ? own.filter(n => n.toLowerCase().includes(q)) : own;
  const me = ol.me || {};
  return (q ? "" : `<button type="button" class="st-avo${!cur ? " on" : ""}" data-av-pick="" data-tip="Your initials">${avatar(olName(me), "", { nohc: true })}</button>`)
    + l.map(n => `<button type="button" class="st-avo${n === cur ? " on" : ""}" data-av-pick="${esc(n)}" data-tip="${esc(n)}">${avatar(n, "", { nohc: true })}</button>`).join("")
    + (l.length ? "" : `<div class="st-avnone">No resonator called "${esc(st.avQ.trim())}"</div>`);
}
function stAvHtml() {
  return `<div class="st-avq">${ST_IC_SEARCH}<input class="inp" type="text" data-st-avq value="${esc(st.avQ)}" placeholder="Search resonators" autocomplete="off" spellcheck="false" aria-label="Search avatars"></div>
    <div class="st-avg${st.avBusy ? " busy" : ""}" id="stAvG">${stAvGrid()}</div>`;
}
const ST_IC_SEARCH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/></svg>';
function stAvToggle(on) {
  st.avOpen = on; if (on) st.avQ = "";
  const p = $("stAvPop"), b = document.querySelector("[data-st-av]"); if (!p) return;
  if (on) { p.innerHTML = stAvHtml(); p.classList.add("open"); setTimeout(() => { const i = p.querySelector("[data-st-avq]"); if (i) i.focus(); }, 30); }
  else p.classList.remove("open");
  if (b) b.setAttribute("aria-expanded", on ? "true" : "false");
}
async function stAvPick(n) {
  if (st.avBusy || !ol.s || !ol.me) return;
  if ((ol.me.avatar || "") === n) { stAvToggle(false); return; }
  st.avBusy = true; const g = $("stAvG"); if (g) g.classList.add("busy");
  try {
    await olFetch("/rest/v1/profiles?id=eq." + encodeURIComponent(ol.s.id), { method: "PATCH", body: { avatar: n || null }, prefer: "return=minimal" });
    ol.me = Object.assign({}, ol.me, { avatar: n || null }); olPut("olme", ol.me);
    st.avBusy = false; st.avOpen = false; renderProfiles(); renderProfBox();
    const a = document.querySelector(".st-avw > .av"); if (a) replayClass(a, "pop");
    undoBar("Avatar updated", null);
  } catch (e) {
    st.avBusy = false; if (g) g.classList.remove("busy");
    undoBar("Couldn't save your avatar. Check your connection and try again.", null);
  }
}
const stTheme = () => document.documentElement.dataset.theme || "discord";
function stOnline() { try { return { s: ol.s, me: ol.s ? ol.me : null }; } catch (e) { return { s: null, me: null }; } }
const stHead = (ic, t, sub) => `<div class="st-ch"><span class="st-ci">${ST_IC[ic]}</span><div><b>${t}</b>${sub ? `<small>${sub}</small>` : ""}</div></div>`;
function stProfileHtml() {
  const P = profs(), cur = profCur(P), { s, me } = stOnline(), TS = window.THEME_SW, th = stTheme(), d = st.d;
  const a = acctOf(d.uid);
  const av = me ? olAv(me) : `<span class="st-av0">${esc((profLabel(cur)[0] || "?").toUpperCase())}</span>`;
  const hero = `<div class="st-card st-hero">
      <div class="st-avw">${av}${me ? `<button class="st-avedit" type="button" data-st-av aria-label="Change your avatar" aria-expanded="${st.avOpen ? "true" : "false"}">${ST_IC.pen}</button>
        <div class="st-avpop${st.avOpen ? " open" : ""}" id="stAvPop">${st.avOpen ? stAvHtml() : ""}</div>` : ""}</div>
      <div class="st-hn"><b>${esc(me ? olName(me) : profLabel(cur))}</b><small>${esc(me ? olAt(me) : cur.uid ? "UID " + cur.uid : "This PC")}</small>
        <span class="st-pill${s ? " on" : ""}"><i></i>${s ? (me ? "Signed in with Google" : "Signed in, no username yet") : "Not signed in"}</span></div>
      ${me ? `<button class="st-btn" type="button" data-pf-ol="edit">${ST_IC.pen}Edit Profile</button>`
        : s ? `<button class="st-btn" type="button" data-pf-ol="setup">${ST_IC.pen}Pick a username</button>`
        : `<button class="ol-g" type="button" data-pf-ol="in">${OL_G}Sign in with Google</button>`}
    </div>`;
  const theme = TS ? `<div class="st-card">${stHead("palette", "Theme", "Choose your preferred theme")}
      <div class="st-ths">${TS.T.map(t => `<button type="button" class="st-th${t[0] === th ? " on" : ""}" data-theme="${esc(t[0])}"><img src="${TS.swatch(t[0])}" alt="">${esc(t[1])}<span class="st-tick">${ST_IC.check}</span></button>`).join("")}</div></div>` : "";
  const meta = st.err ? `<span class="bad">${esc(st.err)}</span>` : a ? fmt(acctPulls(d.uid)) + " pulls \u00b7 updated " + esc(a.updated) : d.uid ? "No pulls fetched for this UID yet" : "No UID yet";
  const det = `<div class="st-card">${stHead("user", "Profile Details", "Your name on this PC, and the game account it shows")}
      <div class="st-fields">
        <label class="st-f"><span>Name</span><span class="st-inp">${ST_IC.user}<input class="inp" type="text" data-stf="name" value="${esc(d.name)}" placeholder="${esc(d.uid ? "UID " + d.uid : "Name")}" maxlength="24" autocomplete="off"></span></label>
        <label class="st-f"><span>UID</span><span class="st-inp">${ST_IC.hash}<input class="inp" type="text" data-stf="uid" value="${esc(d.uid)}" placeholder="9 digits" inputmode="numeric" maxlength="12" autocomplete="off">
          <button class="st-copy" type="button" data-st-copy aria-label="Copy UID" data-tip="Copy UID">${ST_IC.copy}</button></span></label>
      </div><div class="st-meta" id="stMeta">${meta}</div></div>`;
  return hero + theme + stBgHtml() + det;
}
function stAccountHtml() {
  const { s, me } = stOnline();
  return `<div class="st-card st-row"><span class="st-gl">${OL_G}</span><div class="st-rt"><b>Google</b><small>${s ? (me ? "Signed in as " + esc(olAt(me)) : "Signed in") : "Not signed in"}</small></div>
      ${s ? `<button class="st-btn" type="button" data-pf-ol="out">${OUT_SVG}Sign out</button>` : `<button class="ol-g" type="button" data-pf-ol="in">${OL_G}Sign in with Google</button>`}</div>
    <div class="st-card st-row"><span class="st-ci">${ST_IC.lock}</span><div class="st-rt"><b>Your password stays with Google</b><small>The app only keeps a sign-in key on this PC. Signing out removes it.</small></div></div>`;
}
function stPrivacyHtml() {
  const { s, me } = stOnline(), H = olHidden(), ks = Object.keys(BUILDS).filter(k => olHasSubs(BUILDS[k])), n = ks.filter(k => !H.has(k)).length;
  return `<div class="st-card st-row"><span class="st-ci">${ST_IC.share}</span><div class="st-rt"><b>Builds shared with friends</b>
      <small>${s && me ? `${n} of ${ks.length} build${ks.length === 1 ? "" : "s"}. Turn it off for one on its build page.` : "Nothing is shared while you're signed out."}</small></div></div>
    <div class="st-card st-row"><span class="st-ci">${ST_IC.doc}</span><div class="st-rt"><b>Privacy policy</b><small>What's kept online and who can see it</small></div>
      <a class="st-btn" href="${esc(OL.site)}/privacy" target="_blank" rel="noopener">Read it</a></div>
    ${s ? `<div class="st-card st-row st-danger"><span class="st-ci">${ST_IC.trash}</span><div class="st-rt"><b>Delete my online data</b><small>Your online profile, friend links and shared builds, for good. Everything on this PC stays.</small></div>
      <button class="st-btn st-del" type="button" data-pf-ol="del">Delete</button></div>` : ""}`;
}
function stProfilesHtml() {
  const P = profs(), many = P.list.length > 1;
  return `<div class="st-card">${P.list.map(p => {
      const a = acctOf(p.uid), on = p.id === P.cur;
      return `<div class="pf-row st-pfr" data-id="${esc(p.id)}"><span class="st-av0 sm">${esc((profLabel(p)[0] || "?").toUpperCase())}</span>
        <div class="st-rt"><b>${esc(profLabel(p))}</b><small>${p.uid ? "UID " + esc(p.uid) + " \u00b7 " : ""}${a ? fmt(acctPulls(p.uid)) + " pulls" : "No pulls yet"}</small></div>
        ${on ? `<span class="pf-on">In use</span>` : `<button class="st-btn sm" type="button" data-pf-use>Use</button>`}${many ? `<button class="st-btn sm" type="button" data-pf-del>Delete</button>` : ""}</div>`;
    }).join("")}<button class="st-btn st-add" type="button" id="pfAdd">+ Add profile</button></div>`;
}
function stBackupHtml() {
  return `<div class="st-card st-row"><span class="st-ci">${ST_IC.down}</span><div class="st-rt"><b>Download backup</b><small>One file with every profile's settings, builds, Collection edits and plans</small></div>
      <button class="st-btn" type="button" data-bk-out>Download</button></div>
    <div class="st-card st-row"><span class="st-ci">${ST_IC.up}</span><div class="st-rt"><b>Restore backup</b><small>Pulls aren't in it: they come from the game, kept in the &lt;uid&gt;.json files in wuwa-data</small></div>
      <button class="st-btn" type="button" data-bk-in>Restore</button></div>
    <div class="st-card st-row"><span class="st-ci">${ST_IC.up}</span><div class="st-rt"><b class="hq">Import pull history${qi(IMP_TIP)}</b><small>Pulls from another pull tracker's export</small></div>
      <button class="st-btn" type="button" data-imp>Import</button></div>`;
}
function renderProfiles() {
  const P = profs(), cur = profCur(P), { s } = stOnline();
  if (!st.d) st.d = { name: cur.name || "", uid: cur.uid || "" };
  const T = ST_TABS.find(t => t[0] === st.tab) || ST_TABS[0];
  $("stGear").innerHTML = ST_IC.gear;
  $("stNav").innerHTML = ST_TABS.map(t => `<button type="button" class="st-nv${t[0] === T[0] ? " on" : ""}" data-st="${t[0]}">${ST_IC[t[2]]}<span>${t[1]}</span></button>`).join("");
  $("stOut").innerHTML = s ? `<button class="st-outc" type="button" data-pf-ol="out">${OUT_SVG}<span><b>Sign out</b><small>Leave your account on this device</small></span>${ST_IC.chev}</button>` : "";
  const body = T[0] === "account" ? stAccountHtml() : T[0] === "privacy" ? stPrivacyHtml() : T[0] === "profiles" ? stProfilesHtml() : T[0] === "backup" ? stBackupHtml() : stProfileHtml();
  $("pfBody").innerHTML = `<div class="st-top"><h2 id="stTitle">${T[3]}</h2><p>${T[4]}</p></div>${body}`;
  $("stSave").innerHTML = ST_IC.check + "Save Changes";
  stDirty();
}
function stDirty() {
  try {
    if (!st.d) return;
    const p = profCur(), dirty = st.d.name.trim() !== String(p.name || "") || st.d.uid !== String(p.uid || "") || stTheme() !== st.th0 || bgVal() !== st.bg0;
    $("stSave").disabled = !dirty || !!st.err;
  } catch (e) { }
}
function stGo(t) {
  if (st.tab === t) return;
  st.tab = t; renderProfiles();
  popIn($("pfBody").children); $("pfBody").scrollTop = 0;
}
function stSave() {
  const P = profs(), p = profCur(P), d = st.d;
  const twin = d.uid && P.list.find(x => x.id !== p.id && x.uid === d.uid);
  if (twin) { st.err = "Profile " + profLabel(twin) + " already has this UID"; renderProfiles(); return; }
  const uidCh = (p.uid || "") !== d.uid;
  p.name = d.name.trim().slice(0, 24); p.uid = d.uid; profSave(P);
  st.th0 = stTheme(); if (bgVal() !== st.bg0) { st.bg0 = bgVal(); store.set("wuwa.bg", st.bg0); }
  renderProfBox(); renderHeader(); if (uidCh && DATA) setData(DATA);   // the pulls shown follow the UID
  closeProfiles(); undoBar("Settings saved", null);
}
function pfOlRedraw() { if (!$("pfModal").hidden) renderProfiles(); }
// confirm window for big, hard-to-undo actions: confirmBox({ title, text, ok, type }) -> Promise<true | false>
// type: a word you have to type before the button works (for the ones that can't be undone at all)
function confirmBox({ title, text, ok, type }) {
  const m = $("cfModal");
  $("cfHead").textContent = title; $("cfText").textContent = text; $("cfOk").textContent = ok;
  confirmBox.type = type ? String(type).toLowerCase() : "";
  $("cfType").hidden = !type; $("cfTypeIn").value = ""; $("cfOk").disabled = !!type;
  if (type) $("cfTypeL").innerHTML = `Type <b>${esc(type)}</b> to confirm`;
  m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  setTimeout(() => (type ? $("cfTypeIn") : m.querySelector('.cf-btns [data-cf="0"]')).focus(), 0);   // Cancel has focus, so Enter can't clear by accident
  return new Promise(res => { confirmBox.done = res; });
}
function confirmEnd(yes) {
  const m = $("cfModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  const res = confirmBox.done; confirmBox.done = null; if (res) res(yes);
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
$("cfTypeIn").addEventListener("input", e => { $("cfOk").disabled = e.target.value.trim().toLowerCase() !== confirmBox.type; });
$("cfTypeIn").addEventListener("keydown", e => { if (e.key === "Enter" && !$("cfOk").disabled) { e.preventDefault(); confirmEnd(true); } });
$("cfModal").addEventListener("click", e => {
  const b = e.target.closest("[data-cf]");
  if (b) confirmEnd(b.dataset.cf === "1"); else if (e.target === $("cfModal")) confirmEnd(false);
});
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("cfModal").hidden) { e.stopImmediatePropagation(); confirmEnd(false); } }, true);
// Coming next: what's announced (the official notice) and teased for one version
function openUpcoming(v) {
  const L = upcomingItems().filter(x => x.ver === v), big = L.filter(x => x.kind !== "tease" && x.res.length), tz = L.filter(x => x.kind === "tease");
  if (!big.length && !tz.length) return;
  const go = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M9 7h8v8"/></svg>';
  const more = id => id ? `<a class="g8-btn up-src" href="${esc(g8Url(id))}" target="_blank" rel="noopener"><img src="${G8_LOGO}" alt=""><span>More info</span>${go}</a>` : "";
  const st = verStart(v);
  $("upModal").querySelector(".up-box").classList.toggle("many", !big.length && tz.some(x => x.res.length > 3));
  $("upHead").innerHTML = `Version ${esc(v)}${qi(big.length ? UP_EXP : "Teased for this version: none of them are on an official banner notice yet, so what's shown here (and the order they come in) can still change. The list is checked again every time the tracker runs.")}`;
  // someone new: their poster over their splash art, with their weapon and the reruns beside them
  const panel = (x, n, k) => { const a = artsOf(n), i = upInfo(x, n), p = a.po || soonPic(n), w = x.wpn.find(y => upInfo(x, y).wpn === i.wpn) || x.wpn[k];
    return `<div class="ux" style="--ec:${EL_COLOR[i.el] || "var(--primary)"}">${artBack(n)}${a.sp ? `<img class="ux-bg" src="${esc(a.sp)}" alt="">` : ""}
      ${p ? `<${gvOk(n) ? `button type="button" ${gvAt(n)}` : "span"} class="ux-po"><img class="${a.po ? "" : "sq"}" src="${esc(p)}" alt=""></${gvOk(n) ? "button" : "span"}>` : ""}
      <div class="ux-b"><span class="cnx-top">${x.phase ? "Phase " + (x.phase > 1 ? "II" : "I") : "New 5" + STAR}</span><b class="ux-n">${esc(n)}</b><span class="up-tags">${upTags(i)}</span>
        <span class="cnx-d"><b>${esc(upDates(x))}</b><small>${x.start ? upIn(x.start) : ""}${x.exp && x.end ? (x.start ? DOT : "") + "expected" : ""}</small></span>
        ${w ? `<span class="cnx-w">${upWpnPic(x, w)}<span><small>New weapon</small>${esc(w)}</span></span>` : ""}${upRe(x)}${more(i.id)}</div></div>`; };
  const tile = (x, n) => { const a = artsOf(n), i = upInfo(x, n), p = a.po || soonPic(n);
    return `<div class="up-card"><${gvOk(n) ? `button type="button" ${gvAt(n)}` : "span"} class="up-po">${p ? `<img class="${a.po ? "" : "sq"}" src="${esc(p)}" alt="">` : ""}</${gvOk(n) ? "button" : "span"}><b class="up-name">${esc(n)}</b>
      ${i.el || i.wpn ? `<span class="up-tags">${upTags(i)}</span>` : `<span class="up-q">Details not out yet</span>`}${more(i.id)}</div>`; };
  $("upBody").innerHTML = `<p class="up-when">${st ? `Version starts <b>${esc(upDay(st))}</b>${srvToMs(st + " 00:00") > Date.now() ? DOT + upIn(st) : ""}` : "Release dates not out yet"}</p>
    ${big.length ? `<div class="ux-l">${big.map(x => x.res.map((n, k) => panel(x, n, k)).join("")).join("")}</div>` : ""}
    ${tz.map(x => `<div class="up-grid">${x.res.map(n => tile(x, n)).join("")}</div>`).join("")}`;
  const m = $("upModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  popIn(m.querySelectorAll(".up-card, .ux"));
}
// ---- the art viewer: a poster or splash art, as large as the window allows. Left and right go through everyone
const gv = { n: "", k: "po", from: null };
const gvOk = n => { const a = artsOf(n); return !!(a.po || a.sp); };
const gvAt = (n, k) => `data-gv="${esc(n)}"${k ? ` data-gvk="${k}"` : ""} aria-label="See ${esc(n)}'s art large"`;
const GV_IC = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7"/></svg>';
const gvBtn = n => `<button type="button" class="gv-b" ${gvAt(n, "sp")} data-tip="See their art large">${GV_IC}</button>`;
const gvList = () => arr(DATA && DATA.arts).filter(a => a && (a.po || a.sp));
function gvShow(dir) {
  const a = artsOf(gv.n), k = a[gv.k] ? gv.k : a.po ? "po" : "sp", st = $("gvStage"), disp = nameListFix(a.name);
  $("gvName").textContent = disp;
  $("gvSw").innerHTML = a.po && a.sp ? segSw("gvSeg", [["po", "Poster"], ["sp", "Splash art"]], k, "data-gvs") : ""; segGo($("gvSw"));
  const im = new Image(); im.alt = disp; im.className = "gv-im " + k + (REDUCED || dir === undefined ? "" : dir > 0 ? " gv-r" : dir < 0 ? " gv-l" : " gv-i"); im.draggable = false; im.src = a[k];
  st.replaceChildren(im);
  // the ones either side, so the arrows don't wait
  const L = gvList(), i = L.findIndex(x => x.name === a.name);
  [1, -1].forEach(d => { const b = L[(i + d + L.length) % L.length]; if (b) new Image().src = b[gv.k] || b.po || b.sp; });
}
const nameListFix = n => { const g = Object.keys(KITS).find(x => nameKey(x) === nameKey(n)); return g || n; };
function gvOpen(n, k, from) {
  if (!gvOk(n)) return;
  gv.n = n; gv.k = k || "po"; gv.from = from || null;
  const m = $("gvModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  gvShow(0); $("gvX").focus({ preventScroll: true });
}
function gvGo(d) { const L = gvList(), i = L.findIndex(x => nameKey(x.name) === nameKey(gv.n)); gv.n = L[(i + d + L.length) % L.length].name; gvShow(d); }
function gvClose() {
  const m = $("gvModal"); if (m.hidden || m.classList.contains("closing")) return;
  if (!document.querySelector(".modal:not([hidden]):not(#gvModal)")) document.body.classList.remove("noscroll");
  if (gv.from && gv.from.isConnected) gv.from.focus({ preventScroll: true });
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
document.addEventListener("click", e => { const g = e.target.closest("[data-gv]"); if (g) { e.preventDefault(); gvOpen(g.dataset.gv, g.dataset.gvk, g); } });
$("gvModal").addEventListener("click", e => {
  const s = e.target.closest("[data-gvs]"), g = e.target.closest("[data-gvd]");
  if (s) { if (gv.k !== s.dataset.gvs) { gv.k = s.dataset.gvs; gvShow(0); } }
  else if (g) gvGo(+g.dataset.gvd);
  else if (!e.target.closest(".gv-im, .gv-top")) gvClose();
  else if (e.target.closest("[data-close]")) gvClose();
});
document.addEventListener("keydown", e => {
  if ($("gvModal").hidden) return;
  if (e.key === "Escape") { e.stopImmediatePropagation(); gvClose(); }
  else if (e.key === "ArrowLeft" || e.key === "ArrowRight") { e.preventDefault(); e.stopImmediatePropagation(); gvGo(e.key === "ArrowRight" ? 1 : -1); }
  else if (e.key === "Tab") {   // keep the focus inside
    const f = [...$("gvModal").querySelectorAll("button")].filter(x => x.offsetParent), i = f.indexOf(document.activeElement);
    e.preventDefault(); e.stopImmediatePropagation(); if (f.length) f[(i + (e.shiftKey ? -1 : 1) + f.length) % f.length].focus();
  }
}, true);
function closeUpcoming() {
  const m = $("upModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
document.addEventListener("click", e => { const u = e.target.closest("[data-up]"); if (u) openUpcoming(u.dataset.up); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("upModal").hidden) closeUpcoming(); });
// the echo cards act as buttons from the keyboard too
document.addEventListener("keydown", e => { const c = (e.key === "Enter" || e.key === " ") && e.target.closest && e.target.closest("[data-eedit]"); if (c) { e.preventDefault(); c.click(); } });
$("upModal").addEventListener("click", e => { if (e.target === $("upModal") || e.target.closest("[data-close]")) closeUpcoming(); });
// ---------- Friends: sign in with Google to compare builds with friends. Accounts, friend links and shared builds live in
// an online database (Supabase); its rules let only accepted friends read your builds. The key below is the public one:
// those rules decide what it can do. Each profile on this PC signs in on its own. The sign-in stays in this browser only
// (wuwa._ol.<profile>): it's never in saved.js or a backup.
// Signing in: the page opened from a file can't receive Google's answer, so it makes a random pair id and a secret, and
// opens the sign-in with the secret's hash. After Google, the website stores a one-time code under the pair id; the page
// picks it up and swaps it for a login with the secret, which never leaves this page.
const OL = { url: "https://dgdgwxmttlajyrsvmjsb.supabase.co", key: "sb_publishable_GETE3qWi5joNsnw0bJUaBg_Pm82fJhe",
             site: "https://wuwa-companion-web.vercel.app" };
// s: the login { at, rt, exp, id, name }; me: your profile (null = not made yet, undefined = not checked); fr: friend lists
const ol = { s: null, me: undefined, fr: null, wait: null, busy: false, msg: "", bad: false, view: "", form: null };
const olK = (k, id) => "wuwa._" + k + "." + (id || profs().cur);
const olGet = k => { try { return JSON.parse(store.get(olK(k)) || "null"); } catch (e) { return null; } };
const olPut = (k, v) => { try { if (v == null) localStorage.removeItem(olK(k)); else localStorage.setItem(olK(k), JSON.stringify(v)); } catch (e) { } };
function olForget(id) { ["ol", "olme", "olfr", "olw", "olsync", "olfb", "olcards"].forEach(k => { try { localStorage.removeItem(olK(k, id)); } catch (e) { } }); }
function olMeNow() { try { return ol.s && ol.me ? ol.me : null; } catch (e) { return null; } }
const olBadge = p => { const src = p.avatar && (ICONS[p.avatar] || resPic(p.avatar));
  return `<span class="prof-av">${src ? `<img src="${esc(src)}" alt="">` : esc(olName(p).slice(0, 1).toUpperCase())}</span>`; };
function olNew() { try { return ol.s && ol.fr ? ol.fr.inc.length : 0; } catch (e) { return 0; } }   // a function: the profile menu asks before this part has run
const b64u = a => btoa(String.fromCharCode.apply(null, new Uint8Array(a))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const rndHex = n => Array.from(crypto.getRandomValues(new Uint8Array(n)), b => b.toString(16).padStart(2, "0")).join("");
const olOutErr = () => Object.assign(new Error("signed out"), { out: true });
const OL_U = /^[a-z0-9_]{3,20}$/;

// one call to the database or the sign-in service; auth: send the login (refreshed first when it's about to run out)
async function olFetch(path, opt = {}, auth = true) {
  const h = { apikey: OL.key };
  if (opt.body !== undefined) h["Content-Type"] = "application/json";
  if (opt.prefer) h.Prefer = opt.prefer;
  if (auth) h.Authorization = "Bearer " + await olToken();
  let r;
  try { r = await fetch(OL.url + path, { method: opt.method || (opt.body !== undefined ? "POST" : "GET"), headers: h, cache: "no-store",
                                        body: opt.body !== undefined ? JSON.stringify(opt.body) : undefined }); }
  catch (e) { throw Object.assign(new Error("Couldn't reach the server. Check your internet connection."), { net: true }); }
  const t = await r.text(); let j = null; try { j = t ? JSON.parse(t) : null; } catch (e) { }
  if (!r.ok) throw Object.assign(new Error((j && (j.message || j.msg || j.error_description)) || "The server said " + r.status), { status: r.status, code: j && (j.code || j.error_code) });
  return j;
}
function olSetSession(j) {
  const u = j.user || {}, md = u.user_metadata || {};
  ol.s = { at: j.access_token, rt: j.refresh_token, exp: Date.now() + (+j.expires_in || 3600) * 1000,
           id: u.id || (ol.s && ol.s.id), name: md.full_name || md.name || (ol.s && ol.s.name) || "" };
  olPut("ol", ol.s);
}
async function olToken() {
  if (!ol.s) throw olOutErr();
  const x = olGet("ol"); if (x && x.rt && x.exp > ol.s.exp) ol.s = x;   // another tab refreshed it already
  if (ol.s.exp - Date.now() > 60e3) return ol.s.at;
  if (!olToken.p) olToken.p = (async () => {
    let r = null, j = null;
    try { r = await fetch(OL.url + "/auth/v1/token?grant_type=refresh_token", { method: "POST", cache: "no-store",
            headers: { apikey: OL.key, "Content-Type": "application/json" }, body: JSON.stringify({ refresh_token: ol.s.rt }) }); j = await r.json(); }
    catch (e) { if (!r) throw Object.assign(new Error("Couldn't reach the server. Check your internet connection."), { net: true }); }
    if (r.ok && j && j.access_token) { olSetSession(j); return; }
    if (r.status >= 400 && r.status < 500) { olDrop("You were signed out. Sign in again to see your friends.", true); throw olOutErr(); }
    throw new Error("The server said " + r.status);
  })().finally(() => { olToken.p = null; });
  await olToken.p;
  return ol.s.at;
}
// forget the login on this PC (your online data stays)
function olDrop(msg, bad) {
  ol.s = null; ol.me = undefined; ol.fr = null; ol.view = ""; ol.form = null;
  ["ol", "olme", "olfr", "olsync", "olfb"].forEach(k => olPut(k, null));
  olFb.rows = []; olFb.at = 0; olFb.ver++;
  olSay(msg || "", bad); renderOl(); renderProfBox(); olShareBtn(); olLbRedraw(); pfOlRedraw();
}
const olSay = (msg, bad) => { ol.msg = msg; ol.bad = !!bad; };
// sign out (from the Friends window or the profile menu): your online profile and friends stay for next time
async function olSignOut() {
  try { await olFetch("/auth/v1/logout?scope=local", { body: {} }); } catch (e) { }
  olDrop("Signed out. Your online profile and friends are still there when you sign in again.");
  if ($("olModal").hidden) undoBar("Signed out", null);
}

// ---- signing in
async function olSignIn() {
  const pair = rndHex(16), ver = b64u(crypto.getRandomValues(new Uint8Array(32)));
  let ch = ver, how = "plain";
  try { ch = b64u(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(ver))); how = "s256"; } catch (e) { }
  const url = OL.url + "/auth/v1/authorize?provider=google&redirect_to=" + encodeURIComponent(OL.site + "/signed-in?pair=" + pair)
    + "&code_challenge=" + encodeURIComponent(ch) + "&code_challenge_method=" + how;
  ol.wait = { pair, ver, url, t: Date.now() }; olPut("olw", ol.wait);
  olSay(""); renderOl();
  window.open(url, "_blank");
  olPoll();
}
function olCancel() { clearTimeout(olPoll.t); ol.wait = null; olPut("olw", null); olSay(""); renderOl(); }
function olPoll() {
  clearTimeout(olPoll.t);
  const w = ol.wait; if (!w) return;
  if (Date.now() - w.t > 10 * 60e3) { olCancel(); olSay("Sign-in took too long. Try again.", true); renderOl(); return; }
  olFetch("/rest/v1/rpc/take_login_code", { body: { p_pair: w.pair } }, false).then(async code => {
    if (ol.wait !== w) return;
    if (!code) { olPoll.t = setTimeout(olPoll, document.hidden ? 4000 : 2000); return; }
    ol.wait = null; olPut("olw", null);
    try { olSetSession(await olFetch("/auth/v1/token?grant_type=pkce", { body: { auth_code: code, code_verifier: w.ver } }, false)); }
    catch (e) { olSay("Sign-in didn't finish. Try again.", true); renderOl(); return; }
    olSay(""); ol.me = undefined; renderOl();
    await olRefresh();
    if ($("olModal").hidden) undoBar(ol.me ? "Signed in as @" + ol.me.username : "Signed in: pick a username in Friends", null);
  }).catch(() => { if (ol.wait === w) olPoll.t = setTimeout(olPoll, 5000); });
}

// ---- your profile and friends
async function olLoadMe() {
  const r = await olFetch("/rest/v1/profiles?select=id,username,display_name,avatar&id=eq." + encodeURIComponent(ol.s.id));
  ol.me = r && r[0] || null; olPut("olme", ol.me);
}
async function olLoadFriends() {
  const L = await olFetch("/rest/v1/friendships?select=requester,addressee,status,created_at,accepted_at") || [];
  const me = ol.s.id, ids = [...new Set(L.flatMap(f => [f.requester, f.addressee]).filter(x => x !== me))];
  const P = ids.length ? await olFetch("/rest/v1/profiles?select=id,username,display_name,avatar&id=in.(" + ids.map(encodeURIComponent).join(",") + ")") || [] : [];
  const pm = new Map(P.map(p => [p.id, p])), who = id => pm.get(id) || { id, username: "", display_name: "Someone" };
  const by = (a, b) => String(a.display_name).localeCompare(String(b.display_name));
  ol.fr = { friends: L.filter(f => f.status === "accepted").map(f => Object.assign({}, who(f.requester === me ? f.addressee : f.requester), { since: f.accepted_at || f.created_at })).sort(by),
            inc: L.filter(f => f.status === "pending" && f.addressee === me).map(f => who(f.requester)).sort(by),
            out: L.filter(f => f.status === "pending" && f.requester === me).map(f => who(f.addressee)).sort(by) };
  olPut("olfr", ol.fr);
  await olLoadCards();
  olFb.at = 0;   // someone added or removed: fetch their builds again when a leaderboard shows
}
// fetch your profile and friends again; quiet: no message if it fails (offline: the copy from last time stays)
async function olRefresh(quiet) {
  if (!ol.s) return;
  try { await olLoadMe(); if (ol.me) await olLoadFriends(); }
  catch (e) { if (!e.out && !quiet) olSay(e.message, true); }
  renderOl(); renderProfBox(); olShareBtn();
  if (ol.me) { olQueue(2500); olFb.at = 0; olLbRedraw(); }   // your builds up, friends' builds fresh
  pfOlRedraw();
}
// run a change, then show what happened; busy greys the window's buttons meanwhile
async function olDo(fn) {
  if (ol.busy) return;
  ol.busy = true; $("olBody").classList.add("busy");
  try { await fn(); } catch (e) { if (!e.out) olSay(e.message, true); }
  ol.busy = false; $("olBody").classList.remove("busy");
  renderOl(); renderProfBox();
}
const olName = p => p.display_name || p.username || "Someone";
const olAv = p => avatar(p && p.avatar && ICONS[p.avatar] ? p.avatar : olName(p || {}), "", { nohc: true, title: olName(p || {}) });
const olAt = p => p.username ? "@" + p.username : "";
function olSuggest() {
  const n = String((ol.s && ol.s.name) || "").split(/\s+/)[0];
  const u = n.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9_]+/g, "").slice(0, 20);
  return { u: u.length >= 3 ? u : "", d: n.slice(0, 30), a: "" };
}
function olFormCheck() {
  const f = ol.form, bad = f.u && !OL_U.test(f.u) ? (f.u.length < 3 ? "At least 3 characters" : "Only a-z, 0-9 and _") : f.taken === f.u && f.u ? "Someone already has this username" : "";
  return { bad, ok: !bad && OL_U.test(f.u) && f.d.trim().length > 0 };
}
async function olSaveProfile() {
  const f = ol.form, chk = olFormCheck(); if (!chk.ok) return;
  const row = { username: f.u, display_name: f.d.trim().slice(0, 30), avatar: f.a || null };
  try {
    if (ol.me) await olFetch("/rest/v1/profiles?id=eq." + encodeURIComponent(ol.s.id), { method: "PATCH", body: row, prefer: "return=minimal" });
    else await olFetch("/rest/v1/profiles", { body: Object.assign({ id: ol.s.id }, row), prefer: "return=minimal" });
  } catch (e) {
    if (e.code === "23505" || e.status === 409) { f.taken = f.u; return; }
    throw e;
  }
  const first = !ol.me;
  ol.me = Object.assign({ id: ol.s.id }, row); olPut("olme", ol.me); ol.view = ""; ol.form = null;
  olSay(first ? "You're all set. Friends add you with @" + row.username + "." : "Saved.");
  if (first) { await olLoadFriends().catch(() => { }); olQueue(500); olShareBtn(); }
}
const OL_SEND = { sent: "Request sent to @%. You'll be friends once they accept.", accepted: "You're now friends with @%: they had asked you too.",
  already_sent: "You already asked @%. Waiting for them to accept.", already_friends: "You're already friends with @%.",
  not_found: "No one has the username @%. Check the spelling.", self: "That's you!", no_profile: "Make your profile first.",
  too_many: "You have too many requests waiting. Cancel some first." };
async function olAdd() {
  const inp = $("olBody").querySelector('[data-olf="add"]'), u = String(inp ? inp.value : "").trim().replace(/^@/, "").toLowerCase();
  if (!u) return;
  if (!OL_U.test(u)) { olSay("Usernames are 3 to 20 characters: a-z, 0-9 and _.", true); return; }
  const r = await olFetch("/rest/v1/rpc/send_friend_request", { body: { p_username: u } });
  olSay((OL_SEND[r] || "Done.").replace("%", u), !/^(sent|accepted)$/.test(r));
  if (/^(sent|accepted)$/.test(r)) { ol.addVal = ""; await olLoadFriends(); } else ol.addVal = u;
}

// ---- the window
const OL_HELP = "Sign in with Google to compare builds with friends: theirs show up next to yours in Best Builds and Best Echoes.\n\nWhat's shared: your builds (echoes, stats and weapon), only with friends you've accepted. Your UID, pulls, Collection, plans and settings stay on this PC.\n\nFriends add you by your username. Your Google email is never shown to anyone.\n\nEach profile on this PC signs in on its own.";
const OL_G = '<svg viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/></svg>';
const OL_PPL = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.6-3.2 2.9-5 5.5-5s4.9 1.8 5.5 5"/><circle cx="17" cy="9" r="2.6"/><path d="M15.8 14.6c2.4-.3 4.3 1.2 4.8 4.4"/></svg>';
function olFormHtml() {
  const f = ol.form, chk = olFormCheck(), own = [...ownedRes().values()].map(x => x.name).filter(n => ICONS[n] || resPic(n)).sort((a, b) => a.localeCompare(b));
  if (f.a && !own.includes(f.a)) own.unshift(f.a);
  return `<div class="ol-form">
    <div class="field"><span class="hq">Username${qi("Friends add you with it. 3 to 20 characters: a-z, 0-9 and _. You can change it later.")}</span>
      <input class="inp" type="text" data-olf="u" value="${esc(f.u)}" maxlength="20" placeholder="e.g. rover_main" autocomplete="off" spellcheck="false">
      <small class="bad" id="olUBad"${chk.bad ? "" : " hidden"}>${esc(chk.bad)}</small></div>
    <div class="field"><span class="hq">Display name${qi("Shown to your friends next to your builds.")}</span>
      <input class="inp" type="text" data-olf="d" value="${esc(f.d)}" maxlength="30" placeholder="Your name" autocomplete="off"></div>
    <div class="field"><span>Avatar</span>${csel('data-olf="a" aria-label="Avatar"', [["", "None: your initials"], ...own.map(n => [n, n])], f.a, { search: true, icon: v => v ? ICONS[v] || resPic(v) : "" })}</div>
    <div class="ol-form-b">${ol.me ? `<button class="btn-sm" type="button" data-ol="edit-x">Cancel</button>` : ""}<button class="btn-pri" type="button" data-ol="save"${chk.ok ? "" : " disabled"}>${ol.me ? "Save" : "Create profile"}</button></div>
  </div>`;
}
const frI = d => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const FR_IC = {
  ppl: '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><circle cx="8.5" cy="7.5" r="3.6"/><circle cx="17" cy="8.5" r="2.9"/><path d="M1.8 19.2c0-3.9 3-6.3 6.7-6.3s6.7 2.4 6.7 6.3c0 .7-.5 1.1-1.1 1.1H2.9c-.6 0-1.1-.4-1.1-1.1Z"/><path d="M16.2 20.3c.2-.3.3-.7.3-1.1 0-2.2-.8-4-2.2-5.2.8-.4 1.7-.6 2.7-.6 3 0 5.2 1.9 5.2 5 0 1.1-.6 1.9-1.6 1.9Z"/></svg>',
  search: frI('<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>'),
  add: frI('<circle cx="9" cy="8" r="3.5"/><path d="M3 20c.6-3.5 3-5.5 6-5.5s5.4 2 6 5.5"/><path d="M19 8v6M16 11h6"/>'),
  info: frI('<circle cx="12" cy="12" r="9"/><path d="M12 11v5"/><path d="M12 7.5h.01"/>'),
  copy: frI('<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4.5A1.5 1.5 0 0 1 3 13.5v-9A1.5 1.5 0 0 1 4.5 3h9A1.5 1.5 0 0 1 15 4.5V5"/>'),
  clock: frI('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
  trophy: frI('<path d="M8 21h8M12 17v4"/><path d="M7 4h10v5a5 5 0 0 1-10 0Z"/><path d="M7 6H4.5v1.5A3.5 3.5 0 0 0 8 11M17 6h2.5v1.5A3.5 3.5 0 0 1 16 11"/>'),
  more: '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><circle cx="5.5" cy="12" r="1.9"/><circle cx="12" cy="12" r="1.9"/><circle cx="18.5" cy="12" r="1.9"/></svg>',
  rm: frI('<circle cx="9" cy="8" r="3.5"/><path d="M3 20c.6-3.5 3-5.5 6-5.5s5.4 2 6 5.5"/><path d="M16 11h6"/>'),
  ok: frI('<path d="m5 12.5 4.5 4.5L19 7.5"/>')
};
function olRow(p, act) {
  return `<div class="ol-row" data-id="${esc(p.id)}">${olAv(p)}<div class="ol-who"><b>${esc(olName(p))}</b><small>${esc(olAt(p))}</small></div><div class="ol-act">${act}</div></div>`;
}
function renderOl() {
  const box = $("olBody"); if (!box || $("olModal").hidden) return;
  $("olHead").innerHTML = ol.s && ol.me && ol.view === "edit" ? "Online profile" : "Friends" + qi(OL_HELP);
  const msg = ol.msg ? `<div class="ol-msg${ol.bad ? " bad" : ""}" role="status">${esc(ol.msg)}</div>` : "";
  let h;
  if (ol.wait) h = `<div class="ol-wait"><span class="spin"></span><b>Finish signing in on the Google tab</b>
      <div class="ol-wait-b"><a class="lnk" href="${esc(ol.wait.url)}" target="_blank" rel="noopener">Open it again</a><button class="lnk" type="button" data-ol="cancel">Cancel</button></div></div>`;
  else if (!ol.s) h = `<div class="ol-in"><div class="ol-art">${OL_PPL}</div><b class="ol-t">Compare builds with friends</b>
      <button class="ol-g" type="button" data-ol="in">${OL_G}Sign in with Google</button></div>${msg}`;
  else if (ol.me === undefined) h = `<div class="ol-wait"><span class="spin"></span><b>Loading your profile</b></div>${msg}`;
  else if (!ol.me || ol.view === "edit") {
    if (!ol.form) ol.form = ol.me ? { u: ol.me.username, d: ol.me.display_name, a: ol.me.avatar || "" } : olSuggest();
    h = (ol.me ? "" : `<div class="ol-h">Pick how friends see you</div>`) + olFormHtml() + msg
      + (ol.me ? "" : `<div class="ol-foot"><button class="lnk" type="button" data-ol="out">Sign out</button></div>`);
  } else {
    const F = ol.fr || { friends: [], inc: [], out: [] }, me = ol.me, nReq = F.inc.length + F.out.length;
    const tab = ol.ftab || (F.inc.length ? "requests" : "friends");
    const cnt = {}; olFb.rows.forEach(r => { if (r && r.owner) cnt[r.owner] = (cnt[r.owner] || 0) + 1; });
    const ncOf = p => { const c = ol.cards && ol.cards[p.id], n = c && pcNc(c.namecard); return n ? ` nc" style="--nc:url('${esc(n[2])}')` : ""; };
    const row = (p, stat, act, card) => `<div class="ol-row fr-row${card ? ncOf(p) : ""}" data-id="${esc(p.id)}">${card ? `<button type="button" class="fr-pc" data-pcid="${esc(p.id)}" data-tip="See ${esc(olName(p))}'s card">` : ""}${olAv(p)}<div class="ol-who"><b>${esc(olName(p))}</b><small>${esc(olAt(p))}</small></div>${card ? "</button>" : ""}
      <div class="fr-st">${stat}</div><div class="ol-act">${act}</div></div>`;
    const dot = (on, t) => `<span class="fr-dot${on ? " on" : ""}"><i></i>${t}</span>`;
    const builds = p => cnt[p.id] ? dot(true, `${cnt[p.id]} build${cnt[p.id] === 1 ? "" : "s"} shared`) : olFb.at ? dot(false, "No builds shared yet") : olFb.busy ? `<span class="fr-dot ld"><i></i>Checking builds\u2026</span>` : "";
    const list = tab === "requests"
      ? (nReq ? F.inc.map(p => row(p, dot(true, "Wants to be friends"), `<button class="fr-ib go" type="button" data-ol="yes">${FR_IC.ok}<span>Accept</span></button><button class="fr-ib" type="button" data-ol="no">Decline</button>`)).join("")
          + F.out.map(p => row(p, dot(false, "Waiting for them"), `<button class="fr-ib" type="button" data-ol="rm">Cancel</button>`)).join("")
        : `<div class="fr-empty">No requests right now.</div>`)
      : (F.friends.length ? F.friends.map(p => row(p, builds(p), `<button class="fr-ib sq" type="button" data-ol="lb" aria-label="See on the Leaderboard" data-tip="See on the Leaderboard">${FR_IC.trophy}</button>
          <span class="fr-mw"><button class="fr-ib sq" type="button" data-ol="menu" aria-label="More">${FR_IC.more}</button>
          <span class="fr-menu"><button type="button" data-ol="rm">${FR_IC.rm}Remove friend</button></span></span>`, true)).join("")
        : `<div class="fr-empty">No friends yet. Ask for their username and add them above.</div>`);
    h = `<div class="fr-card fr-addc"><button class="modal-x fr-x" type="button" data-close aria-label="Close">&times;</button>
        <div class="fr-hd"><span class="fr-hi">${FR_IC.ppl}</span><div><b>Add Friends</b><small>Search for users by their username</small></div></div>
        <div class="fr-add"><span class="fr-inp">${FR_IC.search}<input class="inp" type="text" data-olf="add" value="${esc(ol.addVal || "")}" placeholder="Enter username..." maxlength="21" autocomplete="off" spellcheck="false" aria-label="Friend's username"></span>
          <button class="btn-pri fr-send" type="button" data-ol="add">${FR_IC.add}Send Request</button></div>${msg}
        <div class="fr-or"><span>or</span></div>
        <div class="fr-info">${FR_IC.info}<span>Friends can add you too: your username is <b>${esc(olAt(me))}</b></span><button class="fr-copy" type="button" data-ol="copyme">${FR_IC.copy}Copy</button><button class="fr-copy" type="button" data-pcid="${esc(me.id)}">${FR_IC.ppl}Your card</button></div></div>
      <div class="fr-card"><div class="fr-top"><div class="fr-hd"><span class="fr-hi">${FR_IC.ppl}</span><div><b class="hq">Friends${qi(OL_HELP)}</b><small>Your friends and friend requests</small></div></div>
        <div class="fr-tabs"><button type="button" class="fr-tab${tab === "friends" ? " on" : ""}" data-ol="tab" data-t="friends">${FR_IC.ppl}Friends<em>${F.friends.length}</em></button>
          <button type="button" class="fr-tab${tab === "requests" ? " on" : ""}" data-ol="tab" data-t="requests">${FR_IC.clock}Requests<em${F.inc.length ? ' class="new"' : ""}>${nReq}</em></button></div></div>
        <div class="fr-list">${list}</div></div>`;
  }
  // a new screen fades in as a whole; on the same screen only rows that weren't there before do
  const view = ol.wait ? "wait" : !ol.s ? "in" : ol.me === undefined ? "load" : !ol.me || ol.view === "edit" ? "form" : "main";
  const rk = r => r.dataset.id + r.querySelector(".ol-act").textContent, had = new Set([...box.querySelectorAll(".ol-row")].map(rk));
  box.innerHTML = h; box.dataset.v = view; $("olModal").querySelector(".modal-box").classList.toggle("fr-box", view === "main");
  if (view !== renderOl.view) popIn(box.children);
  else popIn([...box.querySelectorAll(".ol-row")].filter(r => !had.has(rk(r))));
  renderOl.view = view;
}
function openOl() {
  const m = $("olModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  olSay(""); ol.view = ""; ol.form = null; ol.from = ""; ol.ftab = "";
  olFbWant("all");   // shared-build counts on the friends list
  renderOl.view = ""; renderOl();
  if (ol.s) olRefresh(true);
}
function closeOl() {
  const m = $("olModal");
  if (m.hidden || m.classList.contains("closing")) return;
  ol.from = ""; pfOlRedraw();
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("olModal").hidden && $("cfModal").hidden && !document.querySelector("#olModal .dd.open")) closeOl(); });
// the friend menu opens upward when the card it is in would cut it off below (the last friend in the list)
function frMenuFit(w) {
  w.classList.remove("up");
  const m = w.querySelector(".fr-menu"); let box = w.parentElement;
  while (box && box !== document.body && getComputedStyle(box).overflowY === "visible" && getComputedStyle(box).overflowX === "visible") box = box.parentElement;
  const lim = Math.min(innerHeight, box ? box.getBoundingClientRect().bottom : innerHeight) - 8;
  if (w.getBoundingClientRect().bottom + 5 + m.offsetHeight > lim) w.classList.add("up");
}
$("olModal").addEventListener("click", e => {
  if (e.target === $("olModal") || e.target.closest("[data-close]")) { closeOl(); return; }
  const b = e.target.closest("[data-ol]");
  if (!b || b.dataset.ol !== "menu") $("olBody").querySelectorAll(".fr-mw.open").forEach(x => x.classList.remove("open"));
  if (!b || ol.busy) return;
  const a = b.dataset.ol, row = b.closest(".ol-row"), id = row && row.dataset.id;
  if (a === "menu") { const w = b.closest(".fr-mw"), was = w.classList.contains("open"); $("olBody").querySelectorAll(".fr-mw.open").forEach(x => x.classList.remove("open")); if (!was) frMenuFit(w); w.classList.toggle("open", !was); return; }
  if (a === "tab") { if ((ol.ftab || "") !== b.dataset.t) { ol.ftab = b.dataset.t; renderOl(); popIn($("olBody").querySelectorAll(".fr-row, .fr-empty")); } return; }
  if (a === "lb") { lb.w = "friends"; store.set("wuwa.lbWho", "friends"); closeOl(); location.hash = "#leaderboard"; return; }
  if (a === "copyme") { const u = ol.me && ol.me.username; if (u && navigator.clipboard) navigator.clipboard.writeText("@" + u).then(() => { b.lastChild.textContent = "Copied"; setTimeout(() => { if (b.isConnected) b.lastChild.textContent = "Copy"; }, 1500); }, () => { }); return; }
  olSay("");
  if (a === "in") olSignIn();
  else if (a === "cancel") olCancel();
  else if (a === "save") olDo(async () => { await olSaveProfile(); if (ol.from === "pf" && !ol.form) closeOl(); });   // opened from Settings: back there
  else if (a === "edit") { ol.view = "edit"; ol.form = null; renderOl(); }
  else if (a === "edit-x") { ol.view = ""; ol.form = null; if (ol.from === "pf") closeOl(); else renderOl(); }
  else if (a === "add") olDo(olAdd);
  else if (a === "yes" || a === "no") olDo(async () => {
    const r = await olFetch("/rest/v1/rpc/answer_friend_request", { body: { p_from: id, p_accept: a === "yes" } });
    if (r === "too_many") olSay("You have too many friends to add more.", true);
    await olLoadFriends();
  });
  else if (a === "rm") { if (armed(b, b.textContent === "Cancel" ? "Sure?" : "Click again to remove")) olDo(async () => { await olFetch("/rest/v1/rpc/remove_friend", { body: { p_other: id } }); await olLoadFriends(); }); }
  else if (a === "out") olDo(olSignOut);
  else if (a === "del") olDelete();
});
function olDelete() {
  olDo(async () => {
    const yes = await confirmBox({ title: "Delete your online data?", ok: "Delete", type: "delete",
      text: "Your online profile, your friend links and the builds you've shared are deleted for good, and your friends stop seeing them. Everything on this PC stays, and you can sign in again later to start fresh." });
    if (!yes) return;
    await olFetch("/rest/v1/rpc/delete_my_account", { body: {} });
    olDrop("Your online data is deleted.");
    if ($("olModal").hidden) undoBar("Your online data is deleted", null);
  });
}
$("olModal").addEventListener("input", e => {
  const t = e.target.closest("[data-olf]"); if (!t || !ol.form) return;
  const k = t.dataset.olf;
  if (k === "u") { const v = t.value.toLowerCase().replace(/[^a-z0-9_]/g, ""); if (v !== t.value) t.value = v; ol.form.u = v; }
  else if (k === "d") ol.form.d = t.value;
  else return;
  const chk = olFormCheck(), bad = $("olUBad");
  bad.textContent = chk.bad; bad.hidden = !chk.bad;
  $("olBody").querySelector('[data-ol="save"]').disabled = !chk.ok;
});
$("olModal").addEventListener("change", e => { const t = e.target.closest('.cs[data-olf="a"]'); if (t && ol.form) ol.form.a = t.dataset.v; });
$("olModal").addEventListener("keydown", e => {
  if (e.key !== "Enter") return;
  const t = e.target.closest("[data-olf]"); if (!t) return;
  if (t.dataset.olf === "add") { e.preventDefault(); olDo(olAdd); }
  else if (t.dataset.olf === "u" || t.dataset.olf === "d") { e.preventDefault(); const s = $("olBody").querySelector('[data-ol="save"]'); if (s && !s.disabled) s.click(); }
});
// on open: the login and lists from last time, then fresh ones; a sign-in that was waiting (page reloaded) carries on
(function olInit() {
  ol.s = olGet("ol"); ol.me = ol.s ? olGet("olme") || undefined : undefined; ol.fr = ol.s ? olGet("olfr") : null;
  const w = olGet("olw");
  if (!ol.s && w && w.pair && Date.now() - w.t < 10 * 60e3) { ol.wait = w; olPoll(); } else olPut("olw", null);
  if (ol.s) { olRefresh(true); setInterval(() => { if (!document.hidden) olRefresh(true); }, 5 * 60e3); }
})();
// ---- sharing builds: every build with echo substats goes up a few seconds after it changes, unless it's set to Not shared
// (wuwa.olHide). What goes up: the build as saved, plus who wears it as this PC sees them (element, sequence, weapon rank),
// so a friend's app grades it the same way. wuwa._olsync remembers what's up there, so only changes are sent.
const olSync = { t: 0, busy: false, again: false };
const olHash = t => { let h = 5381; for (let i = 0; i < t.length; i++) h = (h * 33 + t.charCodeAt(i)) | 0; return (h >>> 0).toString(36) + t.length.toString(36); };
function olHidden() { try { return new Set(JSON.parse(store.get("wuwa.olHide") || "[]")); } catch (e) { return new Set(); } }
const olHasSubs = b => b && Array.isArray(b.echoes) && b.echoes.some(q => (q.subs || []).some(x => x.k && parseFloat(x.v) > 0));
function olQueue(ms) { try { if (!ol.s || !ol.me) return; clearTimeout(olSync.t); olSync.t = setTimeout(olPush, ms == null ? 4000 : ms); } catch (e) { } }
async function olPush() {
  if (!ol.s || !ol.me) return;
  if (olSync.busy) { olSync.again = true; return; }
  olSync.busy = true;
  try {
    const hide = olHidden(), want = {};
    Object.keys(BUILDS).forEach(k => {
      const b = BUILDS[k]; if (hide.has(k) || !olHasSubs(b)) return;
      let I; try { I = buildInfoFor(k, b); } catch (e) { return; }
      want[k] = JSON.stringify({ b: Object.assign({}, b, { locked: undefined }), I: { name: I.name, el: I.el, seq: I.seq, wr: I.wr, q: I.q, wq: I.wq, lv: I.lv, wlv: I.wlv } });
    });
    let done = olGet("olsync");
    if (!done || done.id !== ol.s.id || !done.h) {   // first time on this PC: ask what's up there already
      const L = await olFetch("/rest/v1/shared_builds?select=char_key&owner=eq." + encodeURIComponent(ol.s.id)) || [];
      done = { id: ol.s.id, h: {} }; L.forEach(r => { done.h[r.char_key] = "?"; });
    }
    const up = Object.keys(want).filter(k => done.h[k] !== olHash(want[k])), gone = Object.keys(done.h).filter(k => !want[k]);
    const ver = (DATA && DATA.app && DATA.app.version) || null;
    if (up.length) await olFetch("/rest/v1/shared_builds?on_conflict=owner,char_key", { prefer: "resolution=merge-duplicates,return=minimal",
      body: up.map(k => ({ owner: ol.s.id, char_key: k, data: JSON.parse(want[k]), app_version: ver })) });
    if (gone.length) await olFetch("/rest/v1/shared_builds?owner=eq." + encodeURIComponent(ol.s.id) + "&char_key=in." + encodeURIComponent("(" + gone.map(k => '"' + k.replace(/["\\]/g, "") + '"').join(",") + ")"), { method: "DELETE" });
    up.forEach(k => { done.h[k] = olHash(want[k]); }); gone.forEach(k => { delete done.h[k]; });
    olPut("olsync", done);
  } catch (e) { if (!e.out) { olSync.busy = false; olQueue(60e3); return; } }   // offline: try again in a minute
  olSync.busy = false;
  if (olSync.again) { olSync.again = false; olQueue(1000); }
}
// the Share button on a build: shared by default
const OL_SH_ON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.6-3.2 2.9-5 5.5-5s4.9 1.8 5.5 5"/><path d="m15.5 11 2 2 4-4.5"/></svg>';
const OL_SH_OFF = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="11" width="14" height="9.5" rx="2"/><path d="M8.5 11V8a3.5 3.5 0 0 1 7 0v3"/></svg>';
function olShareBtn() {
  const btn = $("bdShare"); if (!btn) return;
  let on = false; try { on = !!(ol.s && ol.me); } catch (e) { }
  btn.hidden = !on; if (!on) return;
  const sh = !olHidden().has(bld.key);
  btn.classList.toggle("on", sh);
  btn.innerHTML = (sh ? OL_SH_ON : OL_SH_OFF) + (sh ? "Shared with friends" : "Not shared");
  btn.dataset.tip = sh ? "Your friends see this build in their Best Builds and Best Echoes once it has echo substats. Click to keep it to yourself."
    : "Only you see this build. Click to share it with your friends.";
}
$("bdShare").onclick = () => {
  const H = olHidden(), k = bld.key; if (!k) return;
  if (H.has(k)) H.delete(k); else H.add(k);
  store.set("wuwa.olHide", JSON.stringify([...H])); olShareBtn(); olQueue(800);
  undoBar(H.has(k) ? "Not shared: your friends stop seeing this build" : "Shared with your friends", null);
};

// ---- friends' builds: downloaded when a leaderboard shows them (at most every 90 seconds), kept for when you're offline.
// Each one is checked field by field before use: only known echoes, sets, stats and numbers in range get through.
const olFb = { at: 0, busy: false, rows: [], ver: 0 };
(() => { const c = olGet("olfb"); if (c && Array.isArray(c.rows)) olFb.rows = c.rows; })();
function olClean(d) {
  if (!d || typeof d !== "object" || !d.b || typeof d.b !== "object" || !d.I || typeof d.I !== "object" || !Array.isArray(d.b.echoes) || d.b.echoes.length !== 5) return null;
  const s = (v, n) => typeof v === "string" ? v.slice(0, n) : "", int = (v, lo, hi, def) => { const n = parseInt(v, 10); return isNaN(n) ? def : Math.max(lo, Math.min(hi, n)); };
  const raw = d.b, name = s(d.I.name, 60);
  if (!name || !(KITS[name] || ICONS[name] || resPic(name))) return null;   // someone this version of the app doesn't know yet
  const el = EL_COLOR[d.I.el] ? d.I.el : "Spectro", wr = int(d.I.wr, 1, 5, 1);
  const I = { name, el, seq: int(d.I.seq, -1, 6, -1), autoR: wr, fromPulls: false, wr, lv: s(d.I.lv, 12), wlv: s(d.I.wlv, 12), q: int(d.I.q, 4, 5, 5), wq: int(d.I.wq, 1, 5, 5), color: EL_COLOR[el] };
  const sk = raw.skills && typeof raw.skills === "object" ? raw.skills : {}, st = raw.stats && typeof raw.stats === "object" ? raw.stats : {};
  const b = { name, wpn: s(raw.wpn, 80), wr: String(wr), el, lv: s(raw.lv, 12), wlv: s(raw.wlv, 12), skills: {}, stats: {} };
  ["na", "skill", "forte", "lib", "intro"].forEach(k => { b.skills[k] = int(sk[k], 1, 10, 10); });
  ["hp", "atk", "def", "er", "cr", "cd", "elem", "heal"].forEach(k => { const v = parseFloat(st[k]); if (isFinite(v) && v >= 0 && v < 1e6) b.stats[k] = String(v); });
  b.echoes = raw.echoes.map((q, i) => {
    q = q && typeof q === "object" ? q : {};
    const cost = SECOND[q.cost] ? +q.cost : BUILD_COSTS[i], e = newEcho(cost);
    e.echo = typeof q.echo === "string" && echoByName(q.echo) ? q.echo : "";
    e.set = typeof q.set === "string" && SONATAS.some(x => x[0] === q.set) ? q.set : "";
    if (MAINS[cost].some(m => m[0] === q.main)) e.main = q.main;
    if (q.lv != null) e.lv = echoLv(q);
    e.subs = [0, 1, 2, 3, 4].map(j => { const x = Array.isArray(q.subs) ? q.subs[j] : null, v = x ? parseFloat(x.v) : NaN;
      return x && typeof x.k === "string" && ROLLS[x.k] && isFinite(v) && v > 0 && v < 1e5 ? { k: x.k, v: String(v) } : { k: "", v: "" }; });
    dedupeSubs(e);
    return fixVals(e);
  });
  return { b, I };
}
async function olPull() {
  if (!ol.s || !ol.me || olFb.busy) return;
  olFb.busy = true;
  try {
    const r = await olFetch("/rest/v1/shared_builds?select=owner,char_key,data,updated_at&owner=neq." + encodeURIComponent(ol.s.id));
    olFb.rows = Array.isArray(r) ? r : []; olFb.ver++; olPut("olfb", { rows: olFb.rows });
  } catch (e) { }
  olFb.at = Date.now(); olFb.busy = false;
}
function olFriendBuilds() {
  try {
    const fr = (ol.fr && ol.fr.friends) || [], F = new Map(fr.map(p => [p.id, p])), sig = olFb.ver + JSON.stringify(fr);
    if (olFriendBuilds.sig === sig) return olFriendBuilds.l;
    const l = [];
    olFb.rows.forEach(r => { const who = r && F.get(r.owner); if (!who) return; const c = olClean(r.data); if (c) l.push({ key: "f:" + r.owner + ":" + r.char_key, b: c.b, I: c.I, who }); });
    olFriendBuilds.sig = sig; olFriendBuilds.l = l;
    return l;
  } catch (e) { return []; }
}

const PC_IC = { cake: frI('<path d="M4 21h16M5 21v-7a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v7"/><path d="M5 16c1.5 1 3 1 4.5 0s3-1 4.5 0 3 1 4.5 0"/><path d="M12 12V8"/><path d="M12 5.5c.8-.6 1-1.5 0-2.5-1 1-.8 1.9 0 2.5Z"/>'),
  pen: frI('<path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>'), info: frI('<circle cx="12" cy="12" r="9"/><path d="M12 11v5"/><path d="M12 7.5h.01"/>') };
// ---- profile cards: a friend's (or your) namecard, title, favourite resonators, birthday, UID, top builds and echoes
// the card details live in profile_cards (only you and accepted friends can read them); without that table cards show name and picture
const pc = { id: "", edit: false, f: null, saving: false };
ol.cards = olGet("olcards") || {};
async function olLoadCards() {
  if (!ol.s || !ol.me || ol.cardsOff) return;
  try {
    const r = await olFetch("/rest/v1/profile_cards?select=owner,namecard,title,favs,bday,uid");
    const m = {}; (Array.isArray(r) ? r : []).forEach(x => { if (x && x.owner) m[x.owner] = x; });
    ol.cards = m; olPut("olcards", m);
  } catch (e) { if (e.status === 404 || /profile_cards/.test(e.message || "")) ol.cardsOff = true; }
}
const PC_MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
// splash art can be picked too: it's saved in the namecard field as a number the game doesn't use, worked out from the name
const SP_NC = 80090000;
const spId = n => { let x = 7; for (const c of nameKey(n)) x = (x * 31 + c.charCodeAt(0)) % 9973; return SP_NC + x; };
const spList = () => arr(DATA && DATA.arts).filter(a => a && a.sp).map(a => [spId(a.name), a.name, a.sp, 1]);
const pcNc = id => +id >= SP_NC ? spList().find(x => x[0] === +id) : ((DATA && DATA.cards && DATA.cards.nc) || []).find(x => x[0] === +id);
const pcTt = id => ((DATA && DATA.cards && DATA.cards.tt) || []).find(x => x[0] === +id);
// a title as the game draws it: its background, decorations, character and text on a 380 x 64 card, scaled
function titleHtml(id, w) {
  const t = pcTt(id); if (!t) return "";
  const [, n, bg, dl, av, dr, fs, anim] = t, k = (w || 380) / 380;
  const im = (src, st) => src ? `<img src="${esc(src)}" alt="" style="${st}" draggable="false">` : "";
  // animated titles: a glow at both ends behind the card, sparks drifting off the ends and a flare in front, in the title's own colour
  let fxB = "", fxF = "";
  if (anim) {
    let r = id * 9301 % 233280; const rnd = () => (r = (r * 9301 + 49297) % 233280) / 233280;
    const sp = Array.from({ length: 9 }, (_, i) => { const L = i % 3 === 0, x = L ? 20 + rnd() * 70 : 300 + rnd() * 80, y = 8 + rnd() * 48;
      return `<i class="tt-sp" style="--x:${x.toFixed(0)}px;--y:${y.toFixed(0)}px;--dx:${((L ? -1 : 1) * (12 + rnd() * 34)).toFixed(0)}px;--dy:${(-14 - rnd() * 30).toFixed(0)}px;--d:${(2.2 + rnd() * 1.8).toFixed(2)}s;--dl:${(-rnd() * 4).toFixed(2)}s;--s:${(9 + rnd() * 9).toFixed(0)}px"></i>`; }).join("");
    fxB = `<span class="tt-fx"><i class="tt-gl l"></i><i class="tt-gl r"></i></span>`;
    fxF = `<span class="tt-fx">${sp}<i class="tt-fl"></i></span>`;
    // the game's own effect, recorded: a layer behind the card and one in front, where the game draws them
    const R = ttFx(id);
    if (R) { const lay = (l, j) => R[j] ? `<span class="tfx ${R[j]}" style="background-image:url('official/titlefx/${id}-${l}.webp')"></span>` : ""; fxB = lay("b", 0); fxF = lay("f", 1); }
  }
  return `<span class="tt${anim ? " anim" : ""}"${anim && bg ? ` data-tbg="${esc(bg)}"` : ""} style="width:${380 * k}px;height:${64 * k}px" title="${esc(n)}"><span class="tt-in" style="transform:scale(${k})">
    ${fxB}${im(bg, "left:-3px;top:-3px;width:386px;height:70px")}${im(dl, "left:-1px;top:-3px;width:140px;height:70px;opacity:.78")}
    ${im(av, "left:10px;top:7px;width:140px;height:50px")}${im(dr, "right:-1px;top:-4px;width:160px;height:72px;opacity:.78")}
    <span class="tt-t" style="${av ? "left:88px;width:256px" : "left:12px;width:332px"};font-size:${fs || 30}px">${esc(n)}</span>${fxF}</span></span>`;
}
// a title's recorded effect layers, if they're on disk; the first one sets up the strip's frame steps
function ttFx(id) {
  const fx = DATA && DATA.cards && DATA.cards.fx, r = fx && fx.t && fx.t[id];
  if (!r) return null;
  if (!ttFx.done) {
    ttFx.done = true;
    const g = fx.g || {}, n = g.n || 54, c = g.cols || 8, rows = Math.ceil(n / c), k = [];
    for (let i = 0; i < n; i++) k.push(`${(i / n * 100).toFixed(3)}%{background-position:${c > 1 ? (i % c) / (c - 1) * 100 : 0}% ${rows > 1 ? Math.floor(i / c) / (rows - 1) * 100 : 0}%}`);
    const st = document.createElement("style");
    st.textContent = `.tfx.sh{background-size:${c * 100}% ${rows * 100}%;animation:tfxRun ${(n / (g.fps || 18)).toFixed(3)}s steps(1,end) infinite}@keyframes tfxRun{${k.join("")}}`;
    document.head.appendChild(st);
  }
  return r;
}
// the glow and sparks take each animated title's main colour, read once from its background picture
const TT_TC = {};
function ttTint(root) {
  (root || document).querySelectorAll(".tt.anim[data-tbg]").forEach(el => {
    const src = el.dataset.tbg, put = c => { if (c) el.style.setProperty("--tc", c); };
    if (src in TT_TC) { put(TT_TC[src]); return; }
    TT_TC[src] = "";
    const im = new Image();
    im.onload = () => {
      try {
        const c = document.createElement("canvas"); c.width = 32; c.height = 6;
        const x = c.getContext("2d"); x.drawImage(im, 0, 0, 32, 6);
        const d = x.getImageData(0, 0, 32, 6).data; let R = 0, G = 0, B = 0, n = 0;
        for (let i = 0; i < d.length; i += 4) { if (d[i + 3] < 120) continue; const w = 1 + (Math.max(d[i], d[i + 1], d[i + 2]) - Math.min(d[i], d[i + 1], d[i + 2])) / 12; R += d[i] * w; G += d[i + 1] * w; B += d[i + 2] * w; n += w; }
        if (!n) return;
        // its hue, made bright and rich enough to glow
        const r = R / n / 255, g = G / n / 255, b = B / n / 255, mx = Math.max(r, g, b), mn = Math.min(r, g, b), dd = mx - mn;
        let h = 0; if (dd) h = mx === r ? ((g - b) / dd) % 6 : mx === g ? (b - r) / dd + 2 : (r - g) / dd + 4;
        const sat = dd ? Math.max(55, Math.min(95, dd / (1 - Math.abs(mx + mn - 1)) * 100 + 25)) : 0;
        TT_TC[src] = `hsl(${Math.round((h * 60 + 360) % 360)} ${Math.round(sat)}% 72%)`;
        document.querySelectorAll(`.tt.anim[data-tbg="${CSS.escape(src)}"]`).forEach(e => e.style.setProperty("--tc", TT_TC[src]));
      } catch (e) { }
    };
    im.src = src;
  });
}
// who: a friend's profile, or yours (id = your id)
function pcWho(id) {
  if (ol.me && id === ol.me.id) return ol.me;
  return ((ol.fr && ol.fr.friends) || []).find(p => p.id === id) || null;
}
const pcMine = () => ol.me && pc.id === ol.me.id;
// a favourite's picture: their portrait (the whole figure, no background), else the poster
const pcArt = n => { const po = artsOf(n).po; if (po && !ART[n]) return po; const a = ART[n] || (/^Rover/.test(n) ? ART["Female Rover"] || ART["Male Rover"] : ""); return a || resPic(n); };
const pcUidNow = () => { const p = profCur(); return (p && p.uid) || (DATA && DATA.player) || ""; };
function pcTop(id) {
  const mine = ol.me && id === ol.me.id, of = x => mine ? !x.who : x.who && x.who.id === id;
  let B = [], E = [];
  try { B = buildScores(!mine).filter(of).sort((a, b) => b.use - a.use).slice(0, 3); } catch (e) { }
  try { E = rareEchoes(!mine).filter(of).filter(x => x.g).sort((a, b) => b.g[2] - a.g[2] || b.r.n - a.r.n).slice(0, 3); } catch (e) { }
  return { B, E };
}
function pcViewHtml() {
  const p = pcWho(pc.id); if (!p) return `<div class="empty">This friend isn't on your list any more.</div>`;
  const c = ol.cards[p.id] || {}, mine = pcMine(), nc = pcNc(c.namecard), favs = (c.favs || []).filter(Boolean);
  const meta = [];
  if (c.uid) meta.push(`<span class="pc-chip"><small>UID</small><b>${esc(c.uid)}</b><button class="pc-copy" type="button" data-pc="copy" data-v="${esc(c.uid)}" aria-label="Copy UID" data-tip="Copy">${FR_IC.copy}</button></span>`);
  if (c.bday) { const [m, d] = c.bday.split("-"); meta.push(`<span class="pc-chip">${PC_IC.cake}<b>${PC_MON[+m - 1]} ${+d}</b></span>`); }
  if (p.since) meta.push(`<span class="pc-chip">${FR_IC.ppl}<small>Friends since</small><b>${esc(new Date(p.since).toLocaleDateString(undefined, { month: "short", day: "numeric", year: "numeric" }))}</b></span>`);
  const T = pcTop(p.id), U = x => `<span class="pc-pct" style="color:${x.grade ? x.grade[1] : x.g[1]}">${gPct(x.grade ? x.use : x.g[2])}<small>%</small></span>`;
  const sec = (h, body, empty) => `<section class="pc-sec"><h3>${h}</h3>${body || `<div class="pc-none">${empty}</div>`}</section>`;
  const favH = favs.length ? `<div class="pc-favs">${favs.map(n => { const s = pcArt(n), g = gvOk(n); return `<${g ? `button type="button" ${gvAt(n)}` : "div"} class="pc-fav">${artBack(n)}${s ? `<img${s === artsOf(n).po ? ' class="po"' : ""} src="${esc(s)}" alt="" loading="lazy">` : ""}<span>${esc(n)}</span></${g ? "button" : "div"}>`; }).join("")}</div>` : "";
  const bH = T.B.length ? `<div class="pc-tops">${T.B.map(x => `<div class="pc-top">${avatar(avName(x.I), x.I.q)}<span class="pc-tn"><b>${esc(x.I.name)}</b>${gradePill(x.grade)}</span>${U(x)}</div>`).join("")}</div>` : "";
  const eH = T.E.length ? `<div class="pc-tops">${T.E.map(x => { const xi = echoByName(x.q.echo);
      return `<div class="pc-top"><span class="pc-ec">${xi && xi.i ? `<img src="${esc(xi.i)}" alt="">` : ""}</span><span class="pc-tn"><b>${esc(xi ? xi.n : "Cost " + x.q.cost + " echo")}</b><small>on ${esc(x.I.name)}</small></span>${gradePill(x.g)}${U(x)}</div>`; }).join("")}</div>` : "";
  const none = mine ? "Fill in echoes on your builds" : (olFb.busy ? "Loading their builds\u2026" : "No builds shared yet");
  return `<div class="pc-hero${nc ? nc[3] ? " sp" : "" : " plain"}">${nc ? `<img class="pc-nc" style="${nc[3] ? spF(nc[1]) : ""}" src="${esc(nc[2])}" alt="">` : ""}
      ${mine && !ol.cardsOff ? `<button class="pc-hedit" type="button" data-pc="edit">${PC_IC.pen}Edit card</button>` : ""}
      <div class="pc-id">${avatar(p.avatar && ICONS[p.avatar] ? p.avatar : olName(p), "", { nohc: true })}
        <div class="pc-nm"><b>${esc(olName(p))}</b><small>${esc(olAt(p))}</small>${c.title ? titleHtml(c.title, 320) : ""}</div></div></div>
    ${meta.length ? `<div class="pc-meta">${meta.join("")}</div>` : ""}
    ${sec("Favourite resonators", favH, mine ? "Pick up to 3 in Edit card" : "None picked yet")}
    ${bH || eH ? `<div class="pc-two">${sec("Top builds", bH, none)}${sec("Top echoes", eH, none)}</div>` : sec("Top builds and echoes", "", none)}
    ${mine && ol.cardsOff ? `<div class="pc-foot">${ol.cardsOff ? `<span class="pc-off">${PC_IC.info}Card details need a one-time update on the server${qi("Run web/supabase/profile-cards.sql in Supabase (SQL Editor). Until then, cards show only your name and picture.")}</span>` : ""}</div>` : ""}`;
}
function pcEditHtml() {
  const f = pc.f, NC = (DATA && DATA.cards && DATA.cards.nc) || [], TT = (DATA && DATA.cards && DATA.cards.tt) || [];
  const own = [...ownedRes().values()].map(x => x.name).filter(n => ICONS[n] || resPic(n)).sort((a, b) => a.localeCompare(b));
  const favSel = i => csel(`data-pcf="fav${i}" aria-label="Favourite ${i + 1}"`, [["", "None"], ...own.map(n => [n, n])], f.favs[i] || "", { search: true, icon: v => v ? resPic(v) : "" });
  const [bm, bd] = (f.bday || "-").split("-"), days = new Date(2024, +bm || 1, 0).getDate();
  const uid = pcUidNow(), spOn = pc.bgTab ? pc.bgTab === "sp" : +f.namecard >= SP_NC;
  // splash art: your favourites first, then the resonators you have, then everyone else
  const spRank = n => { const i = f.favs.findIndex(x => x && nameKey(x) === nameKey(n)); return i >= 0 ? i : own.some(x => nameKey(x) === nameKey(n)) ? 5 : 9; };
  const BG = spOn ? spList().sort((a, b) => spRank(a[1]) - spRank(b[1]) || a[1].localeCompare(b[1])) : NC;
  return `<div class="pc-ed">
    <div class="field"><span class="pc-bgh"><span class="hq">Background${qi("The picture at the top of your card: one of the game's namecards, or a resonator's splash art (your favourites come first).")}</span>${segSw("pcBg", [["nc", "Namecards"], ["sp", "Splash art"]], spOn ? "sp" : "nc", "data-pcbg")}</span>
      ${NC.length || spOn ? "" : `<div class="pc-none">Run the app once more to get the namecards and titles</div>`}<div class="pc-ncs${spOn ? " sp" : ""}"${BG.length ? "" : " hidden"}>${[["", ""]].concat(BG).map(x => `<button type="button" class="pc-nco${String(f.namecard || "") === String(x[0]) ? " on" : ""}" data-pc="nc" data-v="${x[0]}" ${x[1] ? `data-tip="${esc(x[1])}"` : ""}>${x[2] ? `<img style="${x[3] ? spF(x[1]) : ""}" src="${esc(x[2])}" alt="" loading="lazy">` : "<span>None</span>"}</button>`).join("")}</div></div>
    <div class="field"><span class="hq">Title${qi("Shown under your name, like in the game.")}</span>
      <div class="pc-tts"${TT.length ? "" : " hidden"}><button type="button" class="pc-tto${!f.title ? " on" : ""}" data-pc="tt" data-v=""><span>None</span></button>${TT.map(t => `<button type="button" class="pc-tto${+f.title === t[0] ? " on" : ""}" data-pc="tt" data-v="${t[0]}">${titleHtml(t[0], 190)}</button>`).join("")}</div></div>
    <div class="field"><span>Favourite resonators</span><div class="pc-fsel">${[0, 1, 2].map(favSel).join("")}</div></div>
    <div class="pc-row2">
      <div class="field"><span class="hq">Birthday${qi("Month and day only. Friends see it on your card.")}</span><div class="pc-bd">
        ${csel('data-pcf="bm" aria-label="Month"', [["", "Month"], ...PC_MON.map((m, i) => [String(i + 1).padStart(2, "0"), m])], bm || "")}
        ${csel('data-pcf="bd" aria-label="Day"', [["", "Day"], ...Array.from({ length: days }, (_, i) => [String(i + 1).padStart(2, "0"), String(i + 1)])], bd || "", { search: false })}</div></div>
      <div class="field"><span class="hq">UID${qi(uid ? "Your UID from this profile (" + uid + "). Off: friends don't see it." : "Link a UID to this profile first (profile menu, Settings).")}</span>
        <button type="button" class="sw" role="switch" data-pc="uid" aria-checked="${!!f.uid}"${uid ? "" : " disabled"}><i></i><span>Show my UID to friends</span></button></div>
    </div>
    <div class="ol-form-b"><button class="btn-sm" type="button" data-pc="cancel">Cancel</button><button class="btn-pri" type="button" data-pc="save"${pc.saving ? " disabled" : ""}>Save</button></div>
  </div>`;
}
function renderPc(first) {
  const m = $("pcModal"); if (m.hidden) return;
  const ed = pc.edit && pcMine();
  $("pcHead").innerHTML = ed ? "Edit card" : pcMine() ? "Your card" : esc(olName(pcWho(pc.id) || {})) + "'s card";
  const body = $("pcBody"), mo = first ? null : snapMotion(body);
  body.innerHTML = ed ? pcEditHtml() : pcViewHtml();
  m.querySelector(".modal-box").classList.toggle("pc-wide", ed);
  if (renderPc.ed !== ed || first) { m.querySelector(".modal-box").scrollTop = 0; body.scrollTop = 0; } renderPc.ed = ed;
  ttTint(body); segGo(body);
  if (first) popIn(body.children); else playMotion(body, mo);
}
function pcRedraw() { if (!$("pcModal").hidden && !pc.edit) renderPc(); }
function openPc(id) {
  if (!id) return;
  pc.id = id; pc.edit = false; pc.f = null; pc.bgTab = "";
  const m = $("pcModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  renderPc(true);
  if (!(ol.me && id === ol.me.id)) olFbWant("all");   // their builds, for the top builds and echoes
  olLoadCards().then(pcRedraw);
}
function closePc() {
  const m = $("pcModal"); if (m.hidden || m.classList.contains("closing")) return;
  if ($("olModal").hidden) document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
async function pcSave() {
  const f = pc.f, row = { owner: ol.me.id, namecard: f.namecard ? +f.namecard : null, title: f.title ? +f.title : null,
    favs: f.favs.filter(Boolean).slice(0, 3), bday: /^\d\d-\d\d$/.test(f.bday || "") ? f.bday : null, uid: f.uid && /^\d{6,12}$/.test(pcUidNow()) ? pcUidNow() : null };
  if (!row.favs.length) row.favs = null;
  pc.saving = true; renderPc();
  try {
    await olFetch("/rest/v1/profile_cards?on_conflict=owner", { body: row, prefer: "resolution=merge-duplicates,return=minimal" });
    ol.cards[ol.me.id] = row; olPut("olcards", ol.cards);
    pc.edit = false; pc.f = null; undoBar("Card saved", null);
  } catch (e) { if (!e.out) undoBar("Couldn't save: " + e.message, null); }
  pc.saving = false; renderPc();
}
$("pcModal").addEventListener("click", e => {
  if (e.target === $("pcModal") || e.target.closest("[data-close]")) { closePc(); return; }
  const bg = e.target.closest("[data-pcbg]");
  if (bg && pc.f) { if (pc.bgTab !== bg.dataset.pcbg) { pc.bgTab = bg.dataset.pcbg; renderPc(); popIn([...$("pcBody").querySelectorAll(".pc-nco")].slice(0, 12)); } return; }
  const b = e.target.closest("[data-pc]"); if (!b) return;
  const a = b.dataset.pc;
  if (a === "copy") { if (navigator.clipboard) navigator.clipboard.writeText(b.dataset.v).then(() => undoBar("UID copied", null)); return; }
  if (a === "edit") { const c = ol.cards[ol.me.id] || {}; pc.f = { namecard: c.namecard || "", title: c.title || "", favs: (c.favs || []).slice(0, 3), bday: c.bday || "", uid: !!c.uid }; pc.edit = true; pc.bgTab = ""; renderPc(); return; }
  if (!pc.f) return;
  if (a === "cancel") { pc.edit = false; pc.f = null; renderPc(); }
  else if (a === "save") { if (!pc.saving) pcSave(); }
  else if (a === "nc" || a === "tt") {
    pc.f[a === "nc" ? "namecard" : "title"] = b.dataset.v;
    b.parentElement.querySelectorAll(".on").forEach(x => x.classList.remove("on")); b.classList.add("on"); replayClass(b, "pop");
  }
  else if (a === "uid") { pc.f.uid = !pc.f.uid; b.setAttribute("aria-checked", pc.f.uid); }
});
$("pcModal").addEventListener("change", e => {
  const t = e.target.closest(".cs[data-pcf]"); if (!t || !pc.f) return;
  const k = t.dataset.pcf, v = t.dataset.v;
  if (/^fav\d$/.test(k)) { pc.f.favs[+k.slice(3)] = v; return; }
  const [m, d] = (pc.f.bday || "-").split("-");
  if (k === "bm") { const max = v ? new Date(2024, +v, 0).getDate() : 31; pc.f.bday = v ? v + "-" + (d && +d <= max ? d : "01") : ""; renderPc(); }
  if (k === "bd") pc.f.bday = (m || "01") + "-" + v;
});
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("pcModal").hidden && $("gvModal").hidden && !document.querySelector("#pcModal .dd.open")) { e.stopImmediatePropagation(); closePc(); } }, true);
// a friend's name or picture anywhere (Friends list, Leaderboard) opens their card
document.addEventListener("click", e => {
  const t = e.target.closest("[data-pcid]"); if (!t || !ol.me) return;
  e.preventDefault(); e.stopPropagation(); openPc(t.dataset.pcid);
}, true);

// ---- the Leaderboard page: Best Builds and Best Echoes with your friends' (Everyone / Friends once you have a friend)
const lb = { w: store.get("wuwa.lbWho") === "friends" ? "friends" : "all" };
function olLbOn() { try { return !!(ol.s && ol.me && ol.fr && ol.fr.friends.length); } catch (e) { return false; } }
function lbSw(p) { return olLbOn() ? segSw("lbw" + p, [["all", "Everyone"], ["friends", "Friends"]], lb.w, "data-lbw") : ""; }
const lbShow = k => ["Show", lbSw("lb" + k), "", "pin"];   // always at the right end of the bar
// who a build or echo belongs to: friends always by name; "You" only when the list mixes yours with friends' (mixed),
// since a list of only yours would say it on every row
const lbTag = (x, mixed) => x.who ? `<span class="lb-own" data-pcid="${esc(x.who.id)}" role="button" tabindex="0" data-tip="${esc(olName(x.who))}'s build${x.who.username ? " (@" + esc(x.who.username) + ")" : ""}: click for their card">${olAv(x.who)}<span>${esc(olName(x.who))}</span></span>`
  : mixed ? `<span class="lb-own me">You</span>` : "";
const lbMixed = l => l.some(x => x.who) && l.some(x => !x.who);
const lbMine = (x, mixed) => mixed && !x.who ? " mine" : "";
const lbAct = (x, attr) => x.who ? "" : `role="button" tabindex="0" ${attr} title="Open ${esc(x.I.name)}'s build"`;
const olLbEmpty = () => olFb.busy && !olFb.rows.length ? "Loading your friends' builds\u2026"
  : "None of your friends have shared builds yet. They show up here once they sign in and fill in echoes on their builds.";
function olFbWant(lw) {
  if (lw === "mine" || !olLbOn() || olFb.busy || Date.now() - olFb.at < 90e3) return;
  olPull().then(() => { olLbRedraw(); renderOl(); pcRedraw(); });
}
function olLbRedraw() {
  const v = $("view-leaderboard"); if (v && v.classList.contains("on")) renderLb();
}
const lbPage = { t: store.get("wuwa.lbTab") === "echoes" ? "echoes" : "builds" };
function renderLb() {
  const T = lbPage.t;
  if ($("lbTabs").dataset.t !== T) { $("lbTabs").dataset.t = T; $("lbTabs").innerHTML = segSw("lbSeg", [["builds", `<span class="seg-ic">${NI(NAV_IC.best)}</span>Builds`], ["echoes", `<span class="seg-ic">${ECHO_I()}</span>Echoes`]], T, "data-lbt", "lg"); segGo($("lbTabs")); }
  $("lbBestBox").hidden = T !== "builds"; $("lbRareBox").hidden = T !== "echoes";
  const j = $("lbJoin"), me = olMeNow(), on = olLbOn();
  j.hidden = on;
  if (!on) j.innerHTML = `<div class="panel lb-join"><span>${me ? "Add friends to see their builds ranked with yours." : "Sign in and add friends to see their builds ranked with yours."}</span>
    <button class="btn-pri" type="button" data-lbjoin>${me ? "Add friends" : "Sign in"}</button></div>`;
  if (T === "echoes") renderRare("lbRare"); else renderBest("lbBest");
}
function lbGoTab(t) {
  if (lbPage.t === t) return;
  lbPage.t = t; store.set("wuwa.lbTab", t); renderLb();
  popIn(document.querySelectorAll(t === "echoes" ? "#lbRare .rk-card, #lbRare .rk-row" : "#lbBest .rk-card, #lbBest .bb-row"));
}
$("lbTabs").addEventListener("click", e => { const b = e.target.closest("[data-lbt]"); if (!b) return; lbGoTab(b.dataset.lbt); const n = $("lbTabs").querySelector(".seg-b.on"); if (n) n.focus({ preventScroll: true }); });
$("lbJoin").addEventListener("click", e => { if (e.target.closest("[data-lbjoin]")) openOl(); });
function lbGo(e, render, box, sel) {
  const w = e.target.closest("[data-lbw]"); if (!w) return false;
  if (lb.w !== w.dataset.lbw) { lb.w = w.dataset.lbw; store.set("wuwa.lbWho", lb.w); render(); popIn($(box).querySelectorAll(sel)); }
  return true;
}
function openProfiles() {
  st.tab = "profile"; st.d = null; st.err = ""; st.th0 = stTheme(); st.bg0 = bgVal(); st.avOpen = false;
  renderProfiles();
  const m = $("pfModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
}
function closeProfiles() {
  const m = $("pfModal");
  if (m.hidden || m.classList.contains("closing")) return;
  if (st.th0 && stTheme() !== st.th0 && window.themePick) themePick(st.th0);   // not saved: the theme goes back
  if (st.bg0 && bgVal() !== st.bg0) { [hbg.k, hbg.w] = st.bg0.split("|"); pageBg(); }   // and the background
  st.d = null;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
document.addEventListener("click", e => { if (e.target.closest("[data-pf-open]")) openProfiles(); });
document.addEventListener("keydown", e => {
  if (e.key !== "Escape" || $("pfModal").hidden || !$("olModal").hidden || !$("cfModal").hidden) return;
  if (st.avOpen) { stAvToggle(false); const b = document.querySelector("[data-st-av]"); if (b) b.focus(); return; }   // the avatar list closes first
  closeProfiles();
});
$("pfModal").addEventListener("click", e => {
  if (e.target === $("pfModal") || e.target.closest("[data-close]") || e.target.closest("[data-st-cancel]")) { closeProfiles(); return; }
  if (e.target.closest("[data-st-save]")) { stSave(); return; }
  if (e.target.closest("[data-st-av]")) { stAvToggle(!st.avOpen); return; }
  const pk = e.target.closest("[data-av-pick]"); if (pk) { stAvPick(pk.dataset.avPick); return; }
  if (st.avOpen && !e.target.closest("#stAvPop")) stAvToggle(false);
  const nv = e.target.closest("[data-st]"); if (nv) { stGo(nv.dataset.st); return; }
  if (e.target.closest("[data-st-copy]")) {
    const u = st.d && st.d.uid; if (!u) return;
    (navigator.clipboard ? navigator.clipboard.writeText(u) : Promise.reject()).then(() => undoBar("UID copied", null), () => { });
    return;
  }
  const th = e.target.closest(".st-th"); if (th) { if (window.themePick) themePick(th.dataset.theme); return; }
  const bk = e.target.closest("[data-bgk]"), bw = e.target.closest("[data-bgw]"); if (bk || bw) { bgPick(bk && bk.dataset.bgk, bw && bw.dataset.bgw); return; }
  const o = e.target.closest("[data-pf-ol]");
  if (o) {
    const a = o.dataset.pfOl;
    if (a === "in") { openOl(); olSignIn(); }
    else if (a === "setup") openOl();
    else if (a === "edit") { openOl(); ol.from = "pf"; ol.view = "edit"; ol.form = null; renderOl(); }
    else if (a === "out") olSignOut();
    else if (a === "del") olDelete();
    return;
  }
  if (e.target.closest("#pfAdd")) {   // a new profile is switched to, and Settings opens again on it to fill in
    const id = profNew(""); sessionStorage.setItem("wuwa.stOpen", "1"); profSwitch(id);
    return;
  }
  const row = e.target.closest(".pf-row"); if (!row) return;
  const id = row.dataset.id;
  if (e.target.closest("[data-pf-use]")) { profSwitch(id); return; }
  const del = e.target.closest("[data-pf-del]");
  if (del && armed(del, "Click again to delete")) {
    const P = profs();
    if (id === P.cur) { profSwitch(P.list.find(p => p.id !== id).id, true); return; }
    P.list = P.list.filter(p => p.id !== id); profSave(P); localStorage.removeItem("wuwa.prof." + id); olForget(id);
    renderProfiles(); renderProfBox();
  }
});
$("pfModal").addEventListener("input", e => {
  if (e.target.matches("[data-st-avq]")) { st.avQ = e.target.value; const g = $("stAvG"); if (g) g.innerHTML = stAvGrid(); return; }
  const f = e.target.closest("[data-stf]");
  if (f && st.d) {
    if (f.dataset.stf === "uid") { const v = f.value.replace(/D/g, ""); if (v !== f.value) f.value = v; st.d.uid = v; }
    else st.d.name = f.value;
    const P = profs(), p = profCur(P), twin = st.d.uid && P.list.find(x => x.id !== p.id && x.uid === st.d.uid), a = acctOf(st.d.uid);
    st.err = twin ? "Profile " + profLabel(twin) + " already has this UID" : "";
    const m = $("stMeta"); if (m) m.innerHTML = st.err ? `<span class="bad">${esc(st.err)}</span>` : a ? fmt(acctPulls(st.d.uid)) + " pulls \u00b7 updated " + esc(a.updated) : st.d.uid ? "No pulls fetched for this UID yet" : "No UID yet";
    stDirty(); return;
  }
  const inp = e.target.closest("[data-pf]"), row = inp && inp.closest(".pf-row"); if (!row) return;
  const P = profs(), p = P.list.find(x => x.id === row.dataset.id); if (!p) return;
  const meta = row.querySelector(".pf-meta");
  if (inp.dataset.pf === "name") { p.name = inp.value.trim().slice(0, 24); profSave(P); renderProfBox(); renderHeader(); return; }
  const uid = inp.value.replace(/\D/g, ""); if (uid !== inp.value) inp.value = uid;
  const twin = uid && P.list.find(x => x.id !== p.id && x.uid === uid);
  meta.classList.toggle("bad", !!twin);
  if (twin) { meta.textContent = "Profile " + profLabel(twin) + " already has this UID"; return; }
  p.uid = uid; profSave(P);
  const a = acctOf(uid);
  meta.textContent = a ? fmt(acctPulls(uid)) + " pulls \u00b7 updated " + a.updated : uid ? "No pulls fetched for this UID yet" : "No UID yet";
  inp.closest(".pf-row").querySelector('[data-pf="name"]').placeholder = uid ? "UID " + uid : "Name";
  renderProfBox();
  if (p.id === P.cur && DATA) setData(DATA);   // the pulls shown follow the UID
});

// ---------- live updates: the PowerShell script writes data.js + status.js next to this page
function setData(d) {
  if (upd.on && d && d.app && d.app.version && d.app.version !== upd.from) { sessionStorage.removeItem("wuwa.upd"); location.reload(); return; }   // the new version is in
  DATA = d;
  try { ecTabIc(); const ni = document.querySelector(".nav .nav-ei"); if (ni && DATA.echoIc && !ni.querySelector(".ic-echo")) ni.innerHTML = ECHO_I(); gtabsSync(); } catch (e) { }
  if (profOnData()) return;   // switching to the account that was just fetched
  computePools();
  if (!pools.some(p => p.type === state.pool)) state.pool = (pools.find(p => p.type === FEATURED_RES) || pools[0] || {}).type;
  if (state.histPool && !pools.some(p => String(p.type) === state.histPool)) state.histPool = "";
  if (plan.mine) planFromHistory();
  followG8();
  renderAll();
}
function loadScript(src) {
  const el = document.createElement("script");
  el.src = src + "?t=" + Date.now();
  el.onload = el.onerror = () => el.remove();
  document.head.appendChild(el);
}
let gotData = false, lastStatus = null, toastTimer = null;
window.__wuwaData = d => { gotData = true; if (d) setData(d); else renderAll(); };
window.__wuwaStatus = s => {
  if (!s) return;
  if (s.state === "error" && window.__wuwaLog) __wuwaLog("tracker", s.msg);
  if (upd.on) {   // progress of an update started from the page
    if (s.state === "loading" && s.msg && upd.msg !== s.msg) { upd.msg = s.msg; upd.slow = false; renderHomeUpd(); }
    else if (s.state === "error" && /^Update failed/.test(s.msg || "")) updEnd(s.msg);
    else if (s.state === "done" && /newest version/.test(s.msg || "")) updEnd("You already have the newest version");
  }
  const key = s.state + "|" + s.t + "|" + s.msg;
  if (key === lastStatus) return;
  if (imp.hold) { if (key === imp.hold) return; imp.hold = ""; }   // just sent an import: wait for the app's own news
  lastStatus = key;
  const el = $("status"), msg = $("statusMsg");
  const tb = document.querySelector(".topbar"); if (tb) el.style.setProperty("--toast-top", tb.offsetHeight + 12 + "px");   // just under the header
  clearTimeout(toastTimer);
  el.className = "status";
  $("loadbar").classList.toggle("on", s.state === "loading");
  $("bootMsg").textContent = s.msg || "";
  if (s.state === "loading") {
    if (s.t && (!DATA || DATA.t !== s.t)) loadScript("data.js");   // the pulls are in: show them while the rest is checked online
    el.classList.add("busy"); msg.textContent = s.msg || "Fetching new pulls...";
  } else if (s.state === "error") {
    if (s.t && (!DATA || DATA.t !== s.t)) loadScript("data.js");
    el.classList.add("err"); msg.textContent = s.msg || "Something went wrong";
    stTimed(el, key, 9000);   // errors stay longer, so there's time to read them
  } else if (s.state === "done") {
    if (!DATA || DATA.t !== s.t) loadScript("data.js");   // new data is ready
    el.classList.add("ok"); msg.textContent = s.msg || "Up to date";
    stTimed(el, key, 5000);
  }
};
// the toast leaves after ms (paused while the mouse is on it); the line at the bottom shows how long is left
function stTimed(el, key, ms) {
  el.style.setProperty("--st-ms", ms + "ms"); el.classList.remove("timed"); void el.offsetWidth; el.classList.add("timed");
  let left = ms, start = Date.now();
  const go = () => { start = Date.now(); toastTimer = setTimeout(() => { if (lastStatus === key) el.classList.add("hidden"); }, left); };
  el.onmouseenter = () => { clearTimeout(toastTimer); left -= Date.now() - start; el.querySelector(".st-time").style.animationPlayState = "paused"; };
  el.onmouseleave = () => { el.querySelector(".st-time").style.animationPlayState = ""; go(); };
  go();
}
$("status").querySelector(".st-x").onclick = () => { clearTimeout(toastTimer); $("status").classList.add("hidden"); };
loadScript("data.js");
setInterval(() => loadScript("status.js"), 1000);
loadScript("status.js");
showView(location.hash.slice(1));
renderAll();
if (sessionStorage.getItem("wuwa.stOpen")) { sessionStorage.removeItem("wuwa.stOpen"); openProfiles(); }   // just added a profile
