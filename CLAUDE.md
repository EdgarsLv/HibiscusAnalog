# Aquarius Watch Face — Architecture & Findings

This document captures everything learned while building this Garmin Connect IQ
watch face, so a similar project can be bootstrapped from scratch without
re-discovering the same gotchas. It covers project structure, resource
conventions, code architecture, and a long list of Connect IQ quirks that cost
real time to figure out.

## What this project is

A round watch face (`type="watchface"` in `manifest.xml`) with:

- Custom fonts (time, date) and custom SVG icons, all recolored at runtime
- 3 user-configurable "complication" circles (steps/distance/heart rate/etc.),
  each with its own icon and a shiny ring overlay
- A weather readout (temperature + condition icon) that can be hidden
- A multi-theme system: switching "Theme" swaps the background image AND all
  icon/ring colors together
- An on-device settings menu (no phone required) for every user-facing option
- Resolution-independent layout via a scaling helper, tested across multiple
  screen sizes

## Project structure

```
manifest.xml                          # app id, products, permissions, minApiLevel
monkey.jungle                         # project.manifest = manifest.xml (minimal)
source/
  AquariusApp.mc                      # AppBase: getInitialView, getSettingsView
  AquariusView.mc                     # WatchFace: all drawing logic
  AquariusBackground.mc               # Background drawable: picks image per Theme
  AquariusSettingsMenu.mc             # On-device Menu2 settings screens
  UiScale.mc                          # Resolution-independent coordinate scaling
resources/
  drawables/                          # base-resolution icons + background + drawables.xml
  images/                             # second theme's background + shared assets (ring) + drawables.xml
  fonts/                              # custom BMFont .fnt/.png pairs + fonts.xml
  layouts/layout.xml                  # just <drawable class="Background" /> — everything
                                       # else is drawn manually in code (see below)
  settings/properties.xml             # property defaults
  settings/settings.xml               # phone-side (Garmin Connect Mobile) settings UI
  strings/strings.xml
resources-round-466x466/              # qualifier folder: overrides for 466x466 devices only
  drawables/  images/                 # same resource ids, different (larger) source files
```

**Why `layout.xml` is nearly empty**: early on, time/date used layout `<label>`
drawables. That broke once resolution-independent scaling was introduced,
because layout XML positions are static pixel values with no hook into
per-device scaling logic — only the `Background` drawable stays in the layout.
Every other visual element (time, date, weather, complications, status icons)
is drawn manually in `AquariusView.onUpdate()` so it can be positioned through
the same `UiScale` helper. **If you start a new project like this, skip layout
labels entirely for anything that needs to scale, and draw it in code from the
start.**

## Manifest setup

### Finding real device IDs, resolutions, and capabilities

Don't guess device IDs or resolutions from marketing names — the _installed
Connect IQ SDK_ caches exact per-device metadata locally, and it's far more
reliable than scraping developer.garmin.com (many pages there render via JS
and return an empty shell to plain fetches):

```
%APPDATA%\Garmin\ConnectIQ\Devices\<deviceId>\compiler.json
%APPDATA%\Garmin\ConnectIQ\Devices\<deviceId>\simulator.json
```

`compiler.json` per device has the exact fields you need:

- `deviceId` — the literal string to put in `<iq:product id="...">`
- `resolution.width` / `resolution.height`
- `deviceFamily` — e.g. `"round-416x416"` — this is the exact string used for
  resource-qualifier folder names (see below)
- `deviceGroup` — human-readable API level summary, e.g. `"API level 5.2"`
- `partNumbers[].connectIQVersion` — precise minimum API level per hardware revision
- `imageFormats` — which bitmap `packingFormat` values this device actually
  supports (see the packingFormat gotcha below); **this field may be entirely
  absent**, meaning the device supports no override format at all

`simulator.json` has `appStorageCapacity` (bytes) — the actual installed-app
size budget per device. All devices checked in this project had **10 MB**.

To enumerate all devices matching a resolution/shape, loop the `Devices`
folder in PowerShell and parse each `compiler.json` — much faster and more
accurate than manual lookups. Example (round, 416×416):

```powershell
$devicesRoot = "$env:APPDATA\Garmin\ConnectIQ\Devices"
Get-ChildItem -Path $devicesRoot -Directory | ForEach-Object {
    $compilerPath = Join-Path $_.FullName "compiler.json"
    if (Test-Path $compilerPath) {
        $json = Get-Content $compilerPath -Raw | ConvertFrom-Json
        if ($json.resolution.width -eq 416 -and $json.resolution.height -eq 416) {
            [PSCustomObject]@{ DeviceId = $json.deviceId; Family = $json.deviceFamily; Group = $json.deviceGroup }
        }
    }
} | Sort-Object DeviceId | Format-Table -AutoSize
```

Caveat: this only reflects devices the local SDK has actually cached (i.e.
been downloaded via the SDK Manager at some point) — it may not be the full
universe of matching Garmin devices if some haven't been synced locally.

### API level vs. actual feature support — these are NOT the same thing

A device's reported API level is a floor, not a guarantee that every module
introduced at-or-below that level actually works. Two concrete examples hit in
this project:

