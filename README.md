# WuWa Companion

A free companion app for **Wuthering Waves** that runs on your own PC. It reads your Convene history straight from the game and gives you:

- **Home**: the banners on now, your pity and chance, your Astrites, Lunite and how many pulls they make, what to pull next (or what to save for) judged for your account, what's coming next, a to-do list (unused codes, Coral purchases, who to build next) and your account at a glance
- **Pull Tracker**: every pull on every banner, pity (with a bar showing how close soft pity is), 50/50 record and luck stats, including how many players you were luckier than
- **Pull Planner**: your chance to get the featured 5-star with what you've saved (including Tides bought with Coral), your resonators ranked by how much more damage their next copy does, plus redemption codes
- **Collection**: the resonators and weapons you own, with resonance chains and ranks, and an Inventory for your Astrites, Lunite, Tides and Coral
- **Build editor**: echoes, weapon and skill tree for each character, with tips and a shareable build card picture. Compare two builds side by side, or a build now against a setup you saved before changing its echoes
- **Echoes**: a Swap Checker that compares two echoes and equips the better one, a Swap Finder for echoes worth trading between resonators, a Bag for echoes nobody is wearing, echoes read from screenshots (paste, drop or pick them, check, then save), the Transducer's best reroll and its odds, leaderboards of your rarest echoes and best-built characters, echo grades and rarity, a tuning simulator, and an Echo Plan: the game's Echo Management (which echoes to lock or discard as they drop), with a ready-made plan and its share code
- **Teams**: the teams you can make right now and who to focus on next
- **Endstate Matrix**: this phase's bosses in order with what they resist and are weak to, the buffs, and which of your teams to send in, each playing on until it falls
- **Simulators and more**: a Convene simulator with the real odds, WuWa Wrapped (your year in pulls, as a picture to share), share pictures of a banner or a single pull, and achievements
- **Friends** (optional): sign in with Google, add friends by username, share the builds you pick, and see your builds and echoes ranked with theirs on the Leaderboard
- **Everywhere**: point at a resonator, weapon or echo for its card, right-click a picture for shortcuts, and press Ctrl+K to search the whole app
- **Reset timers**: daily, weekly, Tower of Adversity, Whimpering Wastes and Endstate Matrix

Your pulls and settings stay on your PC. Signing in is optional and only used to compare builds with friends: see [What gets shared](#what-gets-shared).

## Install

1. Download **WuWa-Companion.zip** from the [latest release](https://github.com/spiritnova/wuwa-companion/releases/latest).
2. Unzip it anywhere (for example your Desktop).
3. In the game, open **Convene**, then **History**, and leave it open.
4. Double-click **run-wuwa.bat**. Your pulls are fetched and the app opens in your browser.

The first run also downloads about 90 MB of pictures and game data (portraits, posters, splash art, icons, build guides), once, from this GitHub page. After that only new characters are downloaded.

Run `run-wuwa.bat` again whenever you want your newest pulls.

If Windows says "Windows protected your PC", click **More info**, then **Run anyway**. That shows up for any downloaded .bat file.

Works on Windows 10 and 11, in any browser (Chrome, Edge, Firefox and others).

## Update

When a new version is out, the Home page tells you. Click **Update now**: the new version is downloaded and installed, and the page reloads by itself. Everything in the `wuwa-data` folder (your pulls, builds and settings) is kept.

The first time, your browser asks whether to open WuWa Companion. Allow it, and tick "Always allow" so it doesn't ask again.

If the button doesn't work, close the page and double-click **update-wuwa.bat**, which does the same. You can also download the new zip and copy its files over your old folder. Don't delete `wuwa-data`.

## Your data

- Pulls are saved in `wuwa-data\<UID>.json`. The game only keeps about 6 months of history, but everything fetched once stays saved here.
- Builds, Collection edits, plans and settings are kept by the browser and also saved to `wuwa-data\saved.js` on your PC, so clearing the browser loses nothing. A small helper does the saving: `run-wuwa.bat` starts it hidden, and it stops by itself a few minutes after you close the page. Opened the page another way? Click **Save to PC** in the top bar. The first time, your browser asks whether to open WuWa Companion: allow it.
- **Profiles** (profile menu > Settings > Profiles) let several players share one PC. Each profile is linked to a UID.
- **Settings > Backup > Download backup** saves everything in one file, to move to another PC.
- Used another pull tracker? Click **Import pull history** on Home (or in Settings > Backup), or drop its export (a .json file) on the page, to bring back pulls older than the game's 6 months. Works with the pulls export from wuwatracker.com. An export saved in your Downloads folder or next to `run-wuwa.bat` is also found on the next run.

## What gets shared

Signing in is optional. If you never sign in, nothing leaves your PC.

When you sign in (Community > Friends, with Google), this is kept online:

- **From Google**: your account ID, email address, name and picture, used only to sign you in. Your email is never shown to anyone.
- **Your profile**: the username, display name and avatar you pick. People you've sent or received a friend request from can see it.
- **Your friends**: who you've sent requests to and who you're friends with.
- **Builds you share**: each shared character's echoes, stats and weapon. You choose which builds are shared, and only friends you've accepted can see them.

Your pull history, Collection, plans and settings are never uploaded. Your UID is only uploaded if you turn it on for your friend card. It's stored on Supabase (the database) and Vercel (the sign-in website), and nothing is sold or used for ads.

To remove it all, open **Settings > Privacy & Data > Delete my online data**. The copy on your PC stays. The full [privacy page](https://wuwa-companion-web.vercel.app/privacy) says the same.

## If the game isn't found

The game folder is found automatically and remembered. If it isn't found, open `run-wuwa.bat` in Notepad and add your game folder to the end of the PowerShell line, for example:

```
-GamePath "D:\Games\Wuthering Waves"
```

## Something wrong?

[Open an issue](https://github.com/spiritnova/wuwa-companion/issues) and say what happened. It helps a lot to include:

1. **Debug info**: click **Copy debug info** at the bottom of the page and paste it into the issue. It has the app version, your browser and any recent errors on the page. No UID or login links.
2. **The log**: attach the newest file from the `wuwa-data\logs` folder. Every run of `run-wuwa.bat` is written there, one file per day. Old files delete themselves after 14 days. Your login link and Windows user name are left out, but your UID is in it.

## Working on the code

`wuwa-pulls.ps1` is built from the `src` folder: the PowerShell part is `src/app.ps1`, and the page is `src/page` (its markup in `index.html`, its style in `css`, its code in `js`, each joined in file-name order). Edit those, then run `node tools/build.js` (Node.js is only needed to build, not to use the app). `node tools/build.js --check` tells you if `wuwa-pulls.ps1` is out of date.

## Credits

Data comes from the game's own Convene History, the [official Wuthering Waves site](https://wutheringwaves.kurogames.com/en/main/news/), [game8.co](https://game8.co/games/Wuthering-Waves), the [Wuthering Waves fandom wiki](https://wutheringwaves.fandom.com/), [encore.moe](https://encore.moe/), [prydwen.gg](https://www.prydwen.gg/wuthering-waves/characters) (simulated damage at each Resonance Chain level, version 3.8) and [wuwatracker.com](https://wuwatracker.com/) (portraits). Echo screenshots are read on your PC with [Tesseract.js](https://github.com/naptha/tesseract.js). The page footer lists exactly what comes from where.

WuWa Companion is a fan project and isn't affiliated with Kuro Games. Wuthering Waves and the game's pictures, names and data belong to Kuro Games.

## License

All rights reserved. You're welcome to download and use the app, but the code may not be copied, changed, shared or reused without permission. See [LICENSE](LICENSE).
