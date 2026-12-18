# Carpenter

*Measure twice, cut the clutter.*

Carpenter keeps Blizzard's UI and sands it down: quieter bars, readable chat, combat info where you already look, and a few chores done for you. Every option starts off. Type `/cp`, pick what you like, and leave the rest on the workbench.

## What's in the box

- **Action bars** - Hide macro names, keybinds, and the stance bar. Fade extra bars and tint abilities that are out of range.
- **Interface** - Fade the XP bar and minimap clutter. Tidy the quest tracker, world map, and tooltips, silence error spam, see what items last went for at the auction house in their tooltips, and what a recipe costs to craft.
- **Unit frames** - Class-colored health, threat, crowd control and cooldown highlights, class-icon portraits, fewer decorations, and first names without secondary names on WoW Forever.
- **Nameplates** - Crowd control, bleeds, and combo points above your enemies.
- **Chat** - Loot, XP, money, and rolls as short color-coded lines, with bot and gambling spam filtered out.
- **Chores** - Sell junk, repair, track new quests, swap mount-speed trinkets, warn about missing poisons, pick lockboxes with a right-click, and keep food, potion, and poison macros pointed at your best stuff.
- **Immersion** - Action Cam, Explorer Mode to fade the HUD out of combat, and fades for the micro menu, bags, minimap, and chat until you hover over them.

## Works on

Retail, Classic Era and Anniversary, Burning Crusade Classic, and WoW Forever (beta). Carpenter only shows the options your game supports.

Get it from CurseForge, Wago, or GitHub Releases, or drop the `Carpenter` folder into your game's `Interface/AddOns`.

## Development

- `Core/` - bootstrap, client detection, the feature manifest, and spell data
- `Settings/` - the settings window, its options and sidebar, and the addon compartment entry
- `Modules/` - features, loaded per client by the TOCs. A feature split over several files gets its own folder.
- `Localization/` - English, plus German, Spanish (Spain and Latin America), French, Italian, Korean, Brazilian Portuguese, Russian, and Simplified and Traditional Chinese
- `Art/` - icons and settings previews for Classic, Retail, and Forever
- `tools/` - checks and the release script
- `tools/fixtures/` - one fixture file per feature; `release.sh check` runs every `*-fixtures.lua` here. New fixtures start from `fixture-harness.lua`, which provides the assertions, a frame mock, the game globals, and a Carpenter mock with the core helpers.

Run every check (TOCs, changelog, Lua syntax, fixtures, localization, art, addon shape) before tagging:

```bash
bash tools/release.sh check
```

## Releasing

Pushing a `vMAJOR.MINOR.PATCH` tag that matches `## Version:` in the TOCs runs the checks and publishes the package to GitHub, CurseForge, and Wago. Pushes to `main` alone publish nothing.

```bash
git tag vX.Y.Z
git push origin main vX.Y.Z
```

The workflow needs the repository secrets `CF_API_KEY`, `CF_PROJECT_ID`, `WAGO_API_TOKEN`, and `WAGO_PROJECT_ID`. The project description isn't uploaded: paste `DESCRIPTION.md` into CurseForge and Wago by hand.