- `Toybox.Application.WatchFaceConfig` (the native on-device "editable watch
  face" complication picker) is `Since: API Level 5.1.0`, but its own
  documented device-compatibility list only includes fēnix 8/9-and-newer,
  Venu 4, Forerunner 170+, etc. — **not** venu2 or any of this project's other
  devices, even though they're all ≥ 5.0.0. Don't build against a feature just
  because the API level matches; check that specific class's own "Compatible
  Devices" list (or the device's `compiler.json`, if the field exists).
- Bitmap `packingFormat="png"` (or `"jpg"`) is silently downgraded to
  `"default"` on any device whose `compiler.json` lacks an `imageFormats`
  list (e.g. `instinct3amoled50mm`) — same underlying lesson: a feature that
  works fine on your primary test device can be quietly unavailable elsewhere.
  - `ActivityMonitor.Info` fields are not a fixed set present on every device —
    `floorsClimbed` in particular (needs a barometric altimeter) is **entirely
    absent** from the compiled API on some watches (e.g. `vivoactive6`), not
    just `null`. Accessing it directly crashes with `Could not find symbol
'floorsClimbed'` — a `!= null` check does not catch this, because the
    symbol itself doesn't exist to read. The fix is a capability check before
    the access: `if (info has :floorsClimbed) { ... }`. This applies to any
    optional `Info` field, not just this one — check with `has`, not just
    null, for every field a user can pick via a settings menu, since you can't
    know in advance which of your target devices lack which sensor.

**If you let users pick which stat drives a complication/data field**, guard
this in two places, not one:

1. Where you _render_ the value — `has`-check as above, falling back to a
   value you know is universal (this project falls back to whatever slot 0
   represents) rather than showing a permanent placeholder.
2. Where you _populate the picker_ — filter the same `has` check into the
   list of choices you offer, so an unsupported field is never selectable in
   the first place. Guarding only the render path still lets a user actively
   choose something broken and wonder why it's stuck at a placeholder value
   forever; guarding only the picker still leaves a stored _default_ value
   that could reference something a given device doesn't support. Both
   checks should call the same shared function so they can't drift out of
   sync with each other.

### Permissions actually needed

- `SensorHistory` — for heart rate (`SensorHistory.getHeartRateHistory()`) and
  body battery (`SensorHistory.getBodyBatteryHistory()`).
- Nothing else was needed. `ActivityMonitor` (steps/distance/floors/
  calories/intensity minutes) and `Weather.getCurrentConditions()` require no
  manifest permission at all.
- `Toybox.Complications` (the older, `Since: API Level 4.2.0` subscription
  API for pulling complication _data_, distinct from the on-device _picker_
  UI above) needs a `ComplicationSubscriber` permission — but this project
  doesn't use that API. Complication data is read directly from
  `ActivityMonitor`/`SensorHistory`/`Weather` instead, which is simpler and
  needs no extra permission for anything used here.

## Resource-qualifier folders (per-resolution asset overrides)

Connect IQ resolves resources per target device using folder-name qualifiers,
similar to Android:

```
resources-<qualifier>/<resource-type>/...
```

Qualifiers: `resources-<deviceId>` (device-specific), `resources-round` /
`resources-rectangle` (shape), `resources-round-416x416` (shape+size — this is
literally the device's `deviceFamily` string from `compiler.json`). Device
qualifiers cannot combine with family qualifiers in the same folder name.
More specific always wins (device > sized-family > bare shape).

This project has one override folder, `resources-round-466x466/`, containing
`drawables/` and `images/` subfolders that redeclare the _same resource ids_
(`BackgroundImage`, `LeoBackgroundImage`) pointing at larger source images —
so `Rez.Drawables.BackgroundImage` resolves to the right file automatically
per device, with zero code branching.

### Hibiscus Analog project's actual target device list

Unlike Aquarius above (one override folder, base folder as fallback for
everything else), **Hibiscus Analog's `manifest.xml` targets 41 devices covering
exactly 5 round resolutions, and every one of the 5 has its own fully
self-contained `resources-round-<W>x<H>x/` folder** (drawables _and_ fonts) —
the base `resources/` folder deliberately declares no backgrounds, icons, or
custom fonts at all (only `LauncherIcon`, which isn't resolution-qualified).
Verified by checking each device's actual `deviceFamily` in its local
`compiler.json` (per the PowerShell technique above), not by guessing from
resolution numbers in the marketing name — a few devices with similar names
land in different buckets (e.g. `epix2` is 416 but `epix2pro51mm` is 454).

If more devices get added to the manifest later, re-run that same
`compiler.json` check before assuming they land in an existing bucket — don't
guess. A device that doesn't match any of the 5 qualifier folders below would
silently get nothing for `BackgroundImage`/icons/fonts (empty base
declarations), not a fallback to one of these sizes.

| Qualifier folder | Reference px | Devices |
|---|---|---|
| `resources-round-360x360` | 360 | `fr265s`, `venu2s` |
| `resources-round-390x390` | 390 | `approachs50`, `approachs7042mm`, `descentmk343mm`, `epix2pro42mm`, `fr170`, `fr170m`, `fr57042mm`, `marq2`, `marq2aviator`, `venu3s`, `venu441mm`, `vivoactive5`, `vivoactive6` |
| `resources-round-416x416` | 416 (UiScale reference size) | `d2airx10`, `d2mach1`, `epix2`, `epix2pro47mm`, `fenix843mm`, `fenix943mm`, `fenix9pro43mm`, `fenixe`, `fr265`, `venu2`, `venu2plus` |
| `resources-round-454x454` | 454 | `approachs7047mm`, `d2mach2`, `d2mach2pro`, `descentmk351mm`, `epix2pro51mm`, `fenix847mm`, `fenix8pro47mm`, `fenix947mm`, `fenix9pro47mm`, `fr57047mm`, `fr965`, `fr970`, `venu3`, `venu445mm` |
| `resources-round-466x466` | 466 | `fenix9pro51mm` |

41 devices total (2 + 13 + 11 + 14 + 1).

**Important limitation**: this only swaps _which file_ a resource id points
to — it does not, on its own, make bitmap icons/fonts resize with the screen.
Custom fonts and small icon bitmaps in this project are fixed-pixel assets;
only their _positions_ scale via `UiScale` (see below), not their pixel size.
On a device far from the 416 reference resolution, icons/text will be
proportionally a bit small or large. To fully fix that you'd need
per-resolution-tier variants of those assets too (same qualifier-folder
technique), which this project didn't need given how close all target
resolutions are (416-466px).

## Resolution-independent layout: `UiScale`

All hand-drawn layout math was originally tuned as literal pixel offsets
against venu2's 416×416 screen. Rather than rewrite everything as percentages,
`UiScale` scales those same pixel constants to whatever the actual device
resolution is:

```monkeyc
class UiScale {
    private const REFERENCE_SIZE = 416.0;  // must match whatever resolution the constants were tuned on
    var width as Number;
    var height as Number;
    var scaleX as Float;
    var scaleY as Float;

    function initialize(dc as Dc) {
        width = dc.getWidth();
        height = dc.getHeight();
        scaleX = width / REFERENCE_SIZE;
        scaleY = height / REFERENCE_SIZE;
    }

    function x(value as Numeric) as Float { return value * scaleX; }
    function y(value as Numeric) as Float { return value * scaleY; }
    function mirrorX(value as Numeric) as Float { return width - x(value); }
}
```

Instantiate once in `onLayout(dc)` (not per-frame), cache as a view field, then
wrap every layout constant at the point of use: `centerY + _scale.y(SOME_Y_OFFSET)`.

**Picking the reference size matters**: it must equal the resolution the
constants were actually eyeballed against, not an arbitrary "common" size —
otherwise your primary/reference device gets scaled too (shrinking a layout
that was already correct there).

**Gotcha this caught**: when time/date were still in `layout.xml`, their
position was a raw pixel number in the XML with no scaling hook at all — so on
a 466px device, the circles/date (drawn in code, scaled) moved proportionally
while time (from the static layout) stayed pinned to the same absolute row.
Fix was to remove the layout label and draw time manually through `_scale`
too, same as everything else.

## On-device settings: `getSettingsView()` + `Menu2`, not `properties.xml` alone

Two independent, complementary settings mechanisms exist in Connect IQ:

1. **`properties.xml` + `settings.xml`** — auto-generates a settings screen in
   **Garmin Connect Mobile** (the phone app). Works for any device, but
   requires the phone to have synced with the watch, and offers no on-device
   UI by itself.
2. **`AppBase.getSettingsView()`** returning a custom `WatchUi.Menu2` +
   `Menu2InputDelegate` — this is what actually gives you a **menu on the
   watch itself**, reachable without a phone at all (typically via a
   long-press on the watch face, though the exact gesture is device-specific).
   Supported since API 3.2.0 on essentially all devices — much broader than
   the newer native "editable watch face" complication picker.

This project uses **both**, backed by the same `Application.Properties`
values, so either surface changes the same underlying setting:

```monkeyc
// AquariusApp.mc
function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
    return [ new AquariusSettingsMenu(), new AquariusSettingsMenuDelegate() ];
}
```

Note the return type must include `or Null` to exactly match the base class
signature — `getInitialView()`'s signature does not have `or Null`, but
`getSettingsView()`'s does; a mismatch here is a compile error.

`AquariusSettingsMenu.mc` implements a small reusable pattern: a generic
`AquariusValueMenu`/`AquariusValueMenuDelegate` pair that renders any
`(names, values, optional icons)` triple as a single-select list and writes
the chosen value back to a named property, plus a `ToggleMenuItem` for boolean
settings (`Show Weather`). Reuse this pattern for any new "pick one of N"
setting instead of writing a bespoke menu class each time.

**Gotcha, hit twice now: a pushed sub-menu's selection doesn't refresh the
parent item's sub-label.** When the parent menu shows the current value as a
`MenuItem`'s sub-label (e.g. a "Theme" row reading "Red") and selecting it
pushes a second `Menu2` (the actual `AquariusValueMenu` picker) via
`WatchUi.pushView()`, picking a new value there and calling
`WatchUi.popView()` returns to the _same, already-constructed_ parent
`MenuItem` instance — its sub-label was set once back in the parent menu's
`initialize()` and is never re-evaluated on return. The property itself is
written correctly (reopening the picker shows the right one selected), but
the parent row visually still shows the old value until the whole parent menu
is torn down and rebuilt (e.g. backing out of settings entirely). Fix: pass
the parent `MenuItem` instance itself into the picker's delegate (alongside
the names/values arrays) and have `onSelect()` call
`parentItem.setSubLabel(names[index])` before `popView()` — don't rely on the
parent menu re-reading `Application.Properties` on its own, since nothing
triggers it to.

After changing a property from code, call `WatchUi.requestUpdate()`
immediately — the watch face won't otherwise redraw with the new value until
its next natural update tick.

## Complications (the 3 configurable circles)

Each circle's data source is a single integer property (`LeftCircleData`,
`MiddleCircleData`, `RightCircleData`) with values documented once at the top
of both `AquariusView.getComplicationText()`/`getComplicationIcon()` and
`AquariusSettingsMenu.mc` (keep these two comments in sync manually — there's
no shared enum in Monkey C worth the ceremony here):

| Value | Field                | Source                                                |
| ----- | -------------------- | ----------------------------------------------------- |
| 0     | Steps                | `ActivityMonitor.Info.steps`                          |
| 1     | Distance             | `ActivityMonitor.Info.distance` (cm → km)             |
| 2     | Floors Climbed       | `ActivityMonitor.Info.floorsClimbed`                  |
| 3     | Calories             | `ActivityMonitor.Info.calories`                       |
| 4     | Heart Rate           | `SensorHistory.getHeartRateHistory({}).next().data`   |
| 5     | Body Battery         | `SensorHistory.getBodyBatteryHistory({}).next().data` |
| 6     | Intensity Min (Day)  | `ActivityMonitor.Info.activeMinutesDay.total`         |
| 7     | Intensity Min (Week) | `ActivityMonitor.Info.activeMinutesWeek.total`        |

Note `activeMinutesDay` and `activeMinutesWeek` are separate fields (both
`ActivityMonitor.ActiveMinutes`, with `.total`/`.moderate`/`.vigorous`) — easy
to reach for the wrong one.

Each circle is drawn as: black backdrop circle → icon (tinted to the theme
color) → value text → shiny ring bitmap overlay (also tinted, scaled to the
circle's radius via `AffineTransform`, drawn last so it sits on top). See the
ring section below for why it's a separate overlay asset rather than baked
into the background.

## Custom bitmap fonts (BMFont workflow)

Connect IQ's resource compiler does **not** take `.ttf`/`.otf` directly. It
takes a pre-rendered bitmap font: a `.fnt` (AngelCode BMFont format) + a glyph
atlas `.png`, produced by the free **BMFont** tool (Windows, AngelCode). This
project has 4 such fonts:

- `bodoni_small.fnt` / `bodoni_large.fnt` — date and time
- `latin_wide.fnt` — a _genuinely wide_ display face for time (chosen over
  artificially stretching a normal font — see the horizontal-scaling note below)
- `weather-icons-24.fnt` — an icon font (each letter A-I/a-h renders a distinct
  weather pictogram instead of a letter)

Registration is a `<font id="..." filename="....fnt" antialias="true" />` in
`resources/fonts/fonts.xml`; use in code via `Application.loadResource(Rez.Fonts.X)`
then pass the loaded `WatchUi.FontResource` anywhere a `Graphics.FontType` is
expected (`dc.drawText(...)`, or `someTextDrawable.setFont(...)`).

**Sizing an export**: BMFont's "Size" field is not the visible glyph height —
it's closer to the font's em-square. There's no reliable formula; the actual
way to hit a target pixel size is empirical: export, then read the `.fnt`
file's `char id=... height=NN` for a representative glyph (a digit works
well) — that's the _true_ rendered pixel height — and adjust Size up/down and
re-export until it matches. Only export the glyphs you actually need (e.g.
digits + `:` + space for a clock; A-Z + digits + space for a date string) to
keep the atlas small.

**Reference pixel sizes actually used** (useful as sizing anchors — these are
this project's exported line-heights, not universal constants):
`bodoni_small`: `lineHeight=24`. `bodoni_large`: `lineHeight=60`.
`latin_wide`: `lineHeight=64`.

**System font sizes for comparison** (venu2, 416×416; every device has its
own table in its `compiler.json`/device-reference page — don't assume these
numbers hold elsewhere): `FONT_XTINY`=32px, `FONT_TINY`=43px, `FONT_SMALL`=49px,
`FONT_MEDIUM`=58px, `FONT_LARGE`=67px, `FONT_NUMBER_MILD`=82px,
`FONT_NUMBER_MEDIUM`=105px, `FONT_NUMBER_HOT`=154px. These are _line heights_,
not glyph heights — actual digit height is usually ~65-75% of the number
shown. `FONT_XTINY` is the smallest built-in font; there is nothing smaller
without a custom font.

**Vector/scalable fonts (`Graphics.getVectorFont()`) are not a universal
fallback** — the function exists since API 4.2.1, but whether it returns
anything depends on the device actually shipping scalable glyph data. Check
a device's own reference page/font table for entries marked "Scalable"
before relying on it; venu2, for instance, has none (`getVectorFont()` would
return `null` for every face on that device). Custom BMFont assets were used
instead specifically because they work on every device, not just newer ones.

**Horizontal-only scaling / stretching text**: there's no built-in way to
stretch just one axis of rendered text. BMFont's `stretchH` field is
misleadingly named — it scales the font _vertically_ at export, not
horizontally. Real options, in order of preference: (1) find/export a
genuinely condensed or wide _variant_ typeface (what this project did —
`latin_wide.fnt` — looks better than a mathematically stretched regular
weight, since stroke widths stay optically correct); (2) render to an
offscreen `BufferedBitmap` and draw it back via `drawBitmap2` with a
non-uniform `AffineTransform.setToScale(sx, sy)`; (3) hand-edit `xadvance`
values in the `.fnt` for letter-spacing only (doesn't change glyph shape).

## Icons: SVG source quirks

Source SVGs must use a literal hex color (`fill="#FFFFFF"`), **not**
`fill="currentColor"` — Connect IQ's SVG-to-bitmap compiler doesn't understand
the CSS keyword and will render nothing/black for it. Every icon in this
project needed that one-line fix after being dropped in.

### The `tintColor` / color-palette exception

`dc.drawBitmap2(x, y, bitmap, { :tintColor => color })` lets you recolor a
single bitmap asset at runtime (used everywhere here: icons, the ring, per
circle/theme). Two gotchas:

1. It throws **`Exception: Source must not use a color palette`** on many
   compiled SVG bitmaps, because the compiler gives them an implicit indexed
   palette by default. Fix: add `packingFormat="png"` to that `<bitmap>`
   declaration — forces non-palette output.
2. That fix is itself **not universal** — see the manifest section above.
   Some devices' compiler profiles (checked via `compiler.json`'s
   `imageFormats` field) don't support any override packing format at all, and
   will silently fall back to `"default"` (likely re-introducing the palette).
   There's no code-side guard for this; it can only be confirmed by building
   for that specific device and checking for the compiler warning
   (`Packing format 'X' is not supported by device 'Y'. The default format
will be used.`) or visually inspecting the result.

`tintColor` recolors based on the source image's luminance/alpha, so a single
grayscale asset with baked-in shading (a "shiny" highlight/shadow gradient, for
example) recolors convincingly per theme while keeping its light/dark
variation — this is how the ring overlay gets a different color per theme from
one source image, without needing per-theme art.

## Backgrounds: JPEG over PNG, and why

Background photos (Aquarius/Leo themes) were shipped as PNG originally
(~330-435 KB each) and switched to JPEG (`packingFormat="jpg"`, quality 85) —
a **~6-8× size reduction** (e.g. 322.8 KB → 46.6 KB) with no visible quality
loss for a full-bleed photographic background. This matters a lot once you're
planning multiple theme variants: all target devices here cap installed app
size at **10 MB** (`simulator.json` → `appStorageCapacity`), and each device
only bundles the resolution variant matching _it_ (via the qualifier-folder
system above) — so the real budget per device is `(number of themes) ×
(one background's compressed size)`, not every theme × every resolution.

Same packingFormat-support caveat as above applies: a device with no
`imageFormats` entry will silently keep backgrounds in default/uncompressed
packing regardless.

## The ring overlay: why it's a separate asset, not baked into the background

Original design put a decorative ring directly into each theme's background
image. Problem: the ring's position had to be pixel-identical across every
theme image for the code-drawn icon/text to land inside it correctly — fragile
and hard to keep in sync as more themes get added. Fix: the ring became its
own bitmap resource, drawn last, positioned and sized entirely in code
(`x - radius, y - radius`, scaled via `AffineTransform` to `radius * 2`), and
tinted to the theme color like any other icon. This decouples ring
registration from background art entirely — any future theme just needs a
background image, no ring alignment work.

**Preparing a ring/badge asset supplied as an opaque photo**: if you're
handed something like a product photo of a ring/bezel with a solid black
background (not real transparency), you need to build an actual alpha
channel, not just color-key out near-black pixels — the ring's own shadowed
regions are also near-black, so naive thresholding would punch holes in the
ring itself. The approach that worked:

1. Detect the ring's center and inner/outer radius empirically, by scanning a
   center row/column of the source image for luminance transitions (the
   background and the inner "hole" are both flat black, but reliably
   distinguishable from the bright metal band along that scan line).
2. Build a new 32bpp ARGB image where alpha is 0 outside the outer radius and
   inside the inner radius (with a ~2-3px feathered ramp at each boundary for
   antialiasing), and unchanged everywhere in between — this preserves the
   ring's own shading instead of flattening it.
3. Crop tightly to the outer radius, then downscale to whatever size it will
   actually render at on-device (a multi-megapixel source photo has no reason
   to ship at full resolution — this one went from 1254×1254 down to 200×200,
   932 KB → 30 KB, since it only ever renders at ~100-160px).

If a foreground overlay needs to sit on top of a variable background and show
through to it, restore a plain solid-color backdrop _underneath_ the
foreground content (icon/text) via `dc.fillCircle`/similar, drawn before the
foreground and before the transparent-holed overlay — otherwise legibility
depends on whatever happens to be behind it that frame.

## Weather

`Weather.getCurrentConditions()` (guard with
`Weather has :getCurrentConditions` for older devices) returns temperature in
**Celsius always**, regardless of the device's unit setting — convert manually
based on `System.getDeviceSettings().temperatureUnits ==
System.UNIT_STATUTE`. No manifest permission required.

`conditions.condition` is one of 54 `Weather.CONDITION_*` values — Garmin does
not group these into a small icon set for you. This project's approach: pick
(or design) an icon font/asset set covering a handful of buckets (here: clear,
partly cloudy, cloudy, rain, thunderstorm, snow, sleet/mixed, fog — 8 buckets,
optionally ×2 for day/night), then write one explicit `if/else if` mapping
function from all 54 constants down to that small set. There's no shortcut —
get the full constant list from the API docs once and map deliberately; don't
guess which of the 54 are "close enough" to which bucket without seeing them
all (many are near-duplicates like `CONDITION_SHOWERS` vs
`CONDITION_LIGHT_SHOWERS` vs `CONDITION_SCATTERED_SHOWERS` that all belong in
the same bucket).

This project's icon font maps day-condition glyphs to ASCII letters `A`-`I`
and night variants to `a`-`h` (one condition, `CONDITION_CLOUDY`-equivalent
"very cloudy", has no night pairing — 9 day + 8 night = 17 glyphs total). Only
the day set is wired up currently; a day/night switch would need to compare
current time against sunrise/sunset (not implemented here).

## Multi-theme architecture

A single integer `Theme` property drives three independent things
simultaneously, each keyed off the same value in its own place:

1. **Background image** — `AquariusBackground.draw()` re-checks the `Theme`
   property every draw call, but only calls `Application.loadResource()` when
   the value actually _changed_ since last time (compares against a cached
   `_loadedTheme` field first) — loading a bitmap resource is not free, and
   you don't want to do it every single frame when the theme is static 99.9%
   of the time.
2. **Icon/ring tint color** — a small `getThemeIconColor()` lookup
   (`if theme == 1: return LEO_COLOR; return AQUARIUS_COLOR`).
3. **Which physical file a background resource id points to** — handled at
   the resource level per-device-resolution (qualifier folders), completely
   orthogonal to the _theme_ switch above; a given theme's background still
   needs a per-resolution variant if you support multiple screen sizes.

Adding a new theme = one new background image (converted to JPEG, one variant
per supported resolution tier), one new `<listEntry>` in the phone-side
settings list, one new named color constant, and one new branch in each of
the two lookup functions above. Nothing else in the drawing code changes.

## Localization: language-qualified strings do NOT fall back to the base file

The `resources-<lang>/` qualifier folders used for drawables/fonts (see above)
silently fall back to the base `resources/` folder for any resource id a
specific folder doesn't redeclare — that's how `LauncherIcon` works being
declared only once project-wide. **`resources-<lang>/strings/strings.xml`
does not behave the same way.** Omitting a string id there (expecting it to
inherit the base English value) produces a real build warning per missing id,
per device, e.g.:

```
WARNING: d2mach2pro: String id 'AppName' undefined for language 'hun'.
```

This was hit by deliberately leaving `AppName` out of every translated
`resources-<lang>/strings/strings.xml` (reasoning: it's a brand name, keep it
English everywhere, let it inherit) — it does not inherit. Every
language-qualified `strings.xml` must fully redeclare **every** string id the
code/menus actually reference, including ones you don't want translated
(`AppName` included) — just repeat the same English value verbatim in that
case rather than omitting the id.

Folder naming matches the exact 3-letter code used in `manifest.xml`'s
`<iq:language>` entries (Garmin's own codes, not always standard ISO 639-2:
`fre`/`deu`/`dut` rather than `fra`/`ger`/`nld`) — e.g. `<iq:language>jpn</iq:language>`
pairs with `resources-jpn/strings/strings.xml`.

## Always-on display (AMOLED sleep mode): `_isAwake` flag in `onUpdate()`

Many of this project's target devices (venu, epix, d2mach, vivoactive,
fr965/970, etc.) are AMOLED and support an always-on low-power display mode —
and per Garmin's watch-face UX guidelines, users can disable the
raise-to-wake gesture entirely, so an AMOLED watch face **is expected to
implement always-on mode**, not treat it as optional polish.

**Use an `_isAwake` boolean, not `onPartialUpdate()`.** On AMOLED, the system
keeps calling the normal `onUpdate(dc)` in always-on mode (once a minute) —
it does not switch to `onPartialUpdate()`, which is the MIP/transflective
once-per-second mechanism. A first attempt here implemented the low-power
frame in `onPartialUpdate()`; `onUpdate()` kept drawing the full photo
background in sleep and the simulator reported ~32% luminance. The pattern
that works (and that every other watch face built in these projects uses):

```monkeyc
private var _isAwake as Boolean = true;

function onExitSleep() as Void { _isAwake = true;  WatchUi.requestUpdate(); }
function onEnterSleep() as Void { _isAwake = false; WatchUi.requestUpdate(); }

function onUpdate(dc as Dc) as Void {
    if (!_isAwake) {
        drawAlwaysOn(dc);   // minimal frame, see constraints below
        return;             // skip View.onUpdate() so the background photo isn't drawn
    }
    View.onUpdate(dc);
    // ...full-detail drawing
}
```

Garmin's guidelines for what the always-on frame may contain:

- Updates happen roughly **once a minute**.
- Each update may light **no more than ~10% of the display's pixels** —
  immediately rules out redrawing the full photographic background or the
  colored metric rings; this project draws solid black (off pixels on AMOLED),
  the hour marks, and the real hour/minute hand shapes as thin accent-colored
  outlines (traced edge by edge — `Dc` has no `drawPolygon`) rather than filled.
- Avoid large white/blue areas — use light gray instead (`Graphics.COLOR_LT_GRAY`
  here, not the theme accent colors or white).
- No seconds hand in this mode (there's nothing meaningful to tick once a
  minute anyway, and this project hides it entirely rather than showing a
  stale frozen position).
- Minimize perfectly static elements (hand pivot, numerals that never move)
  for burn-in; where one must exist, nudge it a few pixels (Garmin suggests
  up to 4px) on a rotation rather than pinning it to the same pixels forever
  — implemented here as a small lookup table of (dx, dy) offsets indexed by
  the current minute.

No manifest change or extra permission is needed. Calling
`WatchUi.requestUpdate()` in both sleep callbacks makes the switch between
the two frames immediate rather than waiting for the next natural tick.

Source for these specific numbers: Garmin's watch-face UX guidelines page
(`developer.garmin.com/connect-iq/user-experience-guidelines/watch-faces/`) —
like other pages on that site it renders via client-side JS and returns an
empty shell to a plain fetch; routing through a readability proxy
(`https://r.jina.ai/<url>`) got the actual guideline text.

## Connect IQ Store submission: image validation gotchas

Submitting a new app through the Store's web portal (apps.garmin.com developer
submission form) surfaces very unreliable error messages for image problems —
the on-screen text is often generic or flat-out misleading, and multiple
unrelated root causes can produce the same wording. Don't trust the UI text;
diagnose from the actual network traffic instead.

