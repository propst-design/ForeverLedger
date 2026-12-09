# Changelog

## 3.3.5

- **HUD — Party & Raid Leader Crown Badge** (`Modules/HUD.lua`):
  - Added an Obsidian & Gold Party/Raid Leader crown badge (`ForeverLedgerUF_playerLeader`, top-left above the Player frame matching the PvP pill on the top-right; and `ForeverLedgerUF_targetLeader`, top-right above the Target frame) using Blizzard's leader crown atlas (`UI-HUD-UnitFrame-Player-Group-LeaderIcon`) with classic `UI-Group-LeaderIcon` fallback.
  - Updates live on `PARTY_LEADER_CHANGED`, `GROUP_ROSTER_UPDATE`, `GROUP_JOINED`, `GROUP_LEFT`, and `PLAYER_TARGET_CHANGED`, stays secret-value safe in combat, syncs with OOC fade, and hides cleanly when HUD is disabled.

## 3.3.4

- **HUD — Pet & Summoned Demon Health Numbers** (`Modules/HUD.lua`):
  - Upgraded the Obsidian & Gold Pet unit frame health bar to display full health numbers (not just `%`), following your HUD **Health numbers** mode (`Both` / `Cur / Max` / `Percent` / `Current` / `Off`) and number format (`Short` / `Exact`) alongside Player and Target, with single-line clipping and full secret-value safety in combat.

## 3.3.3

- **Talents — Complete Wowhead WoW: Forever Warlock Build Library (22 Warlock Templates / 85 Total)** (`talent-builds.json`, `TalentData.lua`):
  - Imported every published level-60 Wowhead WoW: Forever Warlock talent build across all three spec guides (Affliction, Demonology, Destruction) and leveling guides, decoded directly from Wowhead's Forever talent calculator strings and verified point-for-point against the live Forever talent grid:
  - **PvP (10):** *Affliction SM / SL* (`30/21/0`), *Affliction SM / Ruin PvP* (`29/0/22`), *Affliction Wrack PvP* (`31/7/13`), *Demonic Pact / Affliction* (`20/31/0`), *Demonic Pact / Shadowburn* (`7/33/11`), *Demo Tri-Spec PvP* (`16/24/11`), *SL / Conflagrate PvP* (`0/21/30`), *SL / Conflag (Grim Reach)* (`7/21/23`), *Fel Domination / Destro* (`0/16/35`), *CoEx / Destruction PvP* (`18/0/33`).
  - **PvE Raid & Dungeon (8):** *Affliction Wrack Raid* (`35/11/5`), *Affliction SM / Ruin* (`30/0/21`), *Demo Fire Raid (Pact)* (`2/31/18`), *Demo Shadow Raid (Pact)* (`2/31/18`), *Destro Sayaad Raid* (`14/4/33`), *Destro No-Demo Raid* (`18/0/33`), *Destro Imp Raid* (`14/6/31`), *Destro Demonic Sacrifice* (`7/11/33`).
  - **Leveling (4):** *Drain-Tank Leveling* (`41/7/3`), *Demonology Leveling* (`20/31/0`), *Destro Solo Leveling* (`22/6/23`), *Destro Dungeon Leveling* (`17/3/31`).

## 3.3.2

- **HUD — Pet & Summoned Demon Resource Numbers** (`Modules/HUD.lua`):
  - Added live resource numbers (Mana, Focus, Energy) to the Obsidian & Gold Pet unit frame, following your HUD **Resource numbers** mode (`Both` / `Cur / Max` / `Percent` / `Current` / `Off`) and number style (`Short` / `Exact`), with full secret-value safety in combat.
  - Expanded the pet frame slightly (`156 × 46`, `12px` power bar, `38px` square portrait) so pet/demon resource numbers sit cleanly centered with no clipping, added `PET_BAR_UPDATE` refresh handling, and cleared text cleanly when a unit has `0` max power.

## 3.3.1

