# Trackly – Design 2 "Nocturne" · UI Handoff Spec (for Antigravity)

**Scope: visual layer only.** Do not change app logic, data models, scan/sync/fingerprint behaviour, providers, auth or storage. Every item below is look, layout, motion or presentation. Where a behaviour is listed, it is a *presentation* rule (what is shown where), not a logic change.

Reference prototype: https://claude.ai/artifact/8sA1wNtUHe1YJgzRmjdDEW (phone frame, dark only). Where this spec and the prototype disagree, the prototype wins; tell me and I'll fix the spec.

Prototype values are CSS px; use them as Flutter logical pixels (1:1).

---

## 0. Design principles

1. **Pure AMOLED.** Page background is `#000000` on every screen. No gradients, aurora, wash or tinted backgrounds behind content.
2. **Flat colour, no glow.** Status colours are flat fills, text colours and 1px borders only. **No** coloured box-shadows, drop-shadows, blur halos, or pulsing rings anywhere.
3. **Depth = 4 surface levels + hairlines**, not shadows.
4. **White is the primary action colour.** Primary buttons are white with black text.
5. **Motion is purposeful and can be switched off** (see §9).

---

## 1. Design tokens

### 1.1 Colour

| Token | Hex / value | Use |
|---|---|---|
| `bg` | `#000000` | all screen backgrounds |
| `surface1` | `#08080B` | cards, rows, tiles, inputs, inactive pills |
| `surface2` | `#101015` | icon buttons, logo tiles, secondary buttons |
| `surface3` | `#18181F` | tracks, skeleton, toggle off |
| `line` | `rgba(255,255,255,0.09)` | default 1px border |
| `line2` | `rgba(255,255,255,0.17)` | stronger border (sheets, dock, secondary buttons) |
| `text` | `#F5F5F7` | primary text |
| `text2` | `#AEAEBA` | secondary text |
| `text3` | `#82828F` | tertiary / meta (min 4.5:1 on black) |
| `applied` | `#3DA9FF` | status Applied |
| `test` | `#FFB224` | status Test, priority star, warnings |
| `interview` | `#B07CFF` | status Interview |
| `offer` | `#2BFFA8` | status Offer, success |
| `rejected` | `#FF5C7A` | status Rejected, danger |
| `success` | `#2BFFA8` | toggles on, check marks |
| `danger` | `#FF5C7A` | destructive |

Other fixed values: glass bar fill `rgba(8,8,10,0.82)` with 20px backdrop blur and 1px `line2` border · sheet fill `#050508` · dialog fill `#07070A` · log panel fill `#020203` · board column fill `#030305` with 1px dashed `line`.

Tint recipe (used for chips, active pills, danger buttons): `mix(statusColour 13–15%, #000)` as fill, `mix(statusColour 40–45%, transparent)` as border where a border is shown.

Scrims: sheet `rgba(0,0,0,0.78)` · dialog `rgba(0,0,0,0.82)` · quick menu `rgba(0,0,0,0.88)`.

### 1.2 Typography

| Role | Font | Weight | Notes |
|---|---|---|---|
| Display / headings / company names | **Space Grotesk** | 600–700 | letter-spacing −0.02em |
| Body / UI | **Inter** | 400 / 500 / 600 | base 14 / line-height 1.5 |
| Numbers, dates, countdown, logs | **JetBrains Mono** | 400 / 500 | tabular figures |

Type scale (size / weight):

| Style | Spec |
|---|---|
| Screen title (Insights, Settings) | Space Grotesk 34 / 700, line-height 1 |
| Detail company name | Space Grotesk 34 / 700, line-height 1.15 |
| Section heading (detail) | Space Grotesk 20 / 600 |
| Sheet / dialog title | Space Grotesk 22–24 / 600 |
| Row company | Space Grotesk 18 / 600, 1 line, ellipsis |
| Row role | Inter 13 / 400, `text2`, max 2 lines |
| Pipeline count | Space Grotesk 30 / 700 |
| Body | Inter 14 |
| Button | Inter 14 / 600 |
| Meta / caption | Inter 12 (never below 12) |
| Overline (NEXT UP, section labels) | 12 / 600, uppercase, letter-spacing 0.14em, `text2` |
| Date / mono caption | JetBrains Mono 12, `text3` |
| Countdown digits | JetBrains Mono 500, 20 (compact) or 30 (large); unit letters 12 `text3` |

