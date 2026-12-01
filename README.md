# Cloud Ranch

**[Play it in your browser](https://harry0052.github.io/cloud-ranch/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original collection-and-building mobile game built with **Godot 4.7** and
GDScript.

Three little clouds live on a floating island. Feed them berries and they make
weather - rain, sunshine, snow. Collect it, grow the island's plots with it,
mix two clouds at the nest to hatch a new kind, build a rainbow bridge to the
next island and fill a twelve-entry weather codex. Nothing can be lost: clouds
never disappear, and a mix that does not work costs nothing.

Portrait, fully offline. No accounts, ads, analytics or purchases.

| Home | First cloud | The nest | A new cloud | Home island in bloom | Sunset Isle | Frost Peak | Codex |
|---|---|---|---|---|---|---|---|
| ![Home](store/screenshots/01_home.png) | ![First cloud](store/screenshots/02_first_cloud.png) | ![The nest](store/screenshots/03_the_nest.png) | ![A new cloud](store/screenshots/04_new_cloud.png) | ![In bloom](store/screenshots/05_in_bloom.png) | ![Sunset Isle](store/screenshots/06_sunset_isle.png) | ![Frost Peak](store/screenshots/07_frost_peak.png) | ![Codex](store/screenshots/08_codex.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:** automated tests of the ranch rules (feeding, weather,
  pads, the nest, time away, rewards, save repair); an automated play-through
  that drives every screen with real touch input at four screen sizes, with
  larger text, and on a notched phone; a 20-minute random-input soak; a balance
  report in which a reference player finishes the whole game in several play
  styles; and a debug Android build. Numbers and raw evidence are in
  [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:** play on a physical phone or tablet (how dragging a
  cloud feels under a real thumb), frame rate on real hardware, and how the
  sound actually sounds (it is synthesised by code and has not been listened to
  by a person). See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md) for the device
  checklist to run before publishing.
- **Needs you:** developer accounts, signing keys, a final bundle identifier and
  the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

| Input | Action |
|---|---|
| Tap a cloud | Look at it: what it makes, how much it is holding, Feed and Collect |
| Tap the bubble over a cloud | Collect the weather it has made |
| Tap a plot | Grow it with weather; once grown, pick its berries |
| Drag a cloud | Move it to another pad, or into the lane at the top of the sky to rest |
| Tap the nest (or the Nest button) | Pick two clouds to mix; tap a ready egg to hatch it |
| Tap an island's signpost | Place a decoration you have unlocked |
| Arrows at the bottom | Look at the other islands |

- A **fed** cloud makes weather quickly for 30 seconds (and gives one puff at
  once). A hungry cloud still makes a little by itself. A cloud holds up to 30
  puffs; one puff is one of each weather that cloud makes.
- **Berries** come from grown plots, and from the wild berry bush that is on
  the home island from the first day - so the ranch can never run out for good.
- A **pad** takes the clouds that make its weather (the pad shows its symbol).
  A cloud with no pad **roams**: it rests at the top of the sky, makes nothing,
  and is never lost. Resting is also how a cloud is carried to another island.
- **Time away** counts: clouds keep making weather, plots keep growing berries
  and an egg keeps warming while the app is closed - for up to **four hours**.
  Pausing loses nothing either.
- The **goal line** at the top always says the single most useful thing to do
  next; tap it for the quest tray.

### Mixing rules

Two clouds mixed at the nest lay one egg, which hatches into a new cloud. Both
parents always stay on the ranch.

- Drizzle + Sunny = Rainbow (makes rain and sunshine)
- Drizzle + Flurry = Slushy (makes rain and snow)

**The order never matters:** Sunny + Drizzle is the same mix as Drizzle +
Sunny. There are no chances and nothing hidden: a recipe always makes the same
cloud, and the nest says what a pair will make before you mix.

Every other pair is not a recipe. The nest refuses it, says why, and nothing
is used up:

| Pair | What the nest says |
|---|---|
| Two of the same starter | Two of a kind only make a bigger one of that kind |
| Sunny + Flurry | Sunny's warmth melts Flurry's snow before an egg can form |
| Anything with Rainbow or Slushy | A hybrid is already a mix; only starter clouds can be mixed |
| Anything with Aurora | Aurora is one of a kind and will not mix |

The nest holds one egg at a time. The ranch holds up to three Rainbows and up
to three Slushies; each kind has its own limit, so one kind can never crowd
out the other. A hatchling takes a free pad that suits it, and roams until
there is one.

### What there is to find

- **6 clouds:** Drizzle, Sunny and Flurry from the start; Rainbow and Slushy
  from the nest; Aurora, who wakes when Frost Peak is restored.
- **3 islands:** Dew Meadow; Sunset Isle, opened by the Rainbow Bridge quest
  (restore the meadow, hatch a Rainbow, pay rain and sunshine); Frost Peak,
  opened by the ten-entry codex milestone.
- **3 decorations**, unlocked by codex milestones: Pinwheel, Glow Lantern,
  Wishing Well.
- **A 12-entry codex:** the six clouds, the three weathers and the three
  decorations. Each entry is counted once, however often it happens again.

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

On a desktop the mouse acts as a single finger.

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. Run a subset with
`-- --only=<text>`, for example `-- --only=test_ranch`.

The automated play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/ranch-shots 390x844
```

It writes screenshots and a `report.json` to the output folder and exits
non-zero on any failure or engine error. `tools/collect_evidence.sh` runs
everything and refreshes `docs/evidence/`; `tools/make_test_report.py` then
rebuilds `docs/TEST_REPORT.md` from it.

## Project layout

```text
main.tscn               boot scene
scenes/                 home, ranch, codex (thin wrappers around scripts/ui)
scripts/core/           boot, palette, content loading, the save model
scripts/game/           the ranch rules and the reference player (no rendering code)
scripts/ui/             screens, the island view, HUD, sheets and all drawing code
kit/                    shared foundation: save file, audio, screen flow, clock, widgets, test tools
data/                   tuning.json, clouds.json, recipes.json, zones.json, progress.json
assets/                 font (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (audio, icons, balance report, evidence, report)
docs/                   test report, device test plan, export steps, store listing, bugs
```

How the blueprint's subsystems map to code:

| Subsystem | Where |
|---|---|
| CreatureCatalog | `data/clouds.json`, read through `GameData`; `Ranch.type_def` |
| BreedRecipeTable | `data/recipes.json`; `Ranch.recipe`, `why_no_recipe`, `mix_preview`, `mix` |
| RanchGrid | `data/zones.json` (pads); `Ranch.fits`, `move`, `free_pads_for` |
| WeatherResource | `Ranch.advance` (production, capped), `feed`, `collect`, `pick` |
| HatchQueue | the single `egg` in the save; `Ranch.mix`, `hatch`, `advance` |
| IslandUnlocks | `Ranch.build_bridge` (the quest), `claim` (milestones), `settle` (restored islands) |
| SaveV1 | `Progress` (defaults, version) and `Ranch.repair` (validates and repairs a loaded save) |

Game rules never touch nodes or the clock: `scripts/game/ranch.gd` is told what
time it is and what the player did, and changes the saved ranch in place. That
is what makes the rules testable without a display, identical at any frame
rate, and able to act out "ten hours later" in a test. The game reads the time
from `App.clock` (`kit/world_clock.gd`), never from the system directly.

## Tuning and content

- All balance numbers live in `data/tuning.json`; what each cloud makes and how
  long its egg takes in `data/clouds.json`; plot prices, pads and island
  unlocks in `data/zones.json`; the codex, milestones and the quest in
  `data/progress.json`.
- After changing any of them, check that the game can still be finished and see
  how long it takes:

```bash
godot --headless --path . --script res://tests/run_tests.gd -- --only=test_playthrough
```

```bash
godot --headless --path . --script res://tools/ranch_report.gd
```

  The second command plays the whole game with the reference player in several
  styles (straight through, short visits hours apart, a start with no berries)
  and rewrites `docs/ranch_report.txt`.
- Sound is rendered by `tools/make_audio.py` (needs `numpy`, `scipy`,
  `soundfile`). Icons are rasterised from `icon.svg` by `tools/make_icons.gd`.

## Browser preview

The playable page linked at the top is the game's real web export (Godot,
single-threaded, so it runs on plain static hosting) inside a phone-frame page.
It lives on the `gh-pages` branch and is served by GitHub Pages. To rebuild it:

```bash
tools/make_web_preview.sh /tmp/preview
```

Then commit the contents of that folder to `gh-pages`. Progress in the browser
is saved in the browser's own storage.

## Credits and licences

Game design, code, art and audio in this repository are original to this
project. See [LICENSE.md](LICENSE.md) for terms and third-party notices
(Godot Engine, and the Fredoka font under the SIL Open Font License). The
design brief this was built from is kept as [GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).