### Diagnose via the browser Network tab, not the UI error text

The submission form shows things like "The icon format is invalid." or "Sorry,
your message couldn't be submitted because we're having trouble communicating
with our servers" for a wide range of unrelated failures, and never says which
field/file is actually at fault. The real signal is in DevTools (F12) → Network
tab, on the failed `POST` request made when you click Submit:

- **Response body** is JSON with a machine-readable `code` and `details`, e.g.
  `{"code":"ICON_INVALID_CONTENT","details":"The icon has invalid format"}` or
  `{"code":"SCREENSHOT_INVALID_CONTENT","details":"One of the screenshots has
  an invalid format"}` — this tells you *which field* actually failed, which
  the UI never does.
- **Request payload** (multipart form-data) shows the real field names and
  which of your files map to them: the small square image goes as `iconFile`,
  gallery images as repeated `screenshotFiles` parts, and — surprisingly — the
  hero image is *not* a separate file part at all, it's base64-encoded inline
  inside the `appMetadata` JSON blob's `heroImageBase64Encoded` field.

This confirmed, in this project, that the "icon" the Store means is whatever
you upload as the small square Cover-style image — not the compiled
`LauncherIcon` bitmap baked into the `.iq`, and not a separate optional
on-device icon (that field really is optional and can stay empty without
causing this).