### 1.3 Spacing, radii, sizes

- Spacing scale: 4 · 8 · 12 · 16 · 20 · 24 · 32. Screen horizontal padding **20**. List gap between rows **10**. Section gap **20–32**.
- Radii: input 14 · row/card 22 · tile 26 · dialog 28 · sheet top corners 30 · logo tile = 30% of its size · pills, buttons, icon buttons, toggles, segmented controls = fully round.
- Touch targets: **minimum 44×44** (pills 40 high is the one exception, with 8 spacing). Icon buttons 44. Buttons min-height 48 (40–46 for compact variants).
- Borders: 1px `line` by default.

### 1.4 Easing

- `ease`: `cubic-bezier(0.2, 0.7, 0.2, 1)`
- `spring`: `cubic-bezier(0.34, 1.56, 0.64, 1)` (use a real spring in Flutter if preferred: stiffness ~300, damping ~20)

---

## 2. Brand assets

### 2.1 App logomark (new)
40×40 viewBox. White rounded square (rx 12), black "T": top bar `x9 y10 w22 h6 r3`, stem `x17 y10 w6 h14 r3`, dot `cx20 cy30 r3`. Used at 38px in the Jobs header and 88px on onboarding. Export for launcher icon: same mark, white tile on black.

### 2.2 Company logo tile
- **Production behaviour:** show the company's real logo (fetched favicon/logo) inside the tile; when none loads, show the generated mark below.
- **Tile:** square, fill `surface2`, 1px `line2` border, radius 30% of size. Mark is 62% of tile size, centred.
- **Generated mark:** pick by `hash(companyName)`: colour = palette[hash % 8], shape = (hash >> 3) % 8. Flat fill, no glow.
  - Palette: `#3DA9FF #B07CFF #2BFFA8 #FFB224 #FF6FA3 #22D3EE #D4FF3A #FF8A5C`
  - Shapes (40×40 grid): 0 filled circle + outlined circle · 1 triangle · 2 three ascending bars · 3 diamond · 4 thick ring · 5 half-disc over bar · 6 plus · 7 2×2 squares (one outlined).
- Sizes: row 46 · board card 30 · next-up 44 · detail 76 · merge list 36 · quick menu 64 · bin 38.

---

## 3. Global components

**Primary button (solid):** fill `#FFFFFF`, text `#000`, border `#FFF`, full radius, min-h 48, px 20, 14/600. Optional leading icon 18. A slow diagonal white sheen sweep (3.2s loop) runs across solid buttons in full-motion mode.
**Secondary (glass):** fill `surface2`, text `text`, border `line2`.
**Danger:** fill `mix(rejected 13%, #000)`, text `rejected`, border `mix(rejected 40%, transparent)`.
**Ghost:** transparent.
**Disabled:** 35% opacity, no pointer.
**Pressed:** scale 0.96 with spring, 350ms.

**Icon button:** 44 circle, fill `surface2`, 1px `line` border, 20px icon, `text` colour. Active (starred) icon uses `test` colour. Danger variant uses `rejected`.

**Filter pill:** min-h 40, px 15, gap 8, 13/500, fill `surface1`, 1px `line`, text `text2`, count in `text3` 600. Optional 8px status dot (flat, no glow). **Active:** text `text`, border = its colour (white for All), fill `mix(colour 14%, #000)`, count in its colour. **No shadow.** The pill row's first pill must align with the 20px screen padding (scroll padding-left 20 so snapping never clips it).

**Status tag:** 8px flat dot + status name, 12/600 in the status colour.

**Input:** min-h 46, radius 14, fill `surface1`, 1px `line`, px 14. Focus: border `rgba(255,255,255,0.7)`, no glow.

**Toggle:** 56×32 pill. Off: fill `surface3`, 1px `line2`. On: fill `success`. Thumb 24px white, travels 3 → 27 with spring.

**Segmented control:** pill container fill `#000`, 1px `line`, 4px padding; selected segment is a white pill (text black) that slides with spring (500ms).

