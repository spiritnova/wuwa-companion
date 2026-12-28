#!/usr/bin/env node
// Opens every page and the main pop-up windows of the built app in a hidden Microsoft Edge, in a dark and a light theme,
// at phone, laptop and wide-screen sizes, and reports:
//   errors    a script error; the page wider than the screen (it scrolls sideways); text overlapping other text
//   warnings  local pictures that didn't load
// It reads wuwa-data (your real data) through its own little server that answers only with files from that folder.
// Nothing can be saved: the save helper's helper.js is refused and every request to anywhere else is blocked.
//
//   npm run check                       build check + this
//   node tools/check-pages.js           all pages, all sizes, both themes
//   node tools/check-pages.js matrix    only pages whose address contains "matrix"
//   --themes=resonance,homebound        other themes than the usual two
//   --keep                              screenshots of every page, not just the ones with problems
//   --selftest                          plant an overlap and an over-wide box on Home: the check must find both
// Results: tools/check-out/report.txt and a screenshot for each page with a problem (problem spots outlined in red).
"use strict";
const http = require("http"), fs = require("fs"), path = require("path");
const { chromium } = require("playwright-core");

const root = path.resolve(__dirname, "..");
const data = path.join(root, "wuwa-data");
const outDir = path.join(__dirname, "check-out");
const args = process.argv.slice(2), keep = args.includes("--keep"), selftest = args.includes("--selftest");
const only = selftest ? "#home" : args.find(a => !a.startsWith("--"));

const PAGES = ["#home", "#tracker", "#planner", "#collection", "BUILD", "#echoes/swap", "#echoes/find", "#echoes/rare", "#echoes/best",
  "#echoes/td", "#echoes/bag", "#echoes/plan", "#teams", "#matrix", "#leaderboard", "#extras/sim", "#extras/wrap", "#extras/ach", "#extras/tune"];
// pop-up windows: [name, how to open it in the page]
const POPUPS = [["whats-new", "wnOpen()"], ["search", "qsOpen()"], ["friends", "openOl()"], ["settings", "openProfiles()"], ["inventory", "openInventory()"], ["share", "$('ovShare').click()"]];
const SIZES = [["phone", 375, 812], ["laptop", 1500, 1000], ["wide", 2560, 1300]];
const THEMES = (args.find(a => a.startsWith("--themes=")) || "").slice(9).split(",").filter(Boolean).map(t => [t, t]);
if (!THEMES.length) THEMES.push(["dark", "resonance"], ["light", "paper"]);
// places where text sits on text on purpose
const OVERLAP_OK = [".stars", ".np-n", ".nav-dot", "#more"];   // #more: the Scroll for More hint floats over the banner list

// the page inside the built wuwa-pulls.ps1, not wuwa-data/report.html: that one is only as new as the last time the app ran
const PAGE = (() => { const b = fs.readFileSync(path.join(root, "wuwa-pulls.ps1"), "utf8").replace(/\r\n/g, "\n"), i = b.search(/^<!DOCTYPE html>/im), j = b.indexOf("\n'@", i); if (i < 0 || j < 0) throw new Error("no page found in wuwa-pulls.ps1: run  node tools/build.js"); return b.slice(i, j); })();

// ---- a server for wuwa-data only
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".json": "application/json", ".css": "text/css",
  ".webp": "image/webp", ".png": "image/png", ".jpg": "image/jpeg", ".gif": "image/gif", ".svg": "image/svg+xml" };
function serve() {
  return new Promise(res => {
    const srv = http.createServer((q, s) => {
      let p = decodeURIComponent(q.url.split("?")[0]); if (p === "/") p = "/report.html";
      if (p === "/report.html") { s.writeHead(200, { "Content-Type": TYPES[".html"], "Cache-Control": "no-store" }); return s.end(PAGE); }
      if (/helper\.js$/i.test(p)) { s.writeHead(404); return s.end(); }   // never find the save helper
      const f = path.join(data, path.normalize(p));
      if (!f.startsWith(data)) { s.writeHead(403); return s.end(); }
      fs.readFile(f, (e, d) => { if (e) { s.writeHead(404); return s.end(); } s.writeHead(200, { "Content-Type": TYPES[path.extname(f).toLowerCase()] || "application/octet-stream", "Cache-Control": "no-store" }); s.end(d); });
    });
    srv.listen(0, "127.0.0.1", () => res(srv));
  });
}