### Root cause #1: AI-generated images carry a metadata block Garmin's validator can't handle

Images exported from AI image generators (ChatGPT, and most similar tools)
embed a JPEG `APP11` marker (`0xFFEB`) segment carrying C2PA "Content
Credentials" provenance metadata — often tens of KB. This is fully valid per
the JPEG spec, and normal image viewers/editors don't even surface it, but
Garmin's Store upload validator chokes on it and rejects the file with a
generic invalid-format error that gives no hint metadata is the problem.

**How to check**: dump the file's JPEG marker segments (walk `0xFFD8`, then
each `0xFFxx <len>` marker until `0xFFDA`/SOS). A clean file looks like
`FFE0 (JFIF), FFDB, FFDB, FFC0, FFC4×4, FFDA`. A tainted one has an extra
`FFEB` marker near the start, often 20-30 KB alone:

```powershell
function Get-JpegMarkers($path) {
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $markers = New-Object System.Collections.ArrayList
    $pos = 2
    while ($pos -lt $bytes.Length - 1) {
        if ($bytes[$pos] -ne 0xFF) { break }
        $marker = $bytes[$pos+1]
        if ($marker -eq 0xD8 -or $marker -eq 0xD9) { $pos += 2; continue }
        if ($marker -eq 0x01 -or ($marker -ge 0xD0 -and $marker -le 0xD7)) { $pos += 2; continue }
        $lenBytes = New-Object byte[] 2
        [Array]::Copy($bytes, $pos+2, $lenBytes, 0, 2)
        [Array]::Reverse($lenBytes)
        $len = [BitConverter]::ToUInt16($lenBytes, 0)
        [void]$markers.Add("FF{0:X2} len={1}" -f $marker, $len)
        if ($marker -eq 0xDA) { break }
        $pos += 2 + $len
    }
    return ($markers -join ", ")
}
Get-JpegMarkers "path\to\image.jpg"
```