**Sheet (bottom):** fill `#050508`, top radius 30, 1px `line2` border (no bottom border), grabber 40×4 `line2`, max-height 88%. No top highlight line, no shadow.
**Dialog:** centred, fill `#07070A`, radius 28, 1px `line2`, padding 20.
**Toast:** glass pill at top, 13/600, 20px `success` check badge with black tick.
**Glass bar (dock, detail footer, toasts, scan pill):** see §1.1.

**Empty state:** 110 circle graphic (dashed `line2` ring rotating 24s + inner `line` ring), 58 `surface2` circle with icon floating ±8px over 4s, title 22/600, body `text2` max-width 260, action button below.
**Skeleton:** `surface1 → surface3 → surface1` shimmer, 1.4s linear loop, radius 10.

---

## 4. Screen specs

### 4.1 Jobs (home)

Top to bottom:

1. **Header** (not scrolling): height ≈ 54, padding 8/20/12, fill `#000`, bottom border 1px `line`, sits above scrolling content. Contents: **logomark 38 on the left only. No app name and no "Synced" text.** Right side, in order: **view toggle** (list ⇄ board icon) and **Scan** icon button (radar/scan icon). **No notification bell.** While a scan runs the Scan button's icon becomes a spinning refresh icon and taps open the scan progress.
2. **Pipeline block** (scrolls, padding 16 top/bottom, 20 sides), compact, in this order:
   - One line: count (Space Grotesk 30/700) + label "APPLICATIONS" (12, uppercase, 0.12em, `text3`); right-aligned mono 12 `text2`: `N in play · N% response · N priority`. When a status filter is on, the label shows the status name.
   - Below, 10px gap: **segmented status bar**, gap 4, each segment a fully-round flat bar in its status colour, width proportional to count (min 10), height 8 (12 when its filter is active). Tap toggles that status filter; non-selected segments dim to 28% opacity.
   - **No ring, no orbiting dots, no stat tiles, no parallax or scale-on-scroll.**
3. **Next up** (hidden while a search or filter is active):
   - Header row: overline "NEXT UP" left, `n of N` mono 12 `text3` right.
   - **Horizontal snap carousel**, gap 12, bleeds to screen edges (padding 20, scroll-padding-left 20), snap-align start. Card width 86% when there are 2+ items (so the next card peeks), 100% when single. Works for any N.
   - Card: surface1, radius 22, 1px `line`, padding 16. Row 1: status dot + deadline label (12/600, status colour) left; date text 12 `text3` right. Row 2: logo 44 + company (Space Grotesk 19/600) + role (13 `text2`), gap 12, bottom margin 16. Row 3: **vertically centred** row: compact countdown (20px mono) left, **Open** solid button right (min-h 40, px 16, `flex-shrink:0`, no wrap). The countdown must never touch or overlap the button.
   - Page dots under the carousel (only if N>1): 6px circles `line2`; the active one is an 18×6 white pill.
4. **Search + sort row** (gap 8): pill input with search icon, clear button 44×44; sort button 46 circle (a small 8px white dot on it when sort ≠ default).
5. **Filter pills** row (see §3), padding bottom 16: All, Priority, Applied, Test, Interview, Offer, Rejected, with counts.
6. **List**, grouped by day when sorted by Latest: group label mono 12, uppercase, 0.16em, `text3`, margin 0 0 10 4.
7. Footer hint "Long-press any card for the quick menu" 12 `text3`, centred.

**Job row:** full width, radius 22, fill `surface1`, 1px `line`, padding **14 16**, gap 14, no overflow glow. Left: company logo 46. Middle: company (18/600) + optional priority star (14, `test`, flat) + optional NEW chip (white fill, black 11/700, radius 4); role below. Right column (right-aligned, gap 6): status tag, then `Dec N` mono 12 `text3`. Rejected rows at 70% opacity. **No left status bar. No glow. No shadow.** Hover/press shows a soft white radial spotlight (12% white, 220px) following the pointer, optional on touch.

