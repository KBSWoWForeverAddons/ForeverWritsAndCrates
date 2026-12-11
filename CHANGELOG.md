# Changelog

## [v1.6.5] - 2026-12-11

### Added
- **Continent Filter for Writs:** Added **Zones: Both / Eastern Kingdoms / Kalimdor** radio buttons on the Auction House **Writs** tab (and `/fwc continent [all|ek|kalimdor]`). Scanning, browsing, and Route Planner buy recommendations skip writs on the ignored continent (owned bag/quest-log writs stay routable, and Auctionator overlays / bag tracking keep full coverage).

### Changed
- **Unfulfilled Bag Writs Pinned to Top:** Writs already in your bags or quest log that still need fill items are now pinned at the top as **`[Bag - Fill]`** in all AH Writs sort modes (`Fast`, `Bags`, `Cost`) and in a **Bag Writs to Fill** section across all three Planner views (`Fastest Writs`, `Cheapest Writs`, and `Forged Receipts`)—even when their required item is currently unlisted on the AH. Pending AH mail items now count toward coverage automatically.

## [v1.6.4] - 2026-12-11

### Changed
- **Automatic Same-Day Auctionator Scan Sync:** Records the exact per-realm timestamp whenever **Auctionator** finishes a Full or Incremental Scan (via `RegisterForDBUpdate`, with `EventBus` fallback) so fresher same-day Auctionator prices automatically replace older FWC scan prices. FWC's built-in scanner remains unchanged when Auctionator is not installed.

## [v1.6.3] - 2026-12-11

### Added
- **Zone-Level Safety Filtering for Writs:** Added minimum level data for all 27 Craftsman's Writ turn-in zones (using `Library Books Tracker` thresholds: **Safe** `<= 0`, **Manageable** `<= 3`, **Risky** `<= 7`, **Dangerous** `> 7` levels above the player; Moonglade counts as level `10` for Druids via `Teleport: Moonglade`).
- **Zone Safety Tags & Tooltips:** Added color-coded `[Risky]` (orange) and `[Dangerous]` (red) tags in the Auction House panel and By Zone browser, plus a `Zone safety: <label> (lvl X+ zone)` tooltip line for Manageable/Risky/Dangerous turn-in zones.

### Changed
- **Safer Writ Recommendations:** Route Planner buy recommendations now only pick writs in **Safe** and **Manageable** zones (writs already in your bags/quest log remain routable), and Risky/Dangerous writs sort below safe writs in all Auction House sort modes (`Fast`, `Bags`, `Cost`).

## [v1.6.2] - 2026-12-10

### Fixed
- **Waylaid Crate Level Requirement Filtering:** Filters Merchant's Favor and Forged Delivery Receipt recommendations to crates your character meets the level requirement for (Apprentice/Journeyman 10, Expert 20, Artisan 35), sorts usable crates first on the Crates tab, and flags level-locked crates with `[Lvl X]` tags and tooltip warnings.
- **Multi-Crate AH Quantity Auto-Fill:** Scales commodity quantity auto-fill to match the number of crates planned or purchased (e.g. buying 2 crates pre-fills materials for 2 crates) and automatically re-populates any remaining quantity after partial purchases instead of resetting to 1.

## [v1.6.1] - 2026-12-09

### Changed
- **Upfront AH Cost & Clearer Net Profit Display:** Planner cards, route stops, writ tooltips, and the Auction House recommendation banner now show your upfront Auction House spend (`Buy ...` / `Upfront ...`) alongside net cost or `+<amount> profit` in green when quest gold rewards exceed AH cost.

## [v1.6.0] - 2026-12-09

### Added
- **Writ Gold Rewards in Tooltips & Cost Calculations:** Displays gold rewards (up to `1g` for Journeyman, `2g 50s` for Expert, `6g` for Artisan) in writ tooltips and subtracts them from writ cost, cost per 100 rep, and route planner totals (highlighting profitable net-negative costs in green).
- **Tier Level Requirement Filtering:** Automatically excludes Expert writs below level 20 and Artisan writs below level 35 from route planning, flags them with `[Lvl 20]` / `[Lvl 35]` tags in the AH panel and By Zone browser, and updates automatically on level-up.

### Changed
- **Updated Craftsman's Writ Reputation Values:** Updated all 150 writs to the new WoW: Forever reputation rewards — **175 rep** (Journeyman), **225 rep** (Expert), and **300 rep** (Artisan).
- **One-Time Writ Completion Tracking:** Converted writ completion tracking from daily resets to permanent one-time quest completion per character, updated tooltips/skip messages, and switched Route Guide writ turn-in icons from daily blue to standard quest icons.

## [v1.5.0] - 2026-12-07

