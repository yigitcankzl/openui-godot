# Godot Asset Library Submission Notes

Do not submit automatically. This file is only a checklist for manual entry.

The project ships as two Asset Library entries: the core renderer and an optional 3D world addon that depends on it.

## Required fields

| Field | Core | World |
|---|---|---|
| **Title** | `OpenUI for Godot` | `OpenUI for Godot: World` |
| **Category** | `Tools` (Editor Plugins) | `3D Tools` |
| **Godot version** | `4.7` | `4.7` |
| **License** | `MIT` | `MIT` (bundled third-party assets are CC0 / SIL OFL, see `addons/openui_world/assets/CREDITS.md`) |
| **Repository URL** | `REPLACE_WITH_PUBLIC_REPO_URL` | same repository |
| **Icon** | `REPLACE_WITH_128x128_ICON_PATH` (PNG recommended by Asset Library) | same |

In the World entry's description, say that it requires `OpenUI for Godot` (`addons/openui`).

## Packages to upload

Run:

```bash
tools/package_addon.sh
```

It writes both packages to `dist/`, for example:

- `dist/openui-godot-addon-0.3.0.zip`: `addons/openui` only (core, UI).
- `dist/openui-godot-world-addon-0.3.0.zip`: `addons/openui_world` only (3D world, themes, assets).

`tools/verify_blank_project.sh` unpacks them into a blank project and checks the core alone, then core + world.

## GitHub Release zips

`tools/package_release.sh` builds the two downloads attached to each GitHub Release from the committed tree:
`dist/release/openui-core.zip` (`addons/openui`) and `dist/release/openui-world.zip` (`addons/openui_world`), each one
folder with the license inside it. Check them in blank projects with:

```bash
OPENUI_CORE_ZIP=dist/release/openui-core.zip OPENUI_WORLD_ZIP=dist/release/openui-world.zip tools/verify_blank_project.sh
```
