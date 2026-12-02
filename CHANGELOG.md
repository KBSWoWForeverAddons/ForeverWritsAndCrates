# Changelog

## [v1.3.1] - 2026-12-02

### Added
- Added an **Auto-fill qty** checkbox at the bottom-left of the Auction House side panel (and a `/fwc autofill` slash command) so players can disable AH commodity quantity auto-fill completely.

### Fixed
- Fixed an issue where normal Auction House searches for common trade goods could trigger crate/writ quantity auto-fill; quantity auto-fill now only applies when you explicitly click a crate or writ from the Forever Writs and Crates UI.

## [v1.3.0] - 2026-12-01

### Added
- **Live Total Route Countdown:** Added a summary bar at the top of the **My Turn-in Route** window showing total estimated remaining route time (`Total remaining: ~Xm Ys`) that counts down live during flights, ground travel, and boat/zeppelin transit, along with a live flight timer while in the air.
- **Automatic Ground Speed Detection:** Travel time estimates and route optimization now automatically detect your character's fastest available ground speed—supporting 100% and 60% mounts (Riding skill & Paladin/Warlock class mounts), Druid **Travel Form**, Shaman **Ghost Wolf**, Hunter **Aspect of the Cheetah / Pack** (including **Pathfinding** +33% / +36%), Druid **Cat Form + Feral Swiftness** (+15% / +30%), and on-foot speed.

### Changed
- Calibrated Classic flight path travel times to account for curved multi-hub taxi routes (e.g., Stormwind to Western Plaguelands now estimates ~8m 25s instead of ~6m 15s).

### Fixed
- Prevented unverified quest-log waypoint guesses (`GetNextWaypoint`) from overwriting known-good NPC turn-in coordinates (fixing off-target waypoints such as Nergal in Un'Goro Crater and Bath'rah the Windwatcher in Alterac/Hillsbrad).

## [v1.2.5] - 2026-11-29

### Fixed
- **Sort: Bags** on the Auction House **Writs** tab now displays `N bag writ(s): accept to learn loc` when you have writs in your bags whose turn-in locations aren't known yet, instead of misleadingly saying `No writs in bags`.

## [v1.2.4] - 2026-11-28