// ---- runs inside the page: what's wrong with what is on screen now (scope: a pop-up window, or the page)
function inspect({ scopeSel, okSel }) {
  const W = innerWidth, problems = [];
  const scope = scopeSel ? document.querySelector(scopeSel) : document.body;
  const vis = el => { for (let e = el; e && e !== document.documentElement; e = e.parentElement) { const c = getComputedStyle(e); if (c.display === "none" || c.visibility === "hidden" || +c.opacity < .05) return false; } return true; };
  const desc = el => {
    const bits = []; let e = el;
    for (let i = 0; e && e !== document.body && i < 4; i++, e = e.parentElement) bits.unshift(e.tagName.toLowerCase() + (e.id ? "#" + e.id : "") + (typeof e.className === "string" && e.className.trim() ? "." + e.className.trim().split(/\s+/).slice(0, 2).join(".") : ""));
    const t = (el.textContent || el.value || "").replace(/\s+/g, " ").trim().slice(0, 40);
    return bits.join(" > ") + (t ? ` "${t}"` : "");
  };
  const mark = el => { el.setAttribute("data-chk", ""); };
  // clipping: the visible part of a box, inside every ancestor that hides overflow
  const clip = (el, r) => {
    let x0 = r.left, y0 = r.top, x1 = r.right, y1 = r.bottom;
    for (let e = el; e && e !== document.body; e = e.parentElement) {   // the element itself too (text cut off with an ellipsis)
      const c = getComputedStyle(e);
      if (c.position === "fixed") break;
      if (c.overflowX !== "visible" || c.overflowY !== "visible") { const b = e.getBoundingClientRect(); x0 = Math.max(x0, b.left); y0 = Math.max(y0, b.top); x1 = Math.min(x1, b.right); y1 = Math.min(y1, b.bottom); }
    }
    return x1 - x0 > 1 && y1 - y0 > 1 ? { x0, y0, x1, y1 } : null;
  };
  // 1. wider than the screen
  if (!scopeSel && document.documentElement.scrollWidth > W + 1) {
    const wide = [...document.body.querySelectorAll("*")].filter(e => { const r = e.getBoundingClientRect(); return r.width && r.right > W + 1 && vis(e) && clip(e, r) && clip(e, r).x1 > W + 1; });
    const first = wide.filter(e => !wide.includes(e.parentElement)).slice(0, 3);
    first.forEach(mark);
    problems.push({ k: "error", t: `page is ${document.documentElement.scrollWidth - W}px wider than the screen`, at: first.map(desc) });
  }
  // 2. text on text: each element's own text (not its children's), measured tightly with a Range
  const items = [];
  const fixedRoot = el => { for (let e = el; e; e = e.parentElement) if (getComputedStyle(e).position === "fixed") return e; return null; };
  scope.querySelectorAll("*").forEach(el => {
    if (el.closest(okSel)) return;
    const own = [...el.childNodes].filter(n => n.nodeType === 3 && n.nodeValue.trim());
    const isCtl = el.matches("input:not([type=checkbox]):not([type=radio]):not([type=hidden]), select, textarea");
    if (!own.length && !isCtl) return;
    if (!vis(el)) return;
    // one box per line the text takes (wrapped text isn't one big box), trimmed top and bottom to where the letters are:
    // a font's box is taller than its letters, so big numbers with tight spacing would otherwise look like they touch
    let rs;
    if (isCtl) rs = [el.getBoundingClientRect()];
    else { const rg = document.createRange(); rg.setStartBefore(own[0]); rg.setEndAfter(own[own.length - 1]); rs = [...rg.getClientRects()]; }
    const fr0 = fixedRoot(el);
    for (const r of rs) {
      if (r.width < 2 || r.height < 2) continue;
      const t = isCtl ? 0 : r.height * .2;
      const c = clip(el, { left: r.left, right: r.right, top: r.top + t, bottom: r.bottom - t }); if (!c) continue;
      if (!scopeSel && fr0) return;   // toasts, menus and tooltips float on purpose
      items.push({ el, c, fr: fr0 });
    }
  });
  items.sort((a, b) => a.c.y0 - b.c.y0);
  const seen = new Set();
  for (let i = 0; i < items.length; i++) {
    const a = items[i];
    for (let j = i + 1; j < items.length && items[j].c.y0 < a.c.y1; j++) {
      const b = items[j];
      if (a.fr !== b.fr || a.el.contains(b.el) || b.el.contains(a.el)) continue;
      const w = Math.min(a.c.x1, b.c.x1) - Math.max(a.c.x0, b.c.x0), h = Math.min(a.c.y1, b.c.y1) - Math.max(a.c.y0, b.c.y0);
      if (w <= 2 || h <= 2) continue;
      const small = Math.min((a.c.x1 - a.c.x0) * (a.c.y1 - a.c.y0), (b.c.x1 - b.c.x0) * (b.c.y1 - b.c.y0));
      if (w * h < Math.max(30, small * .2)) continue;
      const key = desc(a.el) + "|" + desc(b.el); if (seen.has(key)) continue; seen.add(key);
      mark(a.el); mark(b.el);
      const box = { x: Math.min(a.c.x0, b.c.x0) + scrollX, y: Math.min(a.c.y0, b.c.y0) + scrollY, x1: Math.max(a.c.x1, b.c.x1) + scrollX, y1: Math.max(a.c.y1, b.c.y1) + scrollY };
      problems.push({ k: "error", t: "text overlaps other text", at: [desc(a.el), desc(b.el)], box });
    }
  }
  // 3. local pictures that didn't load
  const broken = [...scope.querySelectorAll("img")].filter(i => i.complete && !i.naturalWidth && i.src.startsWith(location.origin) && vis(i)).map(i => i.getAttribute("src"));
  if (broken.length) problems.push({ k: "warning", t: `${broken.length} picture(s) didn't load`, at: [...new Set(broken)].slice(0, 5) });
  return problems;
}