.NET's `System.Drawing.Bitmap.PropertyIdList` does **not** reliably surface
this marker (it's not a standard EXIF/ICC property GDI+ enumerates), so
checking `PropertyIdList` alone is not enough to rule this out — walk the raw
marker segments instead, or just always strip/re-encode images sourced from
an AI generator before uploading anywhere with strict validation.

**Fix**: re-encode the image so the `APP11`/C2PA segment is dropped.

### Root cause #2: a metadata-stripping tool can itself produce a non-standard JPEG

`sharp` (Node/libvips — see the "no ImageMagick/Inkscape available" note
below) was used to strip the bad marker by re-encoding, e.g.:
`npx --yes sharp-cli -i in.jpg -o out.jpg -q 92`. That successfully removes
the `FFEB` block — **but its default JPEG encoder also omits the standard
`FFE0` JFIF `APP0` header entirely**, producing a file that starts
`FFD8 FFDB ...` instead of `FFD8 FFE0 ... FFDB ...`. This is still technically
a valid baseline JPEG, but non-standard enough that Garmin's validator flagged
it too (this time as `SCREENSHOT_INVALID_CONTENT` instead of the earlier
`ICON_INVALID_CONTENT` — same underlying "not a real-enough JPEG" complaint,
different field). The fix that actually resolved it project-wide was
re-saving through **Windows GDI+** instead, which reliably writes a standard
JFIF header:

```powershell
Add-Type -AssemblyName System.Drawing
$jpegCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
$encParams = New-Object System.Drawing.Imaging.EncoderParameters(1)
$encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [int64]92)
$img = [System.Drawing.Bitmap]::FromFile($path)   # decodes fine even without a JFIF header
$img.Save($tmpPath, $jpegCodec, $encParams)        # writes a proper FFE0 JFIF header
$img.Dispose()
```

Practical takeaway: after using any re-encode tool to strip bad metadata,
**re-verify the output's raw marker/chunk structure** (don't just trust that
"no errors thrown" means the file is now acceptable) — a fix for one
validator complaint can introduce a different, unrelated one.