- **Talents — Published WoW: Forever PvP Meta Cross-Check (71 Spec Templates, 36 PvP)** (`talent-builds.json`, `TalentData.lua`):
  - Cross-checked PvP templates against published WoW: Forever PvP guides and meta splits (Timesaver, Mobalytics, ConquestCapped, AOTC, and community planners), expanding to **71 validated 51-point templates** (**36 PvP** + **35 PvE/Leveling**).
  - Updated **Warrior** to published `35/16/0` Arms BG (*Bloodthrill* + *Piercing Howl*) and `35/11/5` Arms/Iron Will solo-queue (keeping *Piercing Howl* + *Iron Will*); **Paladin** Ret PvP to `0/19/32` (*Templar's Bulwark* + *Swift Judgement* + *Unsealed Wrath*); **Mage** Elemental Shatter to `0/21/30` (*Blast Wave* + *Heating Up* + *Cold Snap*) and added `21/0/30` *PoM-Frost Shatter*; **Rogue** added `16/7/28` *CB / Hemo / Prep*; **Priest** added `26/3/22` *Penance / Silence Hybrid* and aligned Disc BG Healer to `35/16/0` (*Holy Nova* + *Blessed Recovery*); **Hunter** aligned MM/Surv to `0/33/18` and added `0/40/11` *Lone Wolf BG Sniper*; **Shaman** added `0/27/24` *Enh / Nature's Swiftness*; **Druid** aligned Balance/Resto FC to `21/0/30` and upgraded *Restokin* to `31/0/20` (*Moonkin Form* + *Swiftmend*).

## 3.3.0

- **Talents — 66 Spec Templates (31 PvP + 35 PvE/Leveling) & Category Filters** (`talent-builds.json`, `build-talents.js`, `TalentData.lua`, `Modules/Talents.lua`):
  - Expanded curated spec templates from 29 to **66** across all 9 WoW: Forever classes (7–8 templates per class), adding **31 dedicated PvP templates** (Battlegrounds, World PvP, 1v1 Burst, PvP Healers, and WSG Flag Carriers) alongside additional PvE/Tank/Hybrid/Farming templates (*Fury-Prot*, *Frost AoE Farm*, *Combat Daggers*, *Lone Wolf Marksman*, *Smite/Penance DPS*, *Shockadin*, *Enhancement Earth Tank*).
  - Upgraded every template to a mathematically validated, full **51-point** build matching its exact tree split, 5-points-per-tier unlocks, and prerequisite arrows so loading any template populates a complete, legal 3-tree build.
  - Added an **All / PvP / PvE / Leveling** filter bar with live counts, color-coded role badges (`[PvP]`, `[PvE]`, `[Tank]`, `[Heal]`, `[Lvl]`), **right-click to instant-load** directly from template buttons, a **Load** button right on the selected template card, and `/talents [class] [pvp|pve|leveling]` slash filtering.
  - Synced Druid Balance talent names (`Starlight Wrath`, `Moon and Stars`, `Dreamstate`, and 2-rank `Improved Starfire`) across `talent-trees.json`, `talent-priority.json`, and `talent-builds.json` to match live WoW: Forever trees.

## 3.2.1

- **Towns — Profession Trainers Fix & Live Discovery** (`build-services.js`, `ServicesData.lua`, `Modules/Services.lua`):
  - Imported Questie's curated `ProfessionTrainers` NPC IDs and ranked profession titles so trainers missing `npcFlags = 16` in QuestieDB (including Shen'dralas Leatherworking/Tailoring, Riverglades Expert Enchanter, Darkshore Fishing, Dustwallow Engineering/Cooking/Weaponsmith, Dalaran Chef, and Zephras Artisan Armorsmith) are properly listed as trainers.
  - Split the **Trainers** group into dedicated **Profession Trainers** (with profession badges like `ALCHEMY`, `BLACKSMITH`, `TAILORING`, `FISHING`) and **Class Trainers** sections, normalized `playerProfSet()` for Forever's prefixed skill names (fixing `My Prof` and `For Your Character` matching), and expanded `PROF_MATCH` (`medic`, `fisher`, `weapon crafter`, `armor crafter`).
  - Added passive live discovery (`TRAINER_SHOW`, `MERCHANT_SHOW`, `BANKFRAME_OPENED`, `AUCTION_HOUSE_SHOW`, `TAXIMAP_OPENED`): visiting any brand-new WoW: Forever trainer or service NPC not yet in QuestieDB automatically records/promotes them in `Towns` permanently.

## 3.2.0

