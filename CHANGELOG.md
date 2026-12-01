# Changelog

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