### Store image specs actually confirmed working (this project)

| Slot | Field name (multipart) | Format | Dimensions | Size cap |
|---|---|---|---|---|
| Icon / Cover | `iconFile` | JPG **or** PNG (indexed/palette PNG is fine) | 500×500 | 300 KB |
| Screenshots | `screenshotFiles` (repeated) | JPG | ~640×320 (2:1) worked | 150 KB |
| Hero | inline base64 in `appMetadata.heroImageBase64Encoded`, not a file part | JPG | 1440×720 exactly (2:1) | no hard cap hit at ~380 KB |

Format alone (JPG vs PNG, indexed vs truecolor) was a red herring for most of
this investigation — once every image's marker/chunk structure was clean, the
same JPG/PNG choices that had earlier been rejected worked fine. When an image
validation error persists after fixing the file you think is at fault, check
whether *another* file in the same multipart submission is still tainted —
Garmin's error messages don't reliably attribute the failure to the right
field (a PNG icon upload once came back with a *screenshot* error caused by a
different file entirely).

### "Signature check failed" next to Manifest AppID/Status can be stale UI state

The app-status panel on the portal (`Manifest AppID: ..., Status: Verified,
Signature check failed.`) reflects the result of a specific upload attempt.
Refreshing the page and re-uploading without a full reload can leave this
stale. Signature verification is an automated cryptographic check done
immediately on upload, not something a human reviewer re-evaluates later — if
a genuinely fresh upload (new tab, not just refresh) lets you proceed all the
way through the form to a final Submit click, and *that* attempt only fails on
something unrelated (like an image), the earlier signature failure was almost
certainly stale, not a real developer-key mismatch. Regenerating the app's
manifest UUID is **not** the right response to this even if it were real — the
UUID and the code-signing key are unrelated mechanisms, and changing the UUID
makes the portal treat it as a different app entirely.