**Board view:** columns 244 wide, gap 12, snap centre; header = 8px status dot + name (Space Grotesk 16/600) and a count chip (mono 12, `mix(colour 15%,#000)` fill, colour text). Column body: fill `#030305`, dashed `line` border, radius 26, padding 8, empty text "Nothing here yet". Cards: surface1, radius 22, padding 12, logo 30, border `mix(colour 30%, transparent)`.

**Loading:** skeleton count block + bar + 4 skeleton rows. **Empty:** empty-state with "Scan my emails" (solid, scan icon).

### 4.2 Bottom dock
Floating glass bar: left/right 34, bottom 14, height 64, radius 34. **Three equal tabs only: Jobs · Insights · Settings** (icon 21 + 12/600 label; active `#FFF`, inactive `text3`). A sliding highlight (50 high, radius 25, `rgba(255,255,255,0.09)` with inset 1px `rgba(255,255,255,0.08)`) moves under the active tab with spring 550ms. **No centre scan button/orb** (scan now lives in the Jobs header). Content bottom padding ≥ 144 so nothing hides under the dock.

### 4.3 Scan experience (visuals only)
- **Radar screen** (full screen, `#000`, z above content): title row "Scanning inbox / Fetching new emails / Reading with <provider>" + minimise icon button. Centre: 272 radar, three concentric rings `rgba(43,255,168,0.22)`, two expanding pulse rings, rotating sweep wedge (2.4s), one blip per ~4 emails in rotating status colours (flat 9px dots, no glow), centre percentage (Space Grotesk 54/700). Under it: 3 stat tiles (Checked / Skipped / AI read, surface-tinted `rgba(255,255,255,0.04)`, 1px `line`, radius 16), a 6px white progress bar on `surface3`, and a danger button "Stop and save progress".
- **Finish state:** white 84 circle with black check + confetti burst (one-off particle burst; the only multicolour moment), summary text "1 added · 1 updated".
- **Minimised:** glass pill at top centre, 48 high: spinning refresh icon (`success`), "Scanning N%", expand and stop icon buttons (36 circles).

### 4.4 Quick menu (radial)
Opens from long-press on a row or from the detail "more" button. Full-screen scrim `rgba(0,0,0,0.88)`. Centre: logo 64, company (Space Grotesk 18/600), role (12 `text2`). Action buttons fan out on an arc: **radius 132, from 185° to 355° (170° sweep), evenly spaced**, so adjacent buttons never overlap. Button = 60 circle, fill `surface2`, 1px `line2`, 24 icon, label below 12/500 `text2`. Danger (Bin) uses danger tint fill/border/label. Actions: Priority/Unstar, Edit, Merge (if >1 job), Details, Bin. Buttons spring out from the centre (550ms, 55ms stagger). Close button bottom centre (glass).
**Navigation rule:** the quick menu is an overlay. Closing it, or choosing Priority, returns to **whatever was underneath** (the job detail if opened from detail; the list if opened from the list). It must never dismiss the detail screen on its own. Escape closes only the top layer.

### 4.5 Job detail (full-screen sheet)
Fill `#000`, no tinted wash behind the header. Enter animation: rise + de-blur 550ms.
1. Top bar: close (chevron-down) left; star and edit icon buttons right.
2. Identity: logo 76, company (34/700), role (15 `text2`), centred.
3. **Status track card** (surface1, radius 22): 5 steps (Applied, Test, Interview, Offer, Rejected) with 36 circular nodes. Done nodes: flat fill = step colour, black icon, 2px border step colour. Pending: `#000` fill, 2px `line2` border, `text3` icon. Connector 3px `surface3` with a flat progress fill in the current status colour (animates 1.1s). Current label in status colour 12/600. **No glow or pulsing ring on the current node.**
4. Deadlines/links card (if present): label + date, countdown (30px), recruiter row, solid + glass action buttons.
5. **One continuous vertical scroll with three sections, in this order, no tabs, no horizontal swiping:** **Company → Timeline → Notes.** Each has a Space Grotesk 20/600 heading, 32px gap between sections.
   - *Company:* card with summary (typewriter reveal on load), 3 info boxes (Industry, HQ, Ticker), or skeleton / "No public summary found" states. No duplicate heading inside the card.
   - *Timeline:* list with 32 round icon bubbles (fill `mix(colour 16%,#000)`, 1px colour border, no glow), vertical connector 1px, status name in colour 16/600, mono date right, subject 13 `text2`, matched-line chip (mono 12, `#050507` fill, 1px `line`, radius 12).
   - *Notes:* labelled textarea (6 rows) with the hint text.
