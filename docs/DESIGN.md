---
name: Peeko
description: A black notch that behaves like Apple shipped it, with a small friend called Pip.
colors:
  surface: "#000000"
  text: "#FFFFFF"
  text-secondary: "rgba(255, 255, 255, 0.55)"
  card: "rgba(255, 255, 255, 0.07)"
  card-hover: "rgba(255, 255, 255, 0.11)"
  button: "rgba(255, 255, 255, 0.18)"
  orange: "#FF9F0A"
  green: "#30D158"
  red: "#FF453A"
  yellow: "#FFD60A"
  blue: "#0A84FF"
  neon-cyan: "#00F0FF"
  neon-pink: "#FF2A9D"
  neon-violet: "#9D4DFF"
  brutal-edge: "#F5F5F5"
  airdrop: "#0F385C"
typography:
  display:
    fontFamily: "Bricolage Grotesque"
    fontSize: 40px
    fontWeight: 100
  headline:
    fontFamily: "Bricolage Grotesque"
    fontSize: 26px
    fontWeight: 600
  title:
    fontFamily: "Bricolage Grotesque"
    fontSize: 15px
    fontWeight: 600
  body:
    fontFamily: "Bricolage Grotesque"
    fontSize: 13px
    fontWeight: 400
  label:
    fontFamily: "Bricolage Grotesque"
    fontSize: 11px
    fontWeight: 500
rounded:
  inner: 9px
  card: 14px
  drop: 20px
  alert: 30px
  notch: 46px
  full: 9999px
spacing:
  gap: 8px
  card-padding: 10px
  tile-gap: 10px
  body-top: 10px
components:
  circle-button:
    backgroundColor: "{colors.button}"
    textColor: "{colors.text}"
    rounded: "{rounded.full}"
    size: 44px
  quick-action:
    backgroundColor: "rgba(255, 159, 10, 0.15)"
    textColor: "{colors.orange}"
    rounded: "{rounded.full}"
    height: 26px
    padding: 0 9px
  tool-card:
    backgroundColor: "{colors.card}"
    textColor: "{colors.text}"
    rounded: "{rounded.inner}"
    height: 26px
    padding: 0 6px
  launcher-tile:
    backgroundColor: "{colors.card}"
    textColor: "{colors.text}"
    rounded: "{rounded.card}"
    height: 76px
  panel-card:
    backgroundColor: "{colors.card}"
    rounded: "{rounded.card}"
    padding: 10px
  allow-button:
    backgroundColor: "{colors.text}"
    textColor: "{colors.surface}"
    rounded: "{rounded.full}"
    height: 28px
---

# Design System: Peeko

All numbers are in points. Constants live in `../Sources/NotchKit/Core/IslandMetrics.swift` and
`../Sources/NotchKit/Views/Theme.swift`; change them there, then update this file. The front
matter describes the Black theme at the Large size; the other four themes are below.

## Overview

**Creative North Star: "The notch Apple forgot, with a face."**

The goal: someone who owns an iPhone should look at the notch and assume Apple shipped it. Peeko
is a tool people glance at for a second and go back to work, so it earns its place by being quick,
quiet and exact. Pip is the one playful thing in it, and stays playful by staying small.

**Key Characteristics:**
- Pure black that grows out of the camera, so the hardware and the software read as one shape.
- White text, grey cards, and colour only where it means something.
- Springs that can be interrupted, and nothing that loops while you work.
- One way to do each thing: one card, one press, one page marker.
- One character with two eyes. No mouth, no popups, no sound.

## Colors

Dark-mode system colours, since the surface is always black.