- **Towns & Services — Find Nearest, Transport & Quartermasters** (`Modules/Services.lua`):
  - Added a 1-click **Find Nearest** bar (**Nearest Repair**, **Nearest Mail**, **Nearest Bank/AH**, **Nearest Flight**, **My Class**, **My Prof**) that checks your current zone by distance first and then traverses neighboring zones (including boats, zeppelins, and Forever routes), jumping to and pinning the closest match.
  - Added **Transport & Travel** cards inside each zone showing boats, zeppelins, trams, and portals (including Forever's Zephras Isle and Riverglades routes) with one-click **Pin**.
  - Added `QUARTERMASTER`, `REAGENTS`, and `BAGS` role tags so reputation/supply quartermasters and specialty merchants stand out immediately.
- **Quests — Where to Level Next** (`Modules/Quests.lua`):
  - Added a Forever 44-zone leveling bracket guide showing the best zones for your level, quests already in your log, nearby Forever dungeons in bracket, and a 1-click **Towns** button to jump straight to that zone's services.
- **Characters — Cross-Alt Cooldowns & Lockouts** (`Modules/Characters.lua`):
  - Tracks long profession cooldowns (*Mooncloth*, *Transmute*, *Salt Shaker*, *Snowmaster 9000*) and active raid/dungeon lockouts (`GetSavedInstanceInfo`) across every character on the account, with a **Next moves** alert when an alt's craft cooldown comes ready.
- **Endgame — Dungeon Keys & Raid Consumables Check** (`Modules/Endgame.lua`):
  - Scans your bags at 50+ for major dungeon/raid keys (*Drakefire Amulet*, *Seal of Ascension*, *Shadowforge Key*, *Skeleton Key*, *Key to the City*, *Crescent Key*) and at 55+ for class-aware raid consumables (healing/mana potions, bandages, flasks/elixirs, protection potions, food/water, and class reagents).
- **Gold — What's Eating Your Bags & Stale Quest Items** (`Modules/Gold.lua`):
  - Added a category-by-category bag slot breakdown (Trade Goods, Consumables, Gear, Quest Items, Grey Junk) plus a **Stale Quest Item** check flagging quest items not referenced by any active quest objective.
- **To-Do — Shopping & Farming Progress Bars** (`Ledger.lua`):
  - Any To-Do note with a quantity (e.g. `Runecloth x60`, `40x Silk Cloth`, `!Arcanite Bar x12`) now renders a live progress bar counting your bags (and bank/alts via `Syndicator` when installed), turning green when ready.

## 3.1.0

- **Towns & Services Directory** (`Modules/Services.lua`, `ServicesData.lua`, `/town`, `/services`):
  - Added a new **Towns** tab under **World** showing available services, vendors, class & profession trainers, repair NPCs, flight masters, innkeepers, bankers, auctioneers, stable masters, battlemasters, guild/tabard NPCs, barbers/transmogrifiers, mailboxes, and forges/anvils across all 50 WoW: Forever zones and capital cities (including Zephras Isle, Riverglades, Mount Hyjal, and Shen'dralas).
  - Automatically detects your current zone and settlement/district (with a **Here** button and **All Zones** browser grouped by Forever Zones, Capital Cities, Kalimdor, and Eastern Kingdoms).
  - Includes settlement/district filter pills, category filters (**All**, **Core**, **Trainers**, **Repair**, **Vendors**, **Forge/Mail**), a **Friendly only / All factions** footer toggle, and global search across all towns, zones, NPCs, and services.
  - Highlights trainers matching your character's class and learned professions at the top (**For Your Character**), and provides one-click **Pin** buttons to drop native map waypoints (and TomTom waypoints if installed) without combat taint.
  - Hybrid data model: instant 0 ms load from bundled `ServicesData.lua` plus an optional non-blocking background overlay from live `QuestieDB` (`NpcDB`) whenever it is installed.

## 3.0.5

- **HUD Target Frame Aura Alignment in Combat** (`Modules/HUD.lua`):
  - Only defer `TargetFrame.AuraContainer` re-anchoring during `InCombatLockdown()` when the container actually reports protected (`isProtected()` now checks both return values of `IsProtected()`), so unprotected target buffs/debuffs stay cleanly aligned below the Obsidian target frame during combat instead of snapping back to Blizzard's stock offset and overlapping the bottom border.

## 3.0.4

- **HUD Info Bar Buff Layering & Top-Edge Ledger Click Strip** (`Modules/HUD.lua`):
  - Lowered `ForeverLedgerInfoBar` to `BACKGROUND` strata so overlapping buff rows render on top of the bar and stay directly hoverable/clickable.
  - Added a transparent 4px top-edge click strip (`HIGH` strata, flush with `y = 0`) over the **Ledger** button whenever the Info Bar is top-anchored, so you can click the top pixel of the screen to open Forever Ledger or HUD settings even when buffs cover the button.

## 3.0.3

- **Combat Taint Hardening** (`Modules/HUD.lua`, `Modules/Nameplates.lua`):
  - Moved all custom tracking fields (`__flHudDrag`, `__flMoving`, `__flPlate`, `__flAlphaHooked`, `__flCastHooked`, `__flClampingAlpha`) off Blizzard panel and nameplate frames into local weak-keyed tables so Blizzard frame tables are never mutated.
  - Deferred all native panel layout calls (`SetScale`, `SetPoint`, `SetMovable`, `EnableMouse`, `StartMoving`) and `TargetFrame.AuraContainer` re-anchoring unconditionally during `InCombatLockdown()` until `PLAYER_REGEN_ENABLED`.
  - Stopped touching Blizzard action bars and bag bars (`MainActionBar`, `MainMenuBar`, `MultiBar*`, `BagsBar`) with `SetAlpha` when smart-fade is turned off, restoring only bars that were actually faded.

## 3.0.0

- **Forever Ledger 3.0 Redesign** (`Ledger.lua`, `UI.lua`):
  - Expanded the window to a spacious `920 × 620` layout (`720px` content width, +60% wider) with built-in **UI Scale controls** (`-` / `90%` / `+`, `70%–115%`, saved in `ForeverLedgerDB.uiScale`).
  - Slimmed the top chrome from `135px` to `56px` (combined portrait/character/gold/scale header + sleek `12px` XP/Quest-XP/Rested bar) and footer to `32px`, reclaiming over `80px` of vertical viewport.
  - Organized the 18 sidebar tabs into 4 clean groups (**Core**, **Class & Gear**, **World**, **System**) with compact `21px` rows and generous breathing room.
  - Refined `UI.lua` widget proportions (stat tiles, cards, headers, and button grids) for tighter, cleaner scanning.
- **All 3 Talent Trees Side-by-Side** (`Modules/Talents.lua`): Displays all 3 spec trees (`7 tiers × 4 columns` each) simultaneously across `720px` with per-tree reset buttons, prerequisite connectors, interactive allocation, and a single-row 9-class selector — fitting all 3 trees on screen at once without scrolling.
- **Wide Single-Row Spells Browser** (`Ledger.lua`): Collapsed the 9-class selector and school filters onto single rows with wide single-line spell cards.
- **Bundled Windows Auto-Updater** (`Update-ForeverLedger.cmd`, `Update-ForeverLedger.ps1`): Zero-dependency updater shipped inside the addon folder — double-click to check GitHub Releases, verify SHA-256 checksums, and update in place without touching `WTF/SavedVariables`, with a one-key toggle (`A`) for automatic background updates on Windows sign-in.

## 2.10.0

- **All-Class Talent Viewer & Point Planner** (`Modules/Talents.lua`, `TalentData.lua`): Added a 9-class selector and interactive 7-tier × 4-column Obsidian & Gold talent tree viewer for every WoW: Forever class (467 talents with icons, prerequisite connectors, and full rank-by-rank tooltips). Left-click to allocate, Shift-click to max, right-click to remove (enforcing 51-point cap, 5-points-per-tier unlocks, and prerequisites), plus **Reset Tree**, **Reset All**, **My Talents**, **Load Build**, and `/talents [class]`.
- **All-Class Spell Viewer** (`Ledger.lua`): Added a 9-class selector, school/tree filter, and **All ranks / Base only** toggle to the Spells tab (plus `/spells [class]`) so you can browse every class's Forever spells, training levels, costs, and live WoW tooltips while keeping full live trainer tracking for your own character.
- **Custom Gold Goal** (`Modules/Gold.lua`): Added custom gold goal amount & optional goal name inputs (plus `/goldgoal <amount> [name]` and `/goldgoal reset`), larger quick-nudge buttons (`-100g/-10g/+10g/+100g`), live progress bar & ETA, and Next moves advice integration.

## 2.9.0

- **HUD Player Mana Cost Shadow** (`Modules/HUD.lua`): Added a secret-value-safe deducted mana shadow (reverse-fill overlay + crisp cut line) on the Obsidian & Gold Player unit frame showing the mana cost of the spell you are currently casting, with mana numbers kept readable on top and clean handling of mid-cast regen, max-mana changes, free procs, channels, shapeshifts, and portrait resizes.

## 2.8.7

- **HUD Target Cast Bar** (`Modules/HUD.lua`): Kept Blizzard's untainted target cast bar (`TargetFrame.spellbar` / `TargetFrameSpellBar`) visible through `TargetFrame`'s `alpha = 0` via `SetIgnoreParentAlpha(true)` (restored cleanly when HUD/Unit Frames are disabled).
- **Nameplate Duplicate Cast Bar Fix** (`Modules/Nameplates.lua`): Clamped Blizzard's nameplate cast bar (`UnitFrame.castBar` / `UnitFrame.CastBar`) to `alpha = 0` with `SetIgnoreParentAlpha(false)` and `Show`/`SetAlpha` hooks while the Obsidian nameplate overlay is active (restored cleanly when disabled), eliminating the duplicate cast bar under enemy nameplates.

## 2.8.6

- **HUD Target-of-Target** (`Modules/HUD.lua`): Automatically enables WoW's `showTargetOfTarget` CVar by default whenever Obsidian Unit Frames are active (with a **Show Target-of-Target frame** toggle in `/hud`), and cleanly restores the original CVar value when HUD/Unit Frames are turned off.

## 2.8.5

- Fixed **HUD Target-of-Target** (`Modules/HUD.lua`):
  - Added a **Show Target-of-Target frame** toggle in `/hud` (syncs with WoW's `showTargetOfTarget` CVar out of combat) and auto-enables it when unlocking `/hud tot` so the frame actually appears.
  - Resolved `TargetFrame.totFrame` fallback alongside `TargetFrameToT`, refreshed the overlay on `OnShow`, and added a lightweight visible-only `OnUpdate` poll so Target-of-Target health and target switches stay live.
  - Guarded `UnitExists` / `UnitIsUnit` against secret booleans in combat on both the Target-of-Target overlay and unit tooltips.

## 2.8.4

- Added **HUD** module (`/hud`): Obsidian & Gold unit frame overlays (Off/2D/3D portraits, movable Target-of-Target), slim cast bar, Info Bar, smart-fade action bars, square Minimap, tooltips, and movable/scalable native panels (`clean`, `minimalist`, `panels` presets).
- Added **Combat Nameplates** module: Obsidian & Gold nameplates with threat, cast bars, debuffs, and PvP badges.
- Added **Immersive Camera** module: free-look, dynamic pitch, over-the-shoulder offset, and combat/NPC focus.
- Added BiS gear recommendations on the Gear tab.
- Secret-value safety and zero-taint combat handling for WoW: Forever 1.60.1 (`Interface: 16001`).

## 2.8.1

- Session tab: kills per hour, XP per kill, kills to level, deaths, rested bonus XP, items looted by quality with vendor value, coin looted, skill-ups, last 7 days totals and your best session.
- Pet training on the Spells tab: warlock grimoires for each demon (read from the demon trainer's shop) and hunter pet trainer abilities, checked against what your pet knows. Next moves tells you when there's one to buy.
- Settings and other tabs keep their scroll position when you click something.
- Trainer scan accepts class trainers whose headings aren't your talent tree names, and `/ledger trainer` shows what it saw.

## 2.8.0: first public release

- Ledger window with Next moves, Session, Checklist, Quests, Spells, Talents, Gear, Professions, Gold, Dungeons, Characters and Endgame tabs, covering all 9 classes.
- The spell list and exact trainer costs are read from your class trainer the first time you open it.
- Loot lists appear when Forever Dungeon Journal is installed.
- Minimap button bag.
- Emotes board: 60 emotes on buttons, plus right-click favorites.
- Forgotten tongues: six made-up languages (Demonic, Draconic, Titan, Kalimag, Shath'Yar, Nerubian) with language tags, same-length words and shared translations.
- Antics: random emotes (off by default).
- License: GNU GPL v3.