6. **Footer glass bar** floating (left/right/bottom 12, radius full, padding 8): delete (danger), merge (if allowed), more (opens quick menu), and a flex-1 solid "Save notes" button.

### 4.6 Insights
Title block, then: response-rate **semicircle gauge** (track `rgba(255,255,255,0.07)` 16px, value arc **flat white**, round caps, 1.4s draw; big % in Space Grotesk 56/700 white under it); three KPI cards (Tracked, Interview+, Priority; 28/700 numbers); **Funnel** bar chart (5 flat status-colour bars, rounded top 16, spring grow, count above in colour, label below 12); **Next 10 days** mini timeline (hairline, day numbers mono 12, flat 10px status dots, today = 12px white dot), then deadline rows (same row style as Jobs rows, no left bar).

### 4.7 Settings (bento, 2 columns, gap 12)
Tile: surface1, radius 26, padding 18, 1px `line`. Tiles (full width unless noted):
1. Account: 52 circle initials (fill `surface2`, 1px `line2`), name, email, green "Gmail read-only · Drive file only" caption with flat dot; Sign out + Drive data (danger) buttons.
2. AI email reader: 48 rounded icon tile (`surface2`, 1px `line2`, white sparkles), provider name + model, Change button; endpoint field (Copilot), API-key row (saved / none / replace / remove) and key entry field with show/hide.
3. Auto-scan: title + description + toggle. When on: 6-option segmented control (5m, 15m, 30m, 1h, 2h, 4h), Android note, and **Custom interval**: a dashed full-width pill "Custom interval"; tapping expands a number field (4 digits max, mono) + Minutes/Hours segmented switch + Cancel / "Set interval". Valid range **5 min – 24 h**, inline error text 12 `danger` ("Minimum is 5 minutes." / "Maximum is 24 hours."). When a custom value is active the presets show no selection and the pill becomes solid-outlined white with the label "Custom · every 45 min" and a pencil icon.
4. Half tiles: Search start (date + Change date), Fingerprinted (count-up number + Reset).
5. Diagnostic logging: toggle; "View / copy logs (N)" button disabled with label "Turn logging on to view logs" when off.
6. Half tiles: Delete Bin (count, "30-day recovery"), Privacy policy. Full tile: Terms of service row with chevron. (Tapping Privacy/Terms opens the policy sheet: segmented Privacy | Terms.)

### 4.8 Other screens
- **AI reader sheet:** radio cards (surface1, radius 22, padding 16): 24 radio circle (selected = white fill, black tick), name 15/600, `model · note` 12 `text2`. Selected card border `rgba(255,255,255,0.6)`. **No "Recommended" badge or any badge on any provider** (sheet and onboarding).
- **Date sheet:** three quick cards (7 / 30 / 60 days, 34/700 number; selected = white fill, black text) + native date field + Cancel / confirm.
- **Edit / Merge / Confirm dialogs:** per §3. Merge list rows: logo 36, company, role, "LIKELY" label (`success`, 11/700) on probable duplicates.
- **Delete Bin:** cards with a 54 countdown ring (3px `surface3` track, flat `success` arc, `test` under 14 days) around a 38 logo; "N days left" mono; Recover (glass) and Delete (danger).
- **Logs:** category pills, mono 12 log panel on `#020203` with 1px `line`, radius 24; category colour per tag (OAuth = `interview`, Drive = `applied`, Gmail = `rejected`, AI = `success`, UI/Error = `test`, App = `text2`); blinking `success` caret at the end.
- **Onboarding (3 steps):** 3 progress segments (4px, fill white, 700ms). Step 1: orbiting dots around the **logomark 88** (flat dots, no glow), headline "Your job hunt, on autopilot." Space Grotesk 44/700 with the last two words in `text2`, word-by-word reveal; "Continue with Google" solid button. Step 2: provider radio cards (no badges) + key field. Step 3: 3 date cards (white when selected) + "Start scanning".

