# Forever Ledger

Your leveling companion for **World of Warcraft: Forever**. One window (minimap button or `/ledger`) tells you what to do next and keeps track of everything else.

## What's inside

- **Next moves**: a short to-do list built from your character, covering spells to train, talent points, repairs, quests ready to turn in and gear upgrades in your bags.
- **Session**: XP and gold per hour, time to level, and rested XP.
- **To-Do**: per-character and account-wide notes (`/todo`), `!` pinned reminders, and live bag/alt progress bars for shopping/farming goals (e.g. `Runecloth x60`).
- **Quests**: your log grouped by zone and color, quests to drop or save for a group, turn-in XP calculator, and a **Where to level next** zone guide across all 44 Forever zones.
- **Spells and talents** (`/talents`): what to train now and what comes next with exact Forever trainer costs, plus an interactive 3-tree 51-point talent planner for all 9 classes with **85 curated PvP, PvE, Tank, Healer, and Leveling spec templates**. The spell list fills in the first time you open your class trainer.
- **Gear**: durability, empty slots and upgrades waiting in your bags.
- **Professions**: next rank, and how far to go.
- **Gold**: a mount and training savings goal, plus what your bags are worth.
- **Dungeons**: which Forever dungeons fit your level, quests to grab first, lockouts and an LFG line. With the Forever Dungeon Journal addon installed, it also shows loot for your class.
- **Towns & Services** (`/town`, `/services`): look up available services, vendors, quartermasters, class & profession trainers, repair NPCs, flight masters, innkeepers, bankers, auctioneers, stable masters, barbers/transmogrifiers, mailboxes, forges/anvils, and boats/zeppelins/portals across all 50 Forever zones. Includes 1-click **Find Nearest** buttons, map pins, and live QuestieDB overlay.
- **Characters**: all your characters, account gold, rested XP estimates, cross-alt profession cooldowns (*Mooncloth*, *Transmute*, *Salt Shaker*), and raid lockouts at a glance.
- **Endgame**: raid unlock countdown, attunements, reputations, dungeon/raid key check, and class-aware raid consumables bag check.
- **HUD** (`/hud`): movable and scalable native panels, top Info Bar, smart-fade action bars, square Minimap, Obsidian & Gold tooltips, unit frame overlays (with Off/2D/3D portraits and movable Target-of-Target), and a slim cast bar.
- **Combat Nameplates**: Obsidian & Gold nameplate overlays with threat coloring, cast bars, debuffs, and PvP badges.
- **Immersive Camera**: optional free-look, dynamic pitch, over-the-shoulder offset, and combat/NPC focus.
- **Button bag**: gathers the minimap buttons from your other addons into one tidy button.

## Installation

1. Download the latest `ForeverLedger-*.zip` from [Releases](https://github.com/propst-design/ForeverLedger/releases) (or clone this repo) and place the `ForeverLedger` folder into your WoW `Interface/AddOns/` directory:
   ```text
   Interface/AddOns/ForeverLedger/
   ├── ForeverLedger.toc
   ├── ForeverLedger.lua
   ├── Libs/
   └── Modules/
   ```
2. Restart World of Warcraft: Forever and enable **Forever Ledger** in the AddOns menu.

## Updating

Forever Ledger includes a zero-dependency Windows auto-updater right inside the addon folder:

- **One-click update**: Double-click `Update-ForeverLedger.cmd` inside `Interface/AddOns/ForeverLedger/`. It checks GitHub Releases, verifies the download checksum, and updates the addon in place without touching your settings (`WTF/SavedVariables`).
- **Automatic updates on sign-in**: When `Update-ForeverLedger.cmd` finishes, press **A** to toggle automatic background updates on Windows sign-in (adds/removes a standard Startup shortcut — no admin rights needed).
- **CLI flags** (optional): `Update-ForeverLedger.cmd -Check` (check only), `-Force` (reinstall), `-EnableAuto`, `-DisableAuto`, or `-Auto` (silent mode; logs to `updater.log`).

## Just for fun

- **Emotes board** (`/emotes`): 60 emotes on buttons, so one click does the emote. Right-click a button to pin it to Favorites.
- **Forgotten tongues** (`/tongue <words>`): speak Demonic, Draconic, Titan, Kalimag, Shath'Yar or Nerubian. Each word always turns into the same made-up word of the same length, with a `[Draconic]` tag, so it reads like one of the game's real languages. Friends who have Forever Ledger see the translation under your line. Each class starts with a fitting tongue; change it with `/tongue lang`.
- **Antics** (`/ledger antics on`): your character sneezes, burps or yawns at random times. Off until you turn it on.

Nothing here plays for you. Emotes and tongue lines only happen when you click or press Enter yourself.

## Commands

| Command | What it does |
|---|---|
| `/ledger` | Open or close the ledger |
| `/ledger settings` | Settings |
| `/emotes` | Emotes board |
| `/tongue <words>` | Speak a forgotten tongue (`/tongue 6 <words>` for channel 6, `/tongue titan <words>` for a one-off) |
| `/tongue lang [name]` | List the tongues or switch to one |
| `/ledger antics` | Random emotes (`on`, `off`, `every 10-30`, `list`) |
| `/ledger bag` | The button bag |
| `/ledger minimap` | Show or hide the minimap button |
| `/hud` | Open HUD settings (`on`, `off`, `clean`, `minimalist`, `panels`, `scale <65-115>`, `castbar`, `tot`, `reset`) |
| `/talents [class] [pvp\|pve\|leveling]` | Open the 3-tree Talent Planner & Spec Templates (optionally jump to a class or filter to PvP/PvE/Leveling) |
| `/town [query]` | Open Towns & Services (or jump straight to a town, zone, or service search; `/towns`, `/services`) |

## License and credits

Forever Ledger is free software under the **GNU GPL v3** (see LICENSE.txt).

- Dungeon quest IDs and the Towns & Services directory come from the QuestieDB Forever database (GPLv3, by the Questie team).
- Loot lists are read live from **Forever Dungeon Journal** by Exehn when you have it installed. None of its data is included.
- The spell list and costs come from your own class trainer window. No spell data is included.
- Libraries: LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0, each under its own license (see the Libs folder).