| Role | Colour |
|---|---|
| Timer | systemOrange `#FF9F0A` |
| Call, charging, camera | systemGreen `#30D158` |
| Microphone (non-call apps) | systemOrange `#FF9F0A` |
| Low battery | systemRed `#FF453A` |
| Charging in Low Power Mode | systemYellow `#FFD60A` |
| AirDrop | systemBlue `#0A84FF` |
| Now Playing bars | average colour of the album art, lifted so it reads on black; white for grey art |
| Secondary button fill | 18 % white |
| Neon theme only | cyan `#00F0FF`, pink `#FF2A9D`, violet `#9D4DFF`; cyan and pink also mark a few features (tools, Arcade, Pip's hearts) |
| Brutal theme only | edge white 96 %, plate white 26 %, black keys that turn 11 % grey under the pointer |
| Dot Matrix only | monochrome, with red `#E62629` for what's urgent and unlit dots at 7.5 % white |

**The One Meaning Rule.** A colour says what a thing is (orange is time, green is live or good, red
is urgent, blue is files and links). It never decorates.

**The Quiet Card Rule.** Cards are white at 7 %, 11 % under the pointer. Never tint a whole card.

## Typography

Each theme has its own bundled typeface (SIL Open Font License, in Support/Fonts), set with
`.notchFont(size, weight:)` and `.numeral(size:weight:)`; Settings keeps SF Pro.

| Theme | Face | Notes |
|---|---|---|
| Black | Bricolage Grotesque | Optical size follows the point size: plain when small, ink traps when big |
| Glass | Outfit | Airy geometric |
| Brutal | Space Grotesk | Big numbers always bold |
| Dot Matrix | Doto | Round dots; never lighter than bold, heaviest and 15 % bigger under 15 pt |
| Neon | Tilt Neon | One weight, drawn 6 % bigger |

Tabular digits are built into every theme font, so changing numbers don't jitter. Don't add
`.monospacedDigit()` in the notch: it rebuilds the font and drops the weight axis.

| Use | Size / weight |
|---|---|
| Compact labels and countdowns | 0.4 × thickness, 11–18, semibold; shrinks to fit its ear |
| Alerts | 14 semibold (headphone name 13) |
| Expanded title | 15 semibold |
| Expanded secondary | 13 regular, 55 % white |
| Expanded timer digits | 42 light |
| Progress times | 11 medium, 55 % white |
| Timer chips | 12 semibold |

**The Weight First Rule.** Make a thing matter with weight, then size. Secondary text is the same
size at 55 % white rather than smaller.

## Layout

### Size modes

| Mode | Scale | Notch ears (default width) | Expanded width | Now Playing height |
|---|---|---|---|---|
| Large (default) | 100 % | 47 pt | 390 pt | 140 pt content |
| Medium | 90 % | 42 pt | 351 pt | 126 pt content |
| Small | 80 % | 38 pt | 312 pt | 112 pt content |

The scale applies to ears, alert ears and height, expanded width, content heights, paddings,
bottom corner radius, the bubble, and every font, icon, button and gap inside. The numbers in the
rest of this file are the Large design. Compact thickness is never scaled below the notch height.

### Notch style (default)

The shape is fused to the top edge of the screen and grows out of the notch.

```
 ──╮                                   ╭──   ← concave shoulders (6 pt compact, 10 pt expanded)
   │  ◉ leading  [ camera ]  trailing ◉ │   ← compact: content in the ears beside the camera
   ╰────────────────────────────────────╯   ← rounded bottom corners
```

| Element | Size | Corners |
|---|---|---|
| Hidden | inside the real notch, fully transparent | — |
| Idle (Show when idle, or the Appearance page open) | exactly the real notch at every size and thickness; on a screen without a notch, notch + 24 wide | bottom 9 on a real notch |
| Hover on the notch | notch + 20 wide, + 3 tall | shoulders 5, bottom 11 |
| Compact | notch + 2 × ear, height = max(thickness, notch height) | shoulders 6, bottom min(0.42 × h, 14) |
| Ear width | `round(h × 1.15) + (width − 180) / 2`, at least 80 % of that slot | — |
| Music ear | slimmer, like the Dynamic Island: max(round(h × 1.03), ear − 14), never wider than the ear (33 at the usual settings, so 245 wide on a 179 pt notch) | — |
| Alert | notch + 2 × max(ear, 128), compact height + 6 | shoulders 6, bottom min(0.42 × h, 16) |
| Expanded | width max(clamp(width + 190, 360, 560), compact + 40); height = notch + 2 + content + 14. Open music is 1.79 × its height wide (the Dynamic Island player's 321 × 179) | shoulders 10, continuous bottom 46 (approvals and other open alerts 30) |
| Minimal bubble | as tall as the compact shape and square, with the shape's own corners: a flat top on the edge and the notch's bottom radius in Notch style, a circle 6 pt right of the pill in Pill style; 4 pt right of the shoulder's tip. It slides out of (and back into) the shape's right side at full height, and its symbol fades in 0.12 s later | — |
| Activity switcher | in an opened live activity (expanded views, and the Stats and AI usage panels), the other live activities, up to 3 in priority order, as 24 pt circles with their minimal view, 4 pt apart, in the strip right of the camera. Never in Home, whose live section already shows them | — |
| Hover lift | 5 % wider and taller (at least +3 each side and +2 at the bottom); the top never moves, and the second activity's bubble moves out with the edge and grows to the same height | — |

Expanded content heights: Now Playing 140 · Timer 76 · Call 72 · Home 84 (144 with media) ·
Drop 100 · Timer done and Clean Keyboard 72. The strip beside the camera stays empty in expanded views.

Hovering the second activity's bubble (or the gap before it) opens that activity, the same way
hovering the shape opens the first one.

### Displays without a notch

External monitors (and Macs without a notch) get a virtual notch at the top centre: 180 pt wide,
as tall as the menu bar but never under 32 pt, so everything sits exactly as it does on a
MacBook. Nothing is drawn while nothing is happening; at rest the shape is retracted into the
top edge of the screen.

* Live activities and alerts grow out of the top edge the same way they grow out of the notch.
* Resting the pointer on the notch's spot for the hover delay (0.4 s by default) slides the notch
  down (notch + 20 wide, + 3 tall). Until then the menu bar underneath keeps its clicks.
* Click it to open Home. With Hover chosen in Settings, it opens Home after another hover delay.
* Moving away slides it back up into the edge.

**Pill** (Settings › Appearance › Displays Without a Notch) swaps that notch for a floating pill,
like the Dynamic Island: no shoulders, 6 pt below the top edge, a 76 pt middle kept clear for
compact content (about 170 × 32 at the usual settings), fully round ends while compact and 46 pt corners when open. At rest it's a
smaller, invisible pill in the same spot, so it grows out of it. Content moves down with it.
MacBook notches are never affected.

### The nook: Home, Tray and Mirror

Clicking the notch opens a fixed-size "nook", the same size for all three tabs so switching never
resizes it.

| Element | Large |
|---|---|
| Width | 560 (or compact + 40 if wider) |
| Body below the camera line | 120, starting 10 below the strip (notch style) so it sits evenly between the strip and the bottom edge |
| Total height, notch style | notch height + 2 + 10 + 120 + 14 = 178 on a 32 pt notch |
| Tabs | in the strip left of the camera; the selected tab shows its name, others an icon |
| Tabs | Home, Tray and Clipboard left of the camera; Notes, Mirror and Settings right of it. Each side gets exactly half the room; if the selected tab's name doesn't fit, every tab on that side shows just its icon |
| Home body | media card (210 wide) on the left; calendar, timers and shortcuts as 30 pt rows on the right |
| Live section | the leftmost section, 196 wide: a call or the mic, playing music, Stats and AI usage, then paused music, two at most. One fills it as a card; two share it as one-row cards, one above the other, and clicking one opens it |
| Tray body | one scrolling row of 52 pt icons with names, a cyan wand on each when there are several; on the right All Tools, Zip and Clear by name (92 pt), and for up to three files of one kind a 148 pt column with the three likeliest tools, always in the same order |
| Tray tools | 26 pt cards, three to a column, one kind of job per column; white names, and only the icon coloured: cyan format and size, orange edit, green take out or protect, grey file basics. Columns share the width, and scroll when they don't fit, fading out at the edge; a mouse wheel scrolls them too |
| Mirror body | 16:9 camera preview on the left, message and button on the right |
| Clipboard body | one scrolling row of 150 pt text cards (4 lines, app and age below), clear button on the right |
| Notes body | one text area filling the body; the panel takes the keyboard only while this tab is open |
| Focus | the timer in orange, like every timer: focus, break and plain share one colour |

Medium and Small scale all of it.

### Elongated layout (1.4.0)

Chosen in Settings › Appearance. Home, Tray and Clipboard stretch across the top of
the screen: 80% of the current display’s logical width, up to 1240 pt, never closer than 40 pt to an edge, and
as short as the standard nook (body 120). The grid and the panels opened from it (Timer,
Calendar, Reminders, Notes, Mirror, Stats) keep their standard size, so the shape narrows as
they open. Display scaling and monitor changes recalculate the width automatically. The panel width
is independent of the Small / Medium / Large control size; widgets retain readable sizes and
scroll horizontally when they do not all fit. On narrow screens, available space takes priority
over the standard nook minimum.

| Element | Large |
|---|---|
| Home | one row of widgets, scrolled sideways, split by 1 pt hairlines at 10 % white, 16 pt either side of each. Blue (`#0A84FF`) is the accent |
| Music 290 | 62 pt artwork, bold title, artist, play/pause and next; a 4 pt bar with a white 10 pt knob (13 pt while dragging); elapsed left, remaining right |
| Mirror 96 | an 84 pt circle at 9 % white, camera symbol and "Mirror"; a click shows the live, mirrored camera inside the circle |
| Calendar 300 | the month in 22 pt bold; the days of the month on a wheel, the chosen day in the middle, scaled 1.3× and blue, the others shrinking and fading with distance, weekends red, a dot under days with events, a blue tick under today; the day's events with a colour bar and a blue "Join" capsule for Meet, Zoom, Teams and Webex |
| Notes 230 | a 12 pt-radius card at 8 % white; formatted text; colour dot bottom left; A (size), B, I, U bottom right |
| Timer 250 | hours, minutes and seconds on wheels (22 pt rows, 3 visible, faded edges), clear on the left, 1m and 5m, a 34 pt blue play button; while running, a 34 pt light countdown with pause and cancel |
| To-dos 230 | a "New task…" capsule; tasks with circles that fill blue when done, strike-through, delete on hover; kept on this Mac (up to 50) |

Typing: the panel may take the keyboard while the elongated Home is open, but only takes it when
you click into Notes or a new task, and it doesn't close on pointer exit while you type.

### Lock Screen (1.4.0)

Off by default (Settings › General). While the Mac is locked, the notch looks exactly as it does
when unlocked: the compact activity beside the camera, drawn by the same layout engine and views,
one at a time in this order: a running timer, music, the stopwatch, charging (the charging alert).
It grows out of the notch with the compact spring when the Lock Screen appears. It's only for
looking at: clicks go to the Lock Screen.

It lives in its own window, made on lock and removed on unlock, moved into a private
window-server space above the Lock Screen (SkyLight: SLSSpaceCreate, SLSSpaceSetAbsoluteLevel
400, the level of notifications on the Lock Screen, SLSShowSpaces, SLSSpaceAddWindowsAndRemoveFromSpaces). The functions are looked up at run time;
if a macOS update removes one, the switch disappears from Settings.

## Elevation & Depth

Flat by default: depth comes from the shape growing out of the screen edge, not from shadows.

* Pitch black (default): pure `#000000`, no shadow, no outline.
* Pitch black off: shadow black 35 %, radius 18, y 8 (scaled down for compact shapes), and a
  0.5 pt outline at 7 % white.
* Glass: a blurred material with a tint you set; the part around the camera stays black.
* Brutal: no blur. A solid plate 5 pt down and right, and a 1.5 pt outline.
* Neon: a tube of light in three layers (radius 2, 6 and 14 at 100, 70 and 35 %).

**The Flat Inside Rule.** Nothing inside the notch casts a shadow. Cards are told apart by fill.

## Shapes

Corners are continuous and nest: a 14 pt card holds 9 pt pieces with 10 pt between them. The notch
itself ends in 46 pt corners when open (30 for approvals and Clean Keyboard) and min(0.42 × height,
14) when compact. Buttons are circles or capsules; Brutal squares them off to 6 to 8 pt.

## Components

### Buttons and cards

| Piece | Spec |
|---|---|
| Circle button | 44 pt (48 in alerts), white 18 %; the main one is filled with its colour, black symbol |
| Quick action | 26 pt capsule in its own colour at 15 %, 22 % under the pointer, 30 % pressed; grey in Dot Matrix |
| Chip | 30 pt capsule, tint at 18 %, 32 % pressed |
| Panel card | 14 pt corners, 10 pt padding, 8 pt apart, white 7 % |
| Tool card | 26 pt, 9 pt corners, white name, only the icon coloured |
| Page marker | a white 18 % capsule behind the current page's icon and name |
| Compact alert | what happened left of the camera, the detail or the action right of it, in that thing's colour |
| Clean Keyboard | the keyboard symbol, a 26 pt countdown from a minute, and Unlock |

### Pip

Two eyes either side of the camera while nothing else is showing. Eyes are 7.5 × 11 pt capsules in
26 pt ears; the camera is the nose. One face at a time, and each says something true about the
Mac or the moment. Settings › Appearance › Pip's faces shows them all.

| Face | When | Looks like |
|---|---|---|
| Eager | you're dragging a file | wide 8.5 × 13 eyes that follow it |
| Curious, then loved | the pointer is on Pip; after 1.5 s | 13 pt tall; pink hearts |
| Happy | something finished, or welcome back | upturned arcs |
| Surprised | you stopped a ringing timer | 10 pt round, one hop |
| Expectant | after a meeting alert | both look at the spot where it showed |
| Tuned in | headphones connected | arcs and headphones |
| Perky | charger plugged in | 12 pt tall, a green bolt |
| Refreshed | after resting your eyes, or a break | a slow stretch, green sparkles |
| Sorry | a shortcut failed, the internet dropped | outer lids slope down |
| Hushed | the microphone is muted | half-closed, a red crossed-out mic |
| Asleep | 1 to 6 am, or 5 minutes away | shut, a z |
| Hot, drowsy | thermal pressure; battery 15 % or less | low lids and a cyan drop; nearly shut |
| Yawning | 11 pm to 1 am, one minute in fifteen | one eye shut |
| Chilly | freezing outside, one minute in fifteen | small eyes, a snowflake, one shiver |
| Grooving | music is playing out of sight | arcs and a note, nods for 8 s |
| Bored | a quiet minute | low lids, looks about |
| Awake | otherwise | blinks, follows the pointer |

That is also the order: the first one that's true wins, and the short reactions share a place just
under the pointer. A reaction lasts 4 s and starts once its alert has gone. Moves play once, then
rest. Pip never makes a sound, asks for anything or takes a click.

### Dropping files

The drop view (both layouts) splits 60/40. Left: Files Tray, a 20 pt-radius box with a dashed
blue border (1.5 pt, 2 pt when targeted) at 4 % blue fill (14 % targeted), the tray symbol and
"Files Tray" in blue at the bottom left, and up to four of the newest Tray files as 24 pt icons
on the right. Right: AirDrop, a solid deep blue box (`#0F385C`), the AirDrop symbol in blue and
"AirDrop" in white. The targeted box grows 2 % and says what will happen ("Keep in Tray",
"Send with AirDrop"). The drop itself uses the same 60/40 split.

### The grid

Eight tiles to a row, two rows to a page (body 170), 76 pt tiles 10 pt apart. More tiles make more pages: scroll
vertically and it snaps a page at a time, or click More on the right (34 pt wide, a chevron over the
word; Back on the last page). The same in both layouts. Order is fixed and never rearranges itself:
things you keep and plan with, then sound and the Mac, then the rest behind More. The strip shows
Tools (icon and name) and, while the grid is open, Edit. Shortcut keys show under the pointer only:
every tool must be reachable by a visible, named click.

### Stats

Off by default. The Stats tile in the grid (⌃⌥P) switches it on and off, like Keep Awake, and
shows the "on" dot while it's on; it's also in Settings › Home. When on and nothing else is live, the compact notch shows
memory on the left and CPU on the right: a 0.55 × size bold caption ("MEM", "CPU") over the
percentage. CPU is green under 70 %, yellow under 90 %, red above; memory follows macOS's memory
pressure (normal, warning, critical) rather than the percentage. Numbers change without an
animation, which would redraw them on the CPU every 2 s. The Stats panel has four tiles (Memory, CPU, Disk, Network) with a 22 pt rounded
value, a detail line and a 4 pt bar in the same colours. Readings every 2 s; disk every minute.

### Motion

| Moment | Animation |
|---|---|
| Peek (hovering the notch) | spring, response 0.34, damping 0.76 |
| Compact / idle | spring, response 0.4, damping 0.76 |
| Alert | spring, response 0.38, damping 0.74 |
| Open (an activity, a drop) | spring, response 0.38, damping 0.76: overshoots about 2.5 % and settles back |
| Open (Home and its panels) | spring, response 0.4, damping 0.82: the same bounce in points would wobble on a 560 pt panel |
| Closing to a smaller view (open → compact, compact → idle) | spring, response 0.38, critically damped, so it never bounces |
| Hide | smooth, 0.42 s (settles without a bounce) |
| Settings slider changes | spring, response 0.3, critically damped |
| Hover lift | spring, response 0.3, damping 0.75 |
| Resizing in place (lyrics, search) | spring, response 0.38, damping 0.86 |
| Dot Matrix / Brutal | response 0.32, damping 0.92 / response 0.3, damping 1: precise, no bounce |
| Press (every button) | 0.94, no bounce, 0.2 s; tool cards 0.97 in 0.1 s |
| Page marker in the top bar | one capsule slides to the page you open, 0.3 s, bounce 0.15 |
| Into the file tools and back | 16 pt from the right going in, from the left coming back, with a fade, 0.25 s |
| A file lands in the tray | the row dips to 97 % and returns, once |
| A to-do is ticked, a tool finishes, the charger goes in | the symbol hops, once |
| Content swap | an open view is drawn at full size and scaled evenly with the shape's width from the top edge (never below 60 %), so it grows, bounces and shrinks back with the shape without being squashed. Not while it resizes in place (lyrics, a search bar, a settings change, for 0.7 s), so it never zooms. Opening: compact content fades out in 0.08 s; the open view fades in with a light blur (3) in 0.18 s after 0.03 s. Closing: the open view shrinks with the shape and fades out in 0.14 s after 0.03 s; compact content returns (blur 2, scale 0.94 → 1) in 0.16 s after 0.08 s. Compact content scales with the hover lift. Black and Glass move the same way. Blurs stay light: heavy blur over a large view looks smeared and drops frames |
| Liquid pulse (bubble split) | strength 0 → 1 in 0.08 s, back to 0 over 0.6 s |
| Now Playing bars | 4 capsules, Core Animation keyframe loops of 1.2–1.9 s; resting height 28 % when paused. With Live music bars, heights follow bass, low mids, high mids and treble about 30 times a second (90 ms linear steps), rising fast and falling gently; 2 s of silence hands back to the loop |
| Long Now Playing titles | Continuous horizontal loop at 25 pt/s, with a 32 pt gap; only while playing and only if the title is too wide. Paused and Reduce Motion show a still, truncated title. Sizes scale with the notch |
| Timer done | bell swings ±16° |

These are the Standard motion. Settings › Appearance › Motion can make every spring above
(and the resize and hover springs) **Springy**: response × 0.95 and damping − 0.1, never below
0.56 (about 12 % overshoot; lower reads as a wobble); or **Calm**: response × 1.12 and damping 1,
so nothing bounces. Closing never bounces in any style (Calm closes with response 0.42, or 0.5 s
to hidden). Glass gets its Liquid Glass layer ready, only faded, once the pointer is on the notch
or it's open, because making it as the notch starts to open costs a few frames; it isn't kept
while an activity just sits beside the camera.

Reduce Motion replaces the shape's springs with a 0.2 s ease, turns the liquid effect off, and
sets every spring inside the panels to a 0.15 s ease (`.gentle`); slides become fades, and Pip
changes face without hopping. New motion must go through `.gentle` or check the setting.

### Sound and haptics

* Trackpad haptic on expand, on swapping activities and on a successful drop (not on hover).
* Timer done: the system "Glass" sound every 2 s for up to 30 s or until stopped. Can be
  turned off.

### Copy

Short, sentence case, no exclamation marks: "Charging", "Low Battery", "Connected", "Timer",
"Done", "Drop to AirDrop", "Release to AirDrop", "On Call", "Using Microphone".
Times read like the Clock app: `4:59`, `1:02:03`; track time left reads `-3:01`.

### Coding-assistant approval details

The panel always keeps the usual expanded width. The request is 106 pt narrower than the panel
(the button column), and up to four wrapped lines fit the usual 112 pt of content; each line
after that adds 15 pt, up to ten lines (202 pt). Anything longer scrolls.
The entire request is selectable and vertically scrollable, with no line limit or ellipsis.
Beside it, a 92 pt column holds Allow (white capsule, black text) over Deny (white at 14 %),
each 28 pt tall, with Ask in the assistant at the bottom; they stay visible while the request
scrolls. The header shows the request's title only when it fits with the assistant and project. Each new request resets scrolling.
File edits and other tools show complete arguments. Invisible controls and direction changes
are shown as Unicode escapes so they cannot hide command text.

### AI Agent Usage

The AI Agent Usage panel has 220 pt for its refresh controls and scrollable provider cards,
plus the standard 10 pt top inset. Only selected providers with a connection appear. When none
are connected, the panel explains how to configure them in Settings.

While it's on, the compact notch shows an orange sparkles symbol on the left and the lowest
limit left on the right ("LEFT" over the percentage, green above 25 %, yellow at or below),
like Stats' two readings. Like Stats it shows only when nothing else is on, and shares the notch
only with Stats, which comes first. Clicking it opens the panel. The launcher tile is a switch
in orange; turned off, the checks stop and the readout and Home widget go away. While it's
showing in the notch it's a card in Home's live section instead of a widget.

### App Volume

Uses the standard 120 pt body. One 30 pt row per app playing sound: its 24 pt icon and name, a mute
button, the music slider with its knob, and the level in percent. Three rows fit; more scroll. A paused
app keeps its row while the panel is open, so nothing moves under the pointer. White only: volume
has no colour of its own. The last 3 % snap to 100 %, where Peeko lets go of the app. If Peeko can't
hear the app, "Allow in Settings" (blue, a link; white in Dot Matrix) sits under its name.

### Calendar readability

The month panel has a 180 pt body, a 210 pt-wide month grid with 12 pt date labels
and 23 pt rows, and a separately scrolling event list. In elongated Home, the date strip
scrolls horizontally through the loaded month and adjacent days, with 10 pt weekday labels
and 14 pt dates (18 pt for the selection). Event lists scroll vertically.

## Do's and Don'ts

### Do:
- **Do** start every spring from where the thing is now, so a second click can turn it round.
- **Do** answer a press at once, on the way down.
- **Do** play a reaction once, on the thing that caused it.
- **Do** keep a way out in reach of the mouse, and a time limit, on anything that takes over input.
- **Do** say what a click will do in the alert itself ("Open anyway", "Join").
- **Do** check all five themes and Reduce Motion before calling a screen done.

### Don't:
- **Don't** loop anything while the notch rests. Blinking is the one exception, a few times a minute.
- **Don't** animate digits that change every second, typing, or keyboard shortcuts.
- **Don't** give Pip a mouth, a sound, a popup or a feeling that isn't tied to something real.
- **Don't** use colour on a background to make a row of buttons look lively; colour the icon.
- **Don't** put a shadow, gradient or glow inside Black, Glass, Brutal or Dot Matrix.
- **Don't** add `.monospacedDigit()` in the notch, or exclamation marks anywhere.
- **Don't** interrupt typing, a call or a focus session with a nudge.
