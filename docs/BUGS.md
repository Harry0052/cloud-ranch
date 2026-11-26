# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never run on a physical phone or tablet. | Dragging a cloud to a pad, and tapping small things on a small island, depend on feel. Everything was tested with scripted touches on a software renderer. | Run `docs/MANUAL_TEST.md` on real devices. |
| 2 | Audio has not been listened to by a person. | All sounds and the lullaby loop are synthesised by code and checked only numerically (levels, length, loop seam). Feed and collect sounds play very often and must not grate. | Listen on a phone speaker and headphones; tune `tools/make_audio.py` or replace files in `assets/audio`. |
| 3 | Bundle identifier is a placeholder (`com.harry0052.cloudranch`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 4 | Only a debug-signed APK was built. | Store builds need a release keystore (Android App Bundle) and a Mac with Xcode (iOS). | Follow `docs/EXPORT.md`. |
| 5 | The pace has only been played by a script. | The reference player finishes everything in about nine minutes of flawless play (see `docs/ranch_report.txt`); how long people take, and whether the last two islands feel too slow or too quick, is unknown. Prices are first guesses. | Watch new players; tune `data/zones.json` and `data/tuning.json`, then re-run the report. |

## P2

| # | Issue | Notes |
|---|---|---|
| 6 | Time away is measured with the device clock. | The game is offline by design, so there is no server time. Setting the clock forward skips waiting (only in the player's own game; at most four hours count per visit). Setting it back loses nothing: timers simply carry on from there. |
| 7 | Once everything is done there is nothing new to do. | The ranch keeps running and can be rearranged and decorated; the launch content is deliberately small (six clouds, three islands, twelve codex entries). |
| 8 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 9 | Shape edges are not anti-aliased (the Compatibility renderer has no 2D MSAA). | Slightly visible on low-density tablets. |
| 10 | One music loop for the whole game. | A second, quieter loop for Frost Peak would add variety. |
| 11 | English only. | All text is in code and data; no localisation tables yet. |
| 12 | Decorations are for looks only. | They fill codex entries; they do not change what clouds make. |
| 13 | On a small phone with a sheet open, the island is drawn smaller (down to about half size). | So that it stays in view above the sheet. Touch areas keep a minimum size, but the art gets small. |
| 14 | The card that introduces a new cloud covers the sky for a few seconds. | It closes on its button or by itself after 12 seconds; the ranch keeps running under it. |
| 15 | With many clouds resting at once, the lane at the top gets crowded. | Up to ten clouds can rest there; they overlap but each can still be picked up. |
| 16 | A cloud is carried to another island by resting it first (drag to the lane, switch island, drag to a pad). | There is no direct drag across islands. The How to play text explains it. |
| 17 | The welcome-back note only appears after a minute or more away. | Shorter breaks are simply counted. |
| 18 | The debug APK manifest lists `android.permission.DUMP` (from Godot's debug template). | Confirm it is absent from the release build's manifest before upload. |
| 19 | Safe-area insets were only exercised with simulated values. | Real cut-out shapes should be checked on a notched device. |
| 20 | Clouds cannot be renamed, released or traded. | By design for the launch: clouds never disappear, and the blueprint excludes trading. |