### Added
- **Merchant's Favor Goals on the Auction House Crates Tab:** Swaps the top goal header to a per-character Merchant's Favor Goal input when on the **Crates** tab—subtracting your currently owned Favor, factoring in unfilled crates already in your bags (`0g` shell cost), and comparing **Cheapest** (lowest gold) vs. **Fastest** (fewest crates to buy, fill, and turn in).
- **2-Card Favor Planner & `/fwc favor` Command:** Upgraded the Planner's **Favor** tab to sync with the AH Crates tab, featuring clickable **Fastest (Fewest Crates)** and **Cheapest** cards with `[Bag]` / `[Buy]` click-to-buy shopping lists, plus `/fwc favor [amount]` (or `/fwc favor clear`).

### Changed
- Clicking **Scan** on the Auction House **Crates** tab (`Show: All`) now scans only Waylaid Crates and their fill materials for faster Favor price checks (while **Writs** still scans both Writs and Crates, and **Show: Bags** scans only bag crates).

### Fixed
- **Prevented unbounded memory growth and AH scan stutter:** Stopped item tooltips from caching unrelated non-writ/crate items in the permanent item cache, capped the travel-graph distance cache to prevent long-session memory growth, cached static crate offer tables, and skipped redundant goal re-planning and ScrollBox rebuilds while an AH scan is actively running.

## [v1.4.2] - 2026-12-07

### Fixed
- Fixed a Lua error (`attempt to index a nil value` in `RoutePlanner.lua`) when opening the Planner window while the player's map position is unavailable (such as inside an instance, dungeon, or battleground).

## [v1.4.1] - 2026-12-07

### Fixed
- **Eliminated multi-second freezes at the Auction House and during normal gameplay:** Precomputed/cached travel-graph node shortest paths, bulk-chunked flat-price Forged Delivery Receipt & Merchant's Favor calculations, cached exact AH tier sorting, removed thousands of temporary table/string allocations per refresh, and deferred guide-step construction until you actually start a route.
- **Stopped unrelated bag/gear changes from triggering refreshes:** Moving or equipping non-writ/crate items (such as swapping gear or looting normal items) no longer invalidates route caches or rebuilds the Auction House panel, and hidden panels now skip background refreshes.
- **Cached quest turn-in lookups:** Avoided repeatedly scanning all Azeroth zone maps when a completed quest has no waypoint returned by `GetNextWaypoint`.
- **Fixed Lua errors on WoW: Forever while mounted:** Guarded `GetUnitSpeed("player")` against WoW: Forever secret number values in `TravelEngine` and cached ground speed lookups.

## [v1.4.0] - 2026-12-07

### Added
- **Reputation Goal Selector on Auction House Panel:** Added current standing progress, remaining reputation, owned Merchant's Favor, and **Friendly / Honored / Revered / Exalted** radio buttons right at the top of the AH side panel (synced with the Planner window).
- **Forged Delivery Receipt Goal Planner & Method Comparison:** Evaluates full **Forged Delivery Receipt** turn-in plans alongside **Fastest Writs** and **Cheapest Writs**—accounting for owned receipts, current Merchant's Favor, and empty crates already in your bags (deciding whether to stamp bag crates as empty shells or fill them for Favor, plus buying the cheapest empty crates and Favor crates on the AH).
- **Post-Scan Recommendation Banner & 3-Card Planner:** Shows the overall **Cheapest** and **Fastest** method right in the AH side panel after scanning, and expands the Planner (`/fwc`) to 3 cards (**Fastest Writs**, **Cheapest Writs**, **Forged Receipts**) with a click-to-buy shopping list for every crate, empty shell, and material.

### Changed
- Clicking **Scan** on the Auction House side panel now scans all Writs, Waylaid Crates, and their fill materials together so both reputation methods are priced accurately (while **Crates -> Show: Bags** still scans only your bag crates).
- Added elevator wait and Horde-guard penalties to **The Great Lift** (`Barrens <-> Thousand Needles`) so Alliance routes between eastern Feralas and Dustwallow Marsh prefer flying **Thalanaar -> Theramore** instead of riding up the Horde-guarded lift.

### Fixed
- Fixed **Check your mailbox** reminder reappearing after every writ turn-in: checking off the mailbox step now clears pending mail state, and mid-route re-optimization no longer re-prepends the town mailbox warning.
- Fixed mount speed detection falsely locking onto **100% mount** on 60% mount characters after taking a flight path taxi; sampling now ignores flight paths/swimming/flying and prioritizes actual observed ground mount speed.
- Removed an off-target approach waypoint southwest of **Bath'rah the Windwatcher** in Alterac Mountains so the map pin points directly to Bath'rah at `(80.4, 66.8)`.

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