---

## 5. Removed from the earlier Design 2 (do not implement)
Aurora/colour blobs behind screens · hero progress ring, orbiting dots around it and its dashed outline · stat tiles under the hero · scroll parallax/scale on the hero · left coloured status bar on rows · every coloured glow/box-shadow/drop-shadow (rows, pills, dots, logos, toggles, buttons, sheets, dialogs, nodes, bars, gauge) · pulsing status rings · gradient fills (toggles, progress bars, tab underline, gauge, bars, avatar ring, AI tile) · conic-gradient animated borders · centre scan orb in the dock · notification bell in the header · app name and "Synced" label in the header · detail tabs (Timeline/Company/Notes) · "Recommended" badge · 5-column dock.

---

## 6. Motion

| Use | Duration / curve |
|---|---|
| Micro (press, toggle, pill) | 150–350ms, spring for scale/position |
| Entrances (rows, tiles, sheets) | 450–600ms `ease`, small rise + de-blur; rows stagger 45ms (max 9) |
| Sheet up | 450ms · pop 500ms · fade 250ms |
| Count-up numbers | 900–1300ms ease-out cubic |
| Progress/arc/bars draw | 1.0–1.4s |
| Loops (decorative only) | radar sweep 2.4s, spinner 0.9s, empty-state float 4s, ring rotate 24–60s |
| Delete dissolve | 380ms |

Keep animating `transform` and `opacity` only. Never animate layout properties.
**Reduced motion:** honour the OS "reduce motion" setting and also provide the in-app **Calm** mode (prototype top-bar toggle): disable all animation and transitions, show final values immediately. Information must never depend on motion.

---

## 7. Accessibility checklist
- Text contrast ≥ 4.5:1 on its surface (`text3` on `#000`/`surface1` is the lowest allowed pair).
- Never rely on colour alone: status always has its name next to the colour.
- Icon-only buttons need labels (e.g. "Scan emails", "Switch to board view", "Open scan progress", "Close details", "Move to Delete Bin").
- Pipeline bar segments, dots and the countdown need text alternatives (`"4 days 15 hours left"`).
- Visible 2px white focus ring on keyboard focus (Windows/web).
- Dialogs/sheets trap focus, close on Escape/back, and return focus to the trigger.

---

## 8. Implementation notes (Flutter)
- Put §1 tokens in one `ThemeData`/`ThemeExtension` (colours, text styles, radii, durations) and reference them everywhere; no raw hex in widgets.
- `Scaffold.backgroundColor = Colors.black`; no `BoxShadow` or `ImageFilter` except the glass bars' backdrop blur (`BackdropFilter`, sigma ≈ 20).
- Carousel: `PageView`/`ListView` with `viewportFraction ≈ 0.86` or snap physics; keep the page dots in sync with the page index.
- Radial menu: position items at `angle = 185° + i * (170° / (n-1))`, `radius = 132`.
- Detail sections: a single `CustomScrollView`/`ListView`; do not use `TabBar`/`PageView`.
- Company logo: network image with the generated mark as `errorBuilder`/placeholder.
- Fonts: Space Grotesk, Inter, JetBrains Mono (bundle as assets for offline use).

---

## 9. Acceptance checklist
- [ ] Every screen background is pure `#000`; no gradients or glows anywhere.
- [ ] Jobs header shows logomark + view toggle + scan only; no name, no sync text, no bell.
- [ ] Pipeline block is one compact line plus a thin segmented bar and filters the list.
- [ ] Next up carousel behaves with 1, 2, 4 and 10 items; Open button aligned and never overlapped.
- [ ] Filter pills align with the 20px margin; first pill never clipped.
- [ ] Rows have no left bar and no glow; logos are tiles with real logo or generated fallback.
- [ ] Dock has 3 tabs and no scan orb.
- [ ] Quick menu buttons never overlap and Close returns to the previous screen.
- [ ] Detail is a single scroll (Company → Timeline → Notes) with no tabs.
- [ ] Auto-scan has presets + validated custom interval (5 min–24 h).
- [ ] No "Recommended" badge anywhere.
- [ ] Calm/reduced-motion mode removes all animation.