### `sharp-cli` (Node) as a Windows SVG-to-PNG / image-processing fallback

The "Windows/PowerShell scripting gotchas" section below predates this and
says no ImageMagick/Inkscape was available or needed. For rasterizing SVG
source assets to PNG (e.g. producing a Store icon from a `launcher_icon.svg`)
or for finer-grained JPEG/PNG re-encoding than `System.Drawing` conveniently
exposes, `sharp` (Node/libvips, via `npx --yes sharp-cli ...`) worked well and
needed no separate install — this machine already had Node available. Useful
invocations:

```powershell
# Rasterize an SVG to an exact PNG size
npx --yes sharp-cli -i icon.svg -o icon.png resize 500 500

# Strip metadata / re-encode a JPEG (see JFIF caveat above — verify markers after)
npx --yes sharp-cli -i in.jpg -o out.jpg -q 92

# Palette-quantize a PNG to shrink it (produces indexed/colorType 3 output)
npx --yes sharp-cli -i in.png -o out.png --palette --colors 256 -c 9

# Force truecolor (non-indexed) PNG output even from an already-quantized source
npx --yes sharp-cli -i in.png -o out.png --no-palette
```

Multiple `sharp-cli` commands cannot be chained in one invocation the way the
`--help` examples imply (`resize 500 500 flatten` fails with "Unknown argument:
flatten") — each positional command needs its own separate invocation, piping
through an intermediate file.

## Practical checklist for a new project like this

1. `git init`, add a `.gitignore` excluding `bin/` and other build output.
2. Decide the actual target device list using the local SDK's `compiler.json`
   cache (see above), not guesses from marketing names — and pin down which of
   those share a resolution/shape family for qualifier-folder planning.
3. Start all layout math as manual `dc.draw*()` calls parameterized through a
   `UiScale`-style helper from day one — don't put anything that needs to
   scale into `layout.xml`.
4. Centralize every color and every layout offset as named constants at the
   top of the view class, grouped under `// ---- Colors ----` / `// ----
Layout ----` comments — this was a specific, explicit ask partway through
   this project and made every subsequent tweak trivial.
5. For any bitmap you'll want to recolor at runtime, add
   `packingFormat="png"` up front and expect to hit the palette exception
   otherwise; budget time to verify it on non-primary target devices.
6. For custom fonts, get BMFont, export only the needed glyph set, and verify
   actual pixel size via the `.fnt` file's own `height` fields rather than
   trusting the tool's "Size" input.
7. Ship photographic backgrounds as JPEG, not PNG, from the start.
8. Build the settings system on `Application.Properties` from the beginning,
   with **both** a `properties.xml`/`settings.xml` (phone) definition and a
   `getSettingsView()`-based on-device `Menu2` UI reading/writing the same
   property keys, using one generic reusable "pick one of N" menu/delegate
   pair rather than a bespoke class per setting.
9. If theming (multiple backgrounds/palettes) is a goal, decide the `Theme`
   property and the three-places-it's-consumed pattern above before adding a
   second theme, not after.

## Windows/PowerShell scripting gotchas (asset prep)

Several image-processing steps in this project were done via PowerShell +
.NET (`System.Drawing`) rather than external tools. Two non-obvious bugs cost
real debugging time and are worth avoiding proactively:

- **`New-Object SomeType($a * $b, $c)` silently mis-parses.** PowerShell does
  not evaluate inline arithmetic inside a `New-Object Type(...)` argument
  list the way it looks like it should — it throws
  `"[System.Object[]] does not contain a method named 'op_Multiply'"`.
  Always precompute expressions into a plain variable first, then pass bare
  variables: `$w = $width * $scale; New-Object System.Drawing.Bitmap $w, $h`
  (also prefer the comma-argument form over parens for `New-Object` generally).
- **Windows filesystem paths are case-insensitive.** Two output files named
  e.g. `glyph_A.png` and `glyph_a.png` are _the same file_ — the second write
  silently overwrites the first, and reading either path returns whatever was
  written last. When batch-exporting many small assets by a label that might
  differ only by case (letters, in this case literal BMFont character codes),
  key filenames by something case-distinct (e.g. the numeric character id)
  instead.
- `Add-Type -AssemblyName System.Drawing` + `[System.Drawing.Bitmap]::FromFile`
  / `LockBits` is sufficient for everything done here (format conversion,
  quality-controlled JPEG re-encoding, per-pixel alpha masking, cropping,
  resizing) — no external tool (ImageMagick etc.) was available or needed.
  Don't reach for a bare `convert` command on Windows — it resolves to the
  built-in partition-conversion utility, not ImageMagick.

## Where to verify anything above that seems stale

This file reflects the state of Connect IQ tooling/docs as explored during
this project. Before relying on a specific claim above for a _new_ decision:

- Re-check `compiler.json`/`simulator.json` for the actual current device set
  (a locally-cached SDK can be out of date).
- Re-check a class's own API doc page for "Since" + "Compatible Devices"
  rather than assuming API-level compatibility implies feature support.
- Garmin's docs site (`developer.garmin.com/connect-iq/...`) frequently
  renders via client-side JS; a plain fetch can return an empty nav shell.
  Fetching through a readability proxy (e.g. `https://r.jina.ai/<url>`) worked
  reliably when the direct fetch didn't.