async function main() {
  const srv = await serve(), origin = `http://127.0.0.1:${srv.address().port}`;
  if (!fs.existsSync(data)) throw new Error("wuwa-data is missing: run the app once first");
  fs.mkdirSync(outDir, { recursive: true }); for (const n of fs.readdirSync(outDir)) fs.rmSync(path.join(outDir, n), { recursive: true, force: true });
  const browser = await chromium.launch({ channel: "msedge", headless: true });
  const report = []; let errors = 0, warnings = 0, checked = 0;
  try {
    for (const [sizeName, w, h] of SIZES) for (const [themeName, theme] of THEMES) {
      const ctx = await browser.newContext({ viewport: { width: w, height: h }, reducedMotion: "reduce", deviceScaleFactor: 1, isMobile: w < 768, hasTouch: w < 768 });
      // only our server: no internet, no save helper
      await ctx.route("**/*", r => r.request().url().startsWith(origin) || r.request().url().startsWith("data:") ? r.continue() : r.abort());
      const page = await ctx.newPage();
      let jsErr = [];
      page.on("pageerror", e => jsErr.push(e.message));
      page.on("console", m => { if (m.type() === "error" && !/Failed to load resource|net::ERR_/.test(m.text())) jsErr.push(m.text()); });
      await page.goto(origin + "/report.html#home", { waitUntil: "load" });
      await page.waitForFunction(() => typeof DATA !== "undefined" && DATA, null, { timeout: 20000 });
      const setup = async () => page.evaluate(th => {
        const r = document.documentElement; r.dataset.theme = th; r.classList.toggle("light", /^(homebound|light|paper|frost|blossom)$/.test(th)); r.classList.toggle("ww", /^(resonance|homebound)$/.test(th)); wwBg(); pageBg();
        if (typeof onpSync === "function") onpSync();
        document.querySelectorAll(".modal").forEach(m => { m.hidden = true; m.classList.remove("closing"); }); document.body.classList.remove("noscroll");
      }, theme);
      await setup();
      // the build page: the first resonator with a build card
      const buildHash = await page.evaluate(async () => { location.hash = "#collection"; await new Promise(r => setTimeout(r, 400)); const c = document.querySelector("[data-build]"); return c ? "#build/" + c.dataset.build : ""; });
      const shots = async (name, problems) => {
        const bad = problems.some(p => p.k === "error");
        if (bad || keep) {
          await page.addStyleTag({ content: "[data-chk]{outline:2px solid red!important;outline-offset:1px}" });
          await page.screenshot({ path: path.join(outDir, `${sizeName}-${themeName}-${name}.png`), fullPage: !problems.scope });
          // a close-up of each spot (the first 4)
          let n = 0;
          for (const p of problems.filter(p => p.box).slice(0, 4)) {
            const pad = 40, x = Math.max(0, p.box.x - pad), y = Math.max(0, p.box.y - pad);
            try { await page.screenshot({ path: path.join(outDir, `${sizeName}-${themeName}-${name}-spot${++n}.png`), fullPage: !problems.scope, clip: { x, y, width: Math.min(p.box.x1 - x + pad, 900), height: Math.min(p.box.y1 - y + pad, 500) } }); } catch (e) { }
            p.shot = `${sizeName}-${themeName}-${name}-spot${n}.png`;
          }
        }
        await page.evaluate(() => document.querySelectorAll("[data-chk]").forEach(e => e.removeAttribute("data-chk")));
      };
      const record = (name, problems) => {
        checked++;
        const js = jsErr.splice(0).map(t => ({ k: "error", t: "script error: " + t.slice(0, 300), at: [] }));
        const all = [...js, ...problems];
        all.forEach(p => { if (p.k === "error") errors++; else warnings++; report.push(`[${p.k}] ${sizeName}/${themeName} ${name}: ${p.t}${p.at.length ? "\n    " + p.at.join("\n    ") : ""}`); });
        return all;
      };
      for (const P of PAGES) {
        const hash = P === "BUILD" ? buildHash : P; if (!hash || (only && !hash.includes(only))) continue;
        await page.evaluate(h => { location.hash = h; scrollTo(0, 0); }, hash);
        await page.waitForTimeout(700);
        await setup();
        if (selftest) await page.evaluate(() => { const v = document.querySelector(".view.on .panel") || document.querySelector(".view.on"); v.insertAdjacentHTML("afterbegin", `<div style="position:relative;height:40px"><b style="position:absolute;left:0;top:0">Planted text one</b><b style="position:absolute;left:30px;top:4px">Planted text two</b></div><div style="width:${innerWidth + 200}px;height:4px"></div>`); });
        const probs = record(hash, await page.evaluate(inspect, { scopeSel: "", okSel: OVERLAP_OK.join(",") }));
        await shots(hash.slice(1).replace(/[^a-z0-9]+/gi, "-"), probs);
      }
      for (const [name, open] of POPUPS) {
        if (only && !name.includes(only)) continue;
        await page.evaluate(h => { location.hash = h; }, "#home"); await page.waitForTimeout(300); await setup();
        const ok = await page.evaluate(o => { try { (0, eval)(o); return true; } catch (e) { return String(e); } }, open);
        if (ok !== true) { record("window " + name, [{ k: "warning", t: "couldn't open it: " + ok, at: [] }]); continue; }
        await page.waitForTimeout(600);
        const sel = await page.evaluate(() => { const m = [...document.querySelectorAll(".modal")].find(x => !x.hidden); return m && m.id ? "#" + m.id : ""; });
        if (!sel) { record("window " + name, [{ k: "warning", t: "nothing opened", at: [] }]); continue; }
        const probs = record("window " + name, await page.evaluate(inspect, { scopeSel: sel, okSel: OVERLAP_OK.join(",") }));
        probs.scope = sel;
        await shots("window-" + name, probs);
        await setup();
      }
      await ctx.close();
    }
  } finally { await browser.close(); srv.close(); }
  const head = `Checked ${checked} page views: ${errors} error(s), ${warnings} warning(s).`;
  fs.writeFileSync(path.join(outDir, "report.txt"), head + "\n\n" + report.join("\n") + "\n");
  console.log(report.filter(l => l.startsWith("[error]")).join("\n"));
  console.log("\n" + head + (errors || warnings ? `\nDetails and screenshots: ${path.relative(process.cwd(), outDir)}` : ""));
  if (selftest) { const ok = report.some(l => /Planted text/.test(l)) && report.some(l => /wider than the screen/.test(l)); console.log(ok ? "self-test passed: both planted problems were found" : "SELF-TEST FAILED: a planted problem was missed"); process.exit(ok ? 0 : 1); }
  process.exit(errors ? 1 : 0);
}
main().catch(e => { console.error("check failed: " + e.message); process.exit(2); });
