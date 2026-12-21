#!/usr/bin/env node
// Builds wuwa-pulls.ps1 (the file users run and updates replace) from the sources in src/:
//   src/app.ps1            the PowerShell part; its line "<!-- build:page -->" is where the page goes
//   src/page/index.html    the page's markup; "<!-- build:css -->" and "<!-- build:js -->" are where its style and code go
//   src/page/css/*.css     the style, joined in file-name order
//   src/page/js/*.js       the code, joined in file-name order (one script: every file shares the same scope)
// Sources are LF; the built file is CRLF and ASCII only (Windows PowerShell 5.1 reads a file without a BOM as ANSI).
//
//   node tools/build.js            build wuwa-pulls.ps1
//   node tools/build.js --check    only check that wuwa-pulls.ps1 is up to date with src/ (exit 1 if not)
"use strict";
const fs = require("fs"), path = require("path");

const root = path.resolve(__dirname, "..");
const src = path.join(root, "src");
const out = path.join(root, "wuwa-pulls.ps1");

const read = p => fs.readFileSync(p, "utf8").replace(/\r\n/g, "\n");
const dir = d => fs.readdirSync(d).filter(n => !n.startsWith(".")).sort().map(n => path.join(d, n));
function joinFiles(d, ext) {
  return dir(d).filter(p => p.endsWith(ext)).map(p => {
    const s = read(p);
    if (!s.endsWith("\n")) throw new Error(`${path.relative(root, p)} must end with a newline`);
    return s;
  }).join("");
}
// put `body` where the marker line is (the marker line itself goes)
function fill(text, marker, body, name) {
  const line = marker + "\n", n = text.split(line).length - 1;
  if (n !== 1) throw new Error(`${name}: expected the line ${marker} once, found it ${n} times`);
  return text.replace(line, () => body);
}

function build() {
  let page = read(path.join(src, "page", "index.html"));
  page = fill(page, "<!-- build:css -->", joinFiles(path.join(src, "page", "css"), ".css"), "index.html");
  page = fill(page, "<!-- build:js -->", joinFiles(path.join(src, "page", "js"), ".js"), "index.html");
  // the page sits in a single-quoted here-string: a line starting with '@ would end it early
  const bad = page.split("\n").findIndex(l => l.startsWith("'@"));
  if (bad >= 0) throw new Error(`the page has a line starting with '@ (line ${bad + 1} of the built page): it would end the here-string`);
  const app = fill(read(path.join(src, "app.ps1")), "<!-- build:page -->", page, "app.ps1");
  const ascii = app.search(/[^\x00-\x7f]/);
  if (ascii >= 0) {
    const ln = app.slice(0, ascii).split("\n").length;
    throw new Error(`non-ASCII character on line ${ln} of the built file: use an HTML entity or \\u escape instead`);
  }
  return app.replace(/\n/g, "\r\n");
}

try {
  const built = build();
  if (process.argv.includes("--check")) {
    const cur = fs.existsSync(out) ? fs.readFileSync(out, "utf8") : "";
    if (cur !== built) { console.error("wuwa-pulls.ps1 is out of date: run  node tools/build.js"); process.exit(1); }
    console.log("wuwa-pulls.ps1 is up to date");
  } else {
    fs.writeFileSync(out, built);
    console.log(`built wuwa-pulls.ps1 (${built.split("\r\n").length - 1} lines)`);
  }
} catch (e) {
  console.error("build failed: " + e.message);
  process.exit(1);
}