### Fixed
- Fixed an Auction House scan issue where larger 20-item query batches caused the WoW: Forever Auction House to return `0` stock/price for many classic crafted items and trade goods, making writs appear "not listed" even when they were available.
- Reduced AH scan batch sizes and added brief pacing between requests so the Auction House does not drop results.
- Added an automatic 2-item verification pass for any items that come back empty during a quick scan, matching the behavior of clicking an individual writ.
- Fixed a single-item scan fallback edge case so non-commodity items (such as Craftsman's Writs) read their server item keys reliably.

## [v1.2.3] - 2026-11-25

### Changed
- Left-clicking the minimap button while the Auction House is open now toggles the **AH Scan Panel** directly (Shift+Left-click opens the Planner; Right-click toggles the Route Guide).

### Fixed
- Anchored the **Writs & Crates** Auction House toggle button to `TitleContainer` above the close button's frame level so it stays visible on every Auction House tab (including Auctionator and Sell/Auctions tabs).

## [v1.2.2] - 2026-11-23

### Added
- Live Auction House purchase tracking (including items still sitting in your mailbox) that automatically counts down how many crates in your bags still need materials (`[3 to fill]` → `[2 to fill]` → `[3 Ready]`) so you don't over- or under-buy mats.
- Material tooltips and crate rows now show both bag and in-mail counts (e.g., `(20 in mail)` or `(have 10 + 10 mail)`), clearing automatically once you collect your mail.

### Changed
- **Show: Bags** on the Auction House **Crates** tab now sorts strictly from lowest to highest total fill cost, keeping crates that still need materials pinned above `[Ready]` crates.

## [v1.2.1] - 2026-11-23

### Changed
- Updated route stop optimization to account for zero-cooldown class teleports (`Teleport: Moonglade` and Mage city teleports), ordering stops from the teleport arrival point instead of the zone's flight master.
- Adjusted Druid `Teleport: Moonglade` arrival coordinates to `(54.0, 32.0)` in Nighthaven for accurate local turn-in ordering.

### Fixed
- Fixed class detection in the travel engine so Druid `Teleport: Moonglade`, Mage city teleports, and Shaman `Astral Recall` are properly detected and suggested in routes.

## [v1.2.0] - 2026-11-21

### Added
- **Show: Bags** mode on the Auction House **Crates** tab — filters to unfilled crates currently in your bags, ranks them by best fill gold per Merchant's Favor, and displays `[In Bag]` / `[In Bag xN]` along with owned fill-material counts.
- Targeted bag-crate scanning: clicking **Scan** while in **Show: Bags** mode (or running `/fwc scan bagcrates`) scans only the unfilled crates in your bags and their fill items.
- **Merchant's Favor** tooltip line on **Sealed** / completed Waylaid Crates (e.g., `Sealed Journeyman Crate`, `Sealed Expert Crate`) showing how much Merchant's Favor they reward upon turn-in.

## [v1.1.0] - 2026-11-21

### Added
- **Sort: Bags** mode in the Auction House Writs tab — ranks buyable writs by shortest hop time from writs already in your bags or quest log, displaying the detour time (e.g., `+18s`) on each row.
- Automatic dynamic re-optimization of remaining stops after every writ or quest turn-in so nearby turn-ins in your current zone are always completed before leaving.
- Clear chat messages explaining why any writ in your bags was skipped when building a bag route.

### Changed
- Updated daily writ tracking to **1 of each unique writ per day** (per quest ID), allowing multiple different writs at the same NPC to stack together in a single stop for faster rep per minute.
- Cleaned up flight point labels by removing redundant zone names from capital cities and major towns (e.g., `Stormwind`, `Ironforge`, `Booty Bay`, `Ratchet`, `Gadgetzan`), while keeping zone names on outpost flight points.
- Increased zone-border crossing weighting in the travel optimizer to avoid unnecessary zone hopping.

### Fixed
- Prevented stray TomTom / map waypoints from popping up when the Route Guide window is closed or inactive; closing the Route Guide now immediately clears its active waypoint.
- Audited and corrected 8 Azeroth zone road-crossing coordinates (Thoradin's Wall between Hillsbrad and Arathi, Ashenvale↔Darkshore, Great Lift, Stormwind Gate, Redridge↔Burning Steppes, Searing Gorge↔Badlands, Hillsbrad↔Hinterlands, and Chillwind Pass), and removed an invalid land-road edge to Riverglades.

## [v1.0.0] - 2026-11-20

### Added
- Auction House side panel with **Writs** (sortable by Fastest Travel Time or Cheapest Gold/100 Rep) and **Crates** (sorted by Gold/Favor) tabs.
- One-click AH Browse list integration that displays crates/writs alongside their required items, highlights materials, and auto-fills commodity quantities.
- Built-in AH quick & exact price scanner with automatic **Auctionator** price overlay.
- Unified Planner (`/fwc`) with auto-populated reputation goals (automatically targets your next standing), Fastest Route vs. Cheapest Plan comparison, Merchant's Favor calculator, and By Zone view.
- Travel route engine assuming all faction flight paths, boats, zeppelins, and zone roads are available immediately, plus **Hearthstone**, **Druid Teleport: Moonglade**, **Shaman Astral Recall**, and **Mage City Teleports**.
- Selective completed quest turn-in integration (**Quests** tab) with Dungeon & Raid quests excluded by default.
- Approach waypoints for tricky mountain trails, tunnels, and teleporters, plus automatic mailbox reminder when uncollected AH purchases are waiting.
- Guided Route window with **TomTom** and native WoW waypoint integration, optional auto-accept/auto-turn-in for writs, item tooltips, and draggable minimap button.
