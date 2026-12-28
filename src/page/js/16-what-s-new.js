// ================================================================== What's new: shown once after an update, and from the footer or quick search
// each item: [title, text, link, kind]; kind is "new", "imp" (improved) or "fix" (fixed)
const WN_KIND = { new: ["New"], imp: ["Improved"], fix: ["Fixed"] };
const wnSvg = d => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + d + '</svg>';
const WN_ICON = {
  new: wnSvg('<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/><path d="M19 15v4M17 17h4"/>'),
  imp: wnSvg('<path d="m3 17 6-6 4 4 8-8"/><path d="M14 7h7v7"/>'),
  fix: wnSvg('<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.8-3.8a6 6 0 0 1-7.9 7.9l-6.9 6.9a2.1 2.1 0 0 1-3-3l6.9-6.9a6 6 0 0 1 7.9-7.9z"/>')
};
const WHATS_NEW = [
  { v: "1.5.15", items: [
    ["Two themes from the game itself", "Resonance and Homebound use the official site's pictures, colours and moving sound waves. Resonance is what you see if you never picked a theme. The menu at the top right has them all.", "", "new"],
    ["Gacha Hub", "A new app for all your gacha games. If you use it, the name at the top left opens a list to jump between your games. Without it nothing changes here.", "", "new"],
    ["Daily Activity in the Pull Planner", "The 60 Astrite a day is counted for you now. Switch it off if you don't play every day.", "#planner", "imp"],
    ["Pull Planner", "The signature weapon's pity only shows when you're saving for the weapon too.", "#planner", "fix"],
    ["Share your pulls", "Click anyone in Recent Convenes for a picture of that pull: who it was, the pity and how it went. Share, above it, makes one of the whole banner. Copy it or save it.", "#tracker", "new"],
    ["Beginner banners", "Novice, Beginner's Choice and Giveback Convenes show as finished once they've closed, instead of a pity that can't come up any more.", "#tracker", "fix"],
    ["Signing in", "Signing in or out in another tab, or in Gacha Hub, shows here right away.", "", "imp"]
  ] },
  { v: "1.5.14", items: [
    ["Signature weapon in the Pull Planner", "Saving for a resonator and their signature weapon? Pick R1 to R5 next to Goal to see the chance of getting both, with your weapon pity and both kinds of Tides. Each on its own shows the two chances apart.", "#planner", "new"],
    ["This run", "Log the teams you actually bring to the Endstate Matrix, any three characters, and the lineup is rebuilt from who's left. Every Rover shares one Vigor.", "#matrix", "new"],
    ["Furthest you get", "Tell the Matrix how far your runs usually go, and the lineup spreads its teams over that many bosses instead of guessing.", "#matrix", "new"],
    ["Endstate Matrix", "The bosses are cards that cycle on their own until you pick one, and each lineup row is easier to read: the buff on top, the bosses it will likely face with good and bad matchups marked, and the points on the right. Sharper boss pictures too.", "#matrix", "imp"],
    ["New versions on day one", "Anna's builds, teams and stats, and the new echoes and Sonata sets, show up as soon as a version is out, instead of up to a week later.", "#collection", "imp"],
    ["Your next copies", "Anna is ranked now, and a resonator too new to have damage numbers is listed at the bottom instead of left out.", "#planner", "imp"],
    ["Banners", "A new version's banners no longer show as live before the update goes out.", "#home", "fix"],
    ["Pop-up windows", "Escape closes the top one first, and you're back where you were when it closes.", "", "fix"]
  ] },
  { v: "1.5.13", items: [
    ["Echoes menu", "The echo tools have their own menu in the top bar, so Resonators is down to Collection, Teams, the Endstate Matrix and Achievements.", "#echoes", "new"],
    ["Page tabs", "Every page shows the other pages of its menu as tabs under the title, so they're one click away. The Echoes page has a Tuning Simulator tab too.", "#tracker", "new"],
    ["Friends", "The window scrolls as a whole, so the top card no longer gets cut off.", "", "fix"]
  ] },
  { v: "1.5.12", items: [
    ["Endstate Matrix", "A new page under Resonators: this phase's bosses in order with what they resist and what they're weak to, the buffs, and a lineup of your teams for it. Each team plays on until it falls, so the lineup shows which bosses it will likely face. Log your points and mark teams used as you go.", "#matrix", "new"],
    ["Build scores", "Builds now score lower when they're set up wrong: a Sonata set that isn't one of the recommended ones or is broken by one echo, the wrong main echo, or off-guide main stats. A warning sign by the score says what was taken off. Sets whose bonus is the same count as equal.", "#echoes/best", "imp"],
    ["Swap Checker", "Pick the new echo straight from your Bag. Equipping it swaps the two, and Undo puts both back.", "#echoes/swap", "new"],
    ["Bag", "An echo is no longer called better when wearing it would break that resonator's Sonata set.", "#echoes/bag", "fix"],
    ["Icons", "The game's Echo icon on the echo buttons, and icons on every Echoes tab.", "#echoes", "imp"],
    ["Profile card", "The picture at the top is shorter, so a profile fits without scrolling.", "", "imp"]
  ] },
  { v: "1.5.11", items: [
    ["What's new", "This window now shows everything since the version you last saw, grouped by version. Earlier versions, at the bottom, opens the full list.", "", "imp"]
  ] },
  { v: "1.5.10", items: [
    ["Page background", "Pick what shows behind every page: Solid, Blurred art or Colour glow. It can follow the banner that's on now or your own resonator. Click here to choose yours; Solid is the plain look from before.", "bg", "new"],
    ["Build card", "The card and its PNG have the resonator's blurred splash art behind them, and each build page's header takes the colours of their art.", "#collection", "imp"],
    ["More art", "The pop-ups, Coming next and the Convene Simulator have the same blurred art.", "#home", "imp"],
    ["Profile card", "Favourite resonators show their whole portrait and no longer look cut off.", "", "imp"],
    ["Leaderboard", "Bigger switches, Everyone / Friends stays in place on the right, and Builds / Echoes slides between the two.", "#leaderboard", "imp"],
    ["Transducer", "The Afterglow Coral tiles have icons.", "#echoes/td", "imp"],
    ["Edit card", "No more empty space to scroll at the bottom, the Splash art pictures are no longer squashed, and its switch is bigger.", "", "fix"]
  ] },
  { v: "1.5.9", items: [
    ["Resonator and weapon pop-ups", "Point at a resonator to see their art, role, weapon, echoes and the date of your last copy. Weapons have the same new look.", "#collection", "imp"],
    ["Build tips in the pop-ups", "Resonators you haven't built yet show a good weapon (one you already have, when there is one) and the Sonata set to farm. Ones that aren't out yet show their version and banner dates.", "#collection", "new"],
    ["Tall pop-ups", "They no longer run off the bottom of the window.", "", "fix"]
  ] },
  { v: "1.5.8", items: [
    ["Lunite Subscription", "A card of its own under Right now, with the days left and the date it renews or ends. Click it to change it in your Inventory.", "#home", "imp"],
    ["Bag", "The resonators an echo suits are lined up in rows, with the comparison under each name and the grades on the right.", "#echoes/bag", "imp"],
    ["Top bar", "Your profile picture no longer blinks when you click a banner in the Pull Tracker.", "#tracker", "fix"]
  ] },
  { v: "1.5.7", items: [
    ["Big art everywhere", "Posters and splash art of every resonator: the banners on now, What to pull next and Coming next are art cards, and the build page has splash art in its header.", "#home", "new"],
    ["Art viewer", "Click a poster in Coming next, a favourite on a profile card or the button on a build page to see the art full screen. The arrow keys go through everyone.", "", "new"],
    ["Splash art on your profile card", "Pick a resonator's splash art as your background in Edit card.", "", "new"],
    ["Convene Simulator", "A 5-star fills the screen with its art before the cards turn over. A switch turns it off.", "#extras/sim", "new"],
    ["WuWa Wrapped", "The cover shows your most pulled 5-star resonator of the year, and so does the picture you save.", "#extras/wrap", "new"],
    ["Coming next", "A new version's resonators are split by phase, with the expected dates, the weapon and the expected reruns.", "#home", "imp"],
    ["Phase II banners", "Some older Phase II banners were listed in Phase I.", "", "fix"]
  ] },
  { v: "1.5.6", items: [
    ["Coming next", "Shows the day the new version starts once the official notice gives it. Click a version to see its new resonators and weapons.", "#home", "imp"],
    ["Coming next pictures", "Announced resonators and weapons show their pictures again.", "#home", "fix"],
    ["What to pull next", "\"Save for\" no longer lists upcoming weapons as if they were resonators.", "#planner", "fix"]
  ] },
  { v: "1.5.5", items: [
    ["Recommendations checklist", "The top of Recommendations shows what's done on a build and what's left. Click one to jump to it. Tips hide once there's nothing left to do.", "", "new"],
    ["Finished builds in Collection", "A green tick on the Build badge marks builds with everything done. Stat goals don't count towards it.", "#collection", "new"],
    ["Resonance Chain and skill icons", "The build card and the Resonance Chain window show the game's own icons. Point at one in the window for its full name and effect.", "", "new"],
    ["Bag", "Each echo says whether it beats what a resonator wears now, or fills an empty slot. A levelled echo is now suggested over one that isn't levelled yet.", "#echoes/bag", "imp"],
    ["Weapon tips", "They say when you don't own the best weapon, or who is using it.", "", "imp"]
  ] },
  { v: "1.5.4", items: [
    ["Profile cards", "Click a friend to see their card: their namecard and title, favourite resonators, best builds and echoes, birthday and how long you've been friends. Make yours with Edit card, or open it from Your card in the profile menu. Your UID only shows if you switch it on.", "", "new"],
    ["Titles with their game effects", "Animated titles play their effects from the game, like the purple lightning on Lightning in Prism. They download once, the first time the app runs.", "", "new"],
    ["Skill tree icons", "The skill tree on each build uses the game's icons, with each skill's name when you point at it, plus Outro Skill and Tune Break.", "", "new"],
    ["Collection filters", "Filter resonators by element and by 4 or 5 stars. Edit shows the same big portrait cards.", "#collection", "imp"],
    ["New pulls show sooner", "After a run, your new pulls show right away; banners, build guides and pictures are checked afterwards.", "#tracker", "imp"],
    ["Profile menu", "Shows who you are at the top, then Your card, Settings and Sign out. The profile list only shows when this PC has more than one profile.", "", "imp"],
    ["Friends", "Each friend's namecard shows in their row, and the list says when it's checking their builds.", "", "imp"],
    ["Saved status", "Inventory shows a green tick when your changes are saved, and turns amber once you've pulled since your last update.", "#collection", "imp"],
    ["Item pictures", "Lunite Subscription and Astrites show their game pictures on Home, in the Planner and in Inventory.", "#home", "imp"],
    ["Element icons", "The icon on a selected element pill no longer goes blank.", "#collection", "fix"],
    ["Dropdowns in windows", "Dropdowns near the bottom of a window open upwards instead of being cut off.", "", "fix"],
  ] },
  { v: "1.5.3", items: [
    ["Set Resonance Chains directly", "In Collection, press Edit and click a resonator: pick Not owned or S0 to S6, like the game's Resonance Chain screen, with each chain's name and effect. No more counting copies. Weapons work the same way with R1 to R5, plus spare copies. Extra copies past S6 from your pulls are kept.", "#collection", "new"],
    ["Resonance Chain on the build page", "Each build shows the same S0 to S6 steps under the name, so you can change their chain without leaving the page. The advice and damage there count it.", "", "new"],
    ["Rover like in game", "Everyone starts with Rover (Spectro); Havoc, Aero and Electro unlock in the story, so add the ones you have in Collection. If you already had them, they're kept.", "#collection", "imp"],
  ] },
  { v: "1.5.2", items: [
    ["Echo Plan", "The game's Echo Management, in the app: which echoes to lock or discard as they drop, set by set, with each main stat's Discard and Lock buttons like in game. Everyone starts on Nova's plan and code; edit it to make it yours, and the \u201c?\u201d says where to find your code in game.", "#echoes/plan", "new"],
    ["Leaderboard in columns", "Best builds line up in columns with a header: rank, resonator, echoes, grade, score and CV. The score stands out the most, and your own rows are tinted when friends are in the list.", "#leaderboard", "imp"],
    ["Filters in one bar", "Rank by, Show and Rarity sit together in one bar above each list, with a divider between them.", "#echoes/best", "imp"],
    ["Echo cards", "Pointing at an echo on a build shows the substats that resonator wants highlighted like on Collection's echo cards, and Mythic or Divine echoes glow like their Best Echoes card.", "#echoes/best", "imp"],
    ["Luck Rating explained", "Point at or tap any Luck Rating meter to see what it means.", "#tracker", "imp"],
    ["Tune button", "The echo simulator's Tune button shows the Premium Tuner, and it spins while tuning.", "", "imp"],
    ["Free selector", "The Giveback Event Convene's free pick shows pity 1, even when added by hand, and no longer counts as luck: not in its Luck Rating, achievements or your year in review.", "#tracker", "fix"],
    ["Aurora theme", "Menus, tooltips and windows are solid instead of see-through.", "", "fix"],
    ["Small fixes", "The Remove friend menu opens upward when there's no room below, and the \u2715 on messages sits in the corner again.", "", "fix"],
  ] },
  { v: "1.5.1", items: [
    ["Import pull history", "Used another pull tracker? Import its export (a .json file) from Home or Settings \u203a Backup, or drop it anywhere on the page. It brings back pulls older than the 6 months the game keeps, and works even before the game is open.", "", "new"],
    ["Exports found where you saved them", "run-wuwa.bat now also finds an export in your Downloads folder or the folder around the app, even if the browser renamed it. It isn't moved, and isn't imported twice.", "", "imp"],
    ["Pictures in one download", "A new install gets every portrait, icon and build guide in one download (about 35 MB) from the app's own GitHub page, so a site being down doesn't leave it without pictures. The size is shown while it downloads.", "", "imp"],
    ["Ready without pulls", "With no pulls yet, the page still gets its pictures and banners, and says how to get your pulls.", "#home", "imp"],
    ["Transducer cost", "The Transducer list shows the cost with the Transducer's picture, like 1 and the icon, instead of 1\u00d7.", "#echoes/td", "imp"],
    ["Confirm windows", "Windows like Clear build and Restore backup no longer show an empty box meant for typing delete.", "", "fix"],
  ] },
  { v: "1.5.0", items: [
    ["Friends", "Sign in with Google (it's optional) and add friends by their username. Only the builds you choose are shared, and only with friends you've accepted. Find it under Community \u203a Friends.", "", "new"],
    ["Leaderboard", "Your best builds and rarest echoes ranked together with your friends'. Switch between Everyone and Friends. The Echoes page still shows only yours.", "#leaderboard", "new"],
    ["Settings", "Profile menu \u203a Settings: your avatar, name and theme, your Google account, what you share, the profiles on this PC and backups, all in one window. The pen on your avatar picks a new one.", "", "new"],
    ["A tidier top bar", "Four links instead of eight: Home, Convene, Resonators and Community. Each opens a menu of its pages with a line about each, and the search box has more room.", "", "imp"],
    ["Messages that get out of the way", "Status messages appear in the top-right corner and leave by themselves, with a line showing when. Point at one to keep it.", "", "imp"],
  ] },
  { v: "1.4.6", items: [
    ["Save to PC in every browser", "Your builds, Collection edits, plans and settings are saved to the wuwa-data folder in Firefox too, and Chrome and Edge no longer ask you to pick the folder. A small helper does it: run-wuwa.bat starts it hidden, and it stops by itself a few minutes after you close the page.", "", "new"],
    ["Rarity pill lined up", "In Best Builds, the hover card's rarity pill starts at the left edge like the stats under it.", "#echoes", "fix"],
  ] },
  { v: "1.4.5", items: [
    ["Save to PC works the first time", "Picking the wuwa-data folder on a new install no longer shows an \"Unexpected end of JSON input\" error. Before, it only started saving after the page was opened again.", "", "fix"],
  ] },
  { v: "1.4.4", items: [
    ["Featured banners, one at a time", "The Tracker's Featured Resonator and Featured Weapon cards show each featured unit by itself, taking turns every few seconds, with each weapon next to the resonator it's made for. Hover to pause, or click the dots to pick one.", "#tracker", "new"],
    ["Fits laptop screens", "Pages use the width of a laptop screen instead of a narrow strip in the middle, and the top bar no longer pushes the profile button off the edge.", "", "fix"],
  ] },
  { v: "1.4.3", items: [
    ["Suits: only who uses the set", "In the Bag, Suits now lists only resonators whose build or build guide uses the echo's Sonata set, and the grade under each echo follows the same rule.", "#echoes/bag", "imp"],
    ["Wrapped shows its numbers right away", "Opening WuWa Wrapped the first time no longer leaves its numbers at 0 until you switch years.", "#extras/wrap", "fix"],
    ["Free selector pulls count as free", "The Giveback Event Convene (the free 5\u2726 selector) no longer adds Astrites to your totals, and its banner skips the pity countdowns that don't apply to it.", "#tracker", "fix"],
    ["Novice Convene hard pity", "Its \"pulls until hard pity\" now counts down from 50, its real limit.", "#tracker", "fix"],
  ] },
  { v: "1.4.2", items: [
    ["Iuno's build, checked again", "Her weapons, Sonata sets, main stats, substats, skill order and stat goals now follow a second guide: Energy Regen first until 125%, Crown of Valor with any of four 2-piece sets, and the always-available weapons ranked too.", "#build/iuno"],
    ["Equally good sets", "Sonata sets rated the same now count as equally good, and up to six options are listed.", ""],
    ["Screenshot, paste, repeat", "On a build page, each Ctrl+V goes to the next echo slot: paste all five, check them, then Save all. Enter saves the one on screen, and \"Save right away when sure\" saves clean reads without waiting.", ""],
    ["Echoes below +25 read right", "The flat ATK or HP under the main stat is no longer taken for a substat on lower-level echoes, and numbers like 2,280 are read correctly.", ""],
    ["Extras", "WuWa Wrapped (your year in pulls, with a picture to share), a Convene Simulator with the real odds, and Achievements.", "#extras"],
    ["Luck against other players", "The Tracker's 5\u2726 Luck Rating says how many players you're luckier than, from the official odds.", "#tracker"],
    ["Echoes from screenshots", "Paste a screenshot of an echo (Ctrl+V), drop it or pick it: its stats are read for you, you check them, then save it to the Bag or a build.", "#echoes/bag"],
    ["Compare builds", "Two builds side by side, or one build now against a setup you saved before changing its echoes (with the damage difference). On a build page, or right-click a resonator.", ""],
    ["Right-click menu", "Right-click a resonator or weapon picture: open their build, their teams, compare, find it in Collection or copy the name. Shift + right-click gives the browser's menu.", ""],
    ["Pity bar", "Each banner card on the Tracker shows where you are on the way to 80, with the soft-pity stretch shaded. Point at the card for the odds of your next pull and ten-pull.", "#tracker"],
    ["Hover cards", "Point at any resonator, weapon or echo to see who or what it is: chain, weapon, echo grade, stats and substats.", ""],
    ["Quick search", "Press Ctrl+K (or /) anywhere to jump to a page, a resonator's build or a weapon.", ""],
    ["What to pull next", "Your next copies ranked by the damage they add, supports by what they do for the team.", "#planner"],
    ["Echoes", "A Bag for echoes you aren't wearing, the Transducer, the Swap Finder, and an Echoes menu in the top bar.", "#echoes"],
    ["Rover, one element at a time", "Each Rover element has its own Resonance Chain in the Collection.", "#collection"],
    ["Teams and banners", "Filter Your teams by resonator, and hover a banner on the Tracker to see who's on it.", "#teams"],
    ["Better on phones", "Pages fit small screens: tabs, tables and cards no longer run off the side.", ""]
  ] }
];
const wnCmp = (a, b) => { const x = String(a).split("."), y = String(b).split("."); for (let i = 0; i < 3; i++) { const d = num(x[i]) - num(y[i]); if (d) return d; } return 0; };
// n: how many versions to show; the rest wait behind "Earlier versions"
function wnHtml(n) {
  let i = 0;
  const item = ([t, d, h, k]) => `<${h ? `a href="${h === "bg" ? "#" : h}"${h === "bg" ? " data-wnbg" : ""}` : "div"} class="wn-it${WN_KIND[k] ? " k-" + k : ""}" style="--i:${Math.min(i++, 12)}">${WN_KIND[k] ? `<span class="wn-ic">${WN_ICON[k]}</span><span><span class="wn-h"><b>${esc(t)}</b><span class="wn-tag">${WN_KIND[k][0]}</span></span>` : `<span class="wn-ic">${WN_ICON.imp}</span><span><b>${esc(t)}</b>`}<small>${esc(d)}</small></span>${h ? `<svg class="wn-go" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 6 6 6-6 6"/></svg>` : ""}</${h ? "a" : "div"}>`;
  return WHATS_NEW.slice(0, n).map((W, j) => `${n > 1 ? `<h3 class="wn-ver" data-wnv="${j}">${esc(W.v)}</h3>` : ""}<div class="wn-list">${W.items.map(item).join("")}</div>`).join("");
}
function wnOpen(n = 1) {
  const W = WHATS_NEW[0];
  $("wnHead").innerHTML = `What's new${n > 1 ? "" : ` <span class="wn-v">${esc(W.v)}</span>`}`;
  $("wnBody").innerHTML = `<div id="wnAll">${wnHtml(n)}</div>
    <div class="wn-foot">${n < WHATS_NEW.length ? `<button class="btn-sm" type="button" data-wnall="${n}">Earlier versions</button>` : ""}<button class="btn-pri" type="button" data-close>Got it</button></div>`;
  const m = modalOpen("wnModal");
  store.set("wuwa.seenVer", W.v);
  setTimeout(() => { const b = m.querySelector(".wn-foot .btn-pri"); if (b) b.focus({ preventScroll: true }); }, 0);
}
function wnClose() { modalClose("wnModal"); }
$("wnModal").addEventListener("click", e => {
  const al = e.target.closest("[data-wnall]");
  if (al) {   // the rest of the list, from where the shown part ended
    const n = +al.dataset.wnall; al.remove(); $("wnHead").textContent = "What's new"; $("wnAll").innerHTML = wnHtml(WHATS_NEW.length);
    const h = $("wnAll").querySelector(`[data-wnv="${n}"]`); if (h) h.scrollIntoView({ block: "start", behavior: REDUCED ? "auto" : "smooth" });
    return;
  }
  const bg = e.target.closest("[data-wnbg]");
  if (bg) { e.preventDefault(); wnClose(); openProfiles(); $("stBg").scrollIntoView({ block: "center" }); return; }
  if (e.target === $("wnModal") || e.target.closest("[data-close]") || e.target.closest("a.wn-it")) wnClose();
});
document.addEventListener("click", e => { if (e.target.closest("[data-wn]")) { e.preventDefault(); wnOpen(); } });
// once per version, a moment after the page opens, with everything since the version you last saw (ten at most); someone opening the app for the first time sees the welcome instead
setTimeout(() => {
  const seen = store.get("wuwa.seenVer");
  if (seen === WHATS_NEW[0].v) return;
  if (!seen && !pools.length && !Object.keys(BUILDS).length) { store.set("wuwa.seenVer", WHATS_NEW[0].v); return; }
  wnOpen(seen ? Math.min(10, Math.max(1, WHATS_NEW.filter(W => wnCmp(W.v, seen) > 0).length)) : 1);
}, 900);
