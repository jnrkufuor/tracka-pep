# Tracka design (app and Lab)

## Player app: design system v3 (December 2026)

The player app is built from the design canvas ("Tracka player app:
screen concepts v2", board "UI features to build"). The sections further
down describe the first version and apply only to the Lab (staff console).

- **Colours have jobs** (`app/lib/theme/tokens.dart`, class `Tk`). The same
  thing has the same colour on every screen; icons get theirs from
  `IconJobs` in `app/lib/widgets/ds.dart`:
  - **main colour** = you: your clips, progress, the next action. Volt
    `#E5FF00` by default; players can pick Electric blue, Electric pink,
    Ice or Aqua in Settings › Main colour;
  - **violet** `#C9A8FF` = Pep; **orange** = challenges; **blue** = events,
    places, people and tests; **green** = training sessions; **gold**
    `#FFC21A` = needs attention; **grey** = settings, data and help.
  - Never lime on a photo: anything on a photo or a coloured card is
    **frosted glass** (`Glass`, `GlassButton`).
- **Aura cards** (`AuraCard`, `Aura`): a radial gradient from a bright
  corner to a deeper shade. One layout everywhere: round photo or icon,
  small uppercase label, Clash title, details as icon and text. No pills
  for details and no chevrons. Each challenge and skill has one aura, set
  once in `Modules`.
- **Shapes**: cards 28, clip cards 22, tiles inside cards 20, small photos
  and icons fully round. Icons sit in round black circles (`IconTile`).
- **Sheets of choices** are dark pill rows with a coloured icon (`PillRow`).
  Two actions side by side are `ActionPills` (lime first, black second).
- **Counts** read as a plain number ("10 players"), never "6 of 10".
- **Navbar**: full width, frosted, fixed; the open tab, Pep and the + are white.
- **Type**: Clash Display for titles, buttons and numbers; General Sans for
  text, details and tab labels (Fontshare, ITF Free Font License, in
  `app/assets/fonts`).
- **Ratings**: no overall score and no numbers out of 100. Each measured
  skill gets a band (Below average · Average · Above average · Strong ·
  Standout), its measured average, confidence dots and a trend tag.
- **Motion** (`app/lib/theme/motion.dart`): short and quick, and
  everything still works with reduce motion on (phone setting or
  Settings › Accessibility). Per-screen list: the "Motion, screen by
  screen" board.
- **Components** (`app/lib/widgets/ds.dart`): chips (single-choice chips
  have no checkmark), band pill, confidence dots, trend tag, AI note
  (stone) and safety note (gold), edit sheets on pure black (grabber,
  close button, saves as you go), toasts at the bottom, failsafe
  `StateView`, offline banner, loading skeletons.
- **Icons**: the "Line, burst, play" pack (48 x 48, square ends, a few
  solid shapes). Defined in `scripts/build_brand.py` (`LINE_ICONS`),
  generated to `web/assets/icons/line/` and `app/lib/widgets/line_icons.g.dart`,
  drawn in the app with `TIcon('name')`. Add an icon in the script, run it.
- **Tabs**: Home, Pitchside, + (add a clip), Pep, Me. The splash fades
  the mark in, then "Tracka".
- **Page structure** (round 11, every page follows it):
  1. eyebrow (where you came from, e.g. "Pep"), title, and one or two
     short lines saying what the page is for (third person: "Pep…";
     only Pep's own notes say "I");
  2. the one thing to act on first (a card), under a big label
     (`BLab`) if it needs one;
  3. sections in the order you'd use them;
  4. links to other pages last, in a "More" list.
- **Section labels**: big white labels (`BLab`) for sections on overview
  pages (Home, Pep, Me, Pitchside) and over a single featured card or
  chart, with a lime link on the right if it opens a page. Small grey
  capitals (`BLab(list: true)`) over every list of rows, steps and form
  fields. There is no other section label.
- **Lists** are flat (`BGroup`, or `Panel(flat: true)`): rows with a
  coloured round icon, title, a grey line under it, value or chevron on
  the right. No card behind a list, no lines between rows.
- **One component for one thing**: the next session is `TrainingCard`
  wherever it appears below the overview; a skill result is
  `SkillScreen`; a measurement row is `NumberRow`.
- **Two colours you pick** (Settings › Customise): the app colour (main
  colour) and the card colour (warm, same as app, or any main colour;
  `CardLook`). The card's colour also shows to people with its link.

## Interaction conventions (Stage 7g)

Every screen inherits these. A screen overrides one only for a usability
reason written next to the code (and listed here).

- **Navigation and back** (`screens/shell.dart`): detail pages are pushed
  on the app's navigator, above the tabs, so back closes them and you're
  where you were, scroll included. Sheets and dialogs are routes too, so
  back closes them first. Back on a main tab goes to the main tab you came
  from, then the landing tab, then "Press back again to close". Each main
  tab keeps its scroll and state (IndexedStack). `popUntil(isFirst)` only
  after finishing a flow (an upload, a goal change, signing in), never as
  a way back. A link or notification that opens a page directly has no
  previous page: back from it lands on the landing tab.
- **Tabs** (`widgets/swipe_tabs.dart`, `SwipeTabs`): every set of peer tabs.
  Tap or swipe; the page follows your finger, the indicator moves with it,
  a swipe can be reversed mid-way. Visited tabs stay alive (state and
  scroll kept), the next tab is prepared, nothing heavy is preloaded. A
  swipe past the first or last tab moves to the next main tab. Inner
  sideways lists win the drag first. *Exception:* sign in's Phone/Email
  switch stays tap only: it switches a form's fields, and a half-swiped
  form is confusing.
- **Motion** (`theme/motion.dart`): durations and curves come from
  `Motion` (tap 120 ms, component 250, screen 340, spatial 450; `arrive`,
  `change`, `leave`), springs from `MotionSprings`. Gestures move things
  directly (no delay before the finger takes over); animations never
  block a tap. `Motion.of(context, d)` and `Motion.reduced` respect
  reduced motion: the change happens at once.
- **Touch** (`Pressable`): anything tappable shrinks to 97% while held;
  `Haptic` ticks on selection only when Vibrate on tap is on (off by
  default). Touch targets are at least 44 × 44.
- **Overlays** (`showEditSheet`): sheets slide up, close by dragging down,
  tapping outside or back. One sheet at a time.
- **Materials**: dark smoked `Glass(dark)` for page buttons, `Glass(strong)`
  for buttons on photos, `Glass(clear)` only for the Pitchside search
  button; the tab bar is the only large glass. Gradients are opaque mixes
  of the card and a colour (see-through colours fading to the card go
  grey); glows ease out over many steps, no hard stops. Cards don't cast
  shadows; depth comes from the surface colour.
- **Accessibility**: text and icons keep 4.5:1 contrast on their surface
  (white on card colours: `CardLook` caps luminance); every control has a
  semantics label; reduced motion as above.
- **Performance**: lazy lists and pages (builders), `RepaintBoundary` on
  animating parts, `const` widgets, keep-alive instead of reloading, blur
  only on small pieces, videos play only when in view.
- **Home priority** (`state/relevance.dart`, `resolveHome`): one item at
  the top, picked by one ladder for every goal: safety → match today →
  trial today → team training today → a match or trial in the next two
  days → today's Pep session → a new review → the goal's own priority →
  a next action. Only things the player scheduled; done items drop out.
  Whatever is on top is not repeated below it.


**Brief:** YesBut's design language, turned to *night-match* mode. A darker,
sportier Tracka, still with the neon.

## What carries over from YesBut
- **Type**: Bricolage Grotesque Bold for headlines (tight tracking, big
  sizes) and Google Sans Flex for text. Fonts are in `web/assets/fonts`
  (SIL Open Font License).
- **Shapes**: big soft radii (14 / 22 / 30 / 40 px), pill buttons and
  chips, one loud colour card per screen.
- **Icons**: the hand-drawn "loopy" single-line set (40 × 40 grid, round
  caps, deliberately wobbly curves), extended with sport icons: ball,
  stopwatch, bolt, cone, whistle, player, pulse, star, target, ruler.
- **Microcopy**: plain, direct, second person ("Pep couldn't score this
  clip").
- **Motion**: short eased transitions, bars that grow in, and
  `prefers-reduced-motion` respected.

## What's new (sport, dark)
- **Palette** (`web/app.css :root`):
  - pitch at night `#0A0B09`, surfaces `#121410 / #191C16 / #22261E`
  - chalk white `#F2F4EC`, soft `#A7AC9C`, faint `#6E7366`
  - **Tracka neon `#E5FF00`**: the floodlight. Primary actions, the score
    card, highlights.
  - accents re-tuned for dark: cherry `#FF4858` (LOW / failed / work-on),
    sunflower `#FFD100` (MEDIUM), violet `#8C73FF` (running / AI-observed).
- **Kit-number scores**: big tabular numerals skewed −9°, like a shirt
  number in motion.
- **Tape stripes**: a skewed dashed neon bar under hero titles, like
  pitch-side tape.
- **Uppercase eyebrows** with wide letter-spacing, like broadcast graphics.
- **Mobile**: the nav becomes a floating bottom pill (thumb reach).

## In the Flutter app
The app uses **only design system v2** (top of this file). The v1 pieces
(`TColors`, `TRadius`, loopy icons, kit-number scores, tape stripes, score
bars, `common.dart`, `skill_card.dart`) were removed in November 2026; the
Lab keeps v1 on the web.
- tokens: `app/lib/theme/tokens.dart` (`Tk`, `MainColour`, `Band`, `Confidence`);
- components: `app/lib/widgets/ds.dart`; brand: `app/lib/widgets/brand.dart`
  (`TrackaMark`, `TrackaLogo`: the mark in your main colour, then "Tracka");
- icons: the line pack, `TIcon('name')` (`line_icons.g.dart`, generated);
- accessibility: text size on top of the phone's (`textSize`), higher
  contrast (`highContrast`: a colour filter that lifts every grey, black stays
  black), less motion (`reduceMotion` plus the phone's setting).

## The logo
`scripts/build_brand.py` redraws Tracka's mark as clean vectors (head
circle, kicking "7" body, ball) traced from the original PNG. Outputs in
`web/assets/brand/`:
- `mark-neon.svg`, `mark-ink.svg`, `mark-white.svg`: the mark alone;
- `app-icon.svg`: neon tile with the dark mark, now **58% of the tile's
  height** (the old icon was about 74%), so it has more breathing room;
- `favicon.svg`.

The same SVGs work in the Flutter app (`flutter_svg`) and in slides.

## Splash: Tracka Midnight, Living Neon (Stage 7i)

Approved design. Pure black; the Tracka mark (the brand SVG, unchanged)
perfectly still in the centre, 184/720 of the phone's width (at most 128);
light moving inside it; a small ring at 90.28% of the height (above the
gesture bar). No words, zoom, bounce or glow.

- **Motion**: the design's maths (`widgets/midnight.dart`, ported from the
  reference renderer). Lime, then three radial glows (#8BE500, #BDFF00,
  #FAFF81) whose centres move on cos/sin of one four-second phase, all
  clipped to the mark. It loops without a seam.
- **Ring**: track #282E09, lime arc; it means "waiting", never a percentage.
- **Never waits for itself**: the app leaves the splash the moment
  `AppState.stage` moves on, even mid-loop. No minimum time.
- **Native launch** (Android): black with the same still mark, same size
  and place, so the hand-over to Flutter doesn't jump. Android 12+ shows it
  through its own splash API (no icon circle).
- **Reduce motion**: still mark, still ring, "Loading Tracka" for screen
  readers. Backgrounded: no frames.

## Touchline: Tracka's icons (Stage 7h)

Touchline is the one icon language for Tracka, now and for every future
feature. Source: `design/touchline/` (SVGs, manifest, Phosphor MIT licence
for the adapted shapes). Build: `scripts/build_touchline.py` writes
`app/lib/widgets/touchline.g.dart`. Code: `widgets/touchline.dart`, drawn by
`TIcon`.

- **Look**: premium, athletic, minimal; shapes from pitch markings; 24 x 24
  grid, ~1.75 px lines, transparent backgrounds, colour inherited.
- **Signature**: one small 45-degree cut per icon, about 1.9 px wide, placed
  on a straight run of line where it reads clearly (never on a thin end,
  never leaving a loose fragment), and in the same place in the outline
  and the solid version.
- **Two weights**: outline for controls, inactive tabs and anything you
  act on; solid for the open tab, any icon on a coloured background
  (job circles, `IconTile`, Pep's doors, frosted circles on a coloured
  card) and an action that's on (respected, saved, filters set). A name ending
  in `-on` is solid; `TIcon(solid: true)` asks for it directly.
- **Pep is not an icon**: `pep` keeps his own eye and colours.
- **Adding an icon**: look in the master sheet first. If nothing fits,
  draw it in `build_touchline.py` (same grid, weight and cut; football
  metaphors first), run the script, and if older code calls it something
  else, add the word to `Touchline.names`. Never use a Material or
  Cupertino icon. `test/touchline_test.dart` fails on any icon name the
  app writes that Touchline can't draw.
- **New in Tracka's set** (drawn to match): ball, kickabout (a game with
  friends), goal-net (a match), check, chevron, info, jump, offline, streak.

## Kinds and purple (Stage 7g round 3)

- One kind, one colour, one icon, everywhere: `Kinds` in
  `theme/tokens.dart`. Pep sessions and tests violet with Pep's eye; team
  blue (people); school teal (book); match gold (goal net); game with
  friends grass green (ball on the move); trial apricot (clipboard with a
  star); rest grey (moon); anything else slate (calendar). The calendar
  dots, the schedule's legend, My plan, Home and the month all read it.
- Purple is only ever Pep, and a purple icon is always his eye. Other
  icons that used to be violet (vision, spot, the "Looking around"
  module, magenta challenges) have their own colours now.
- Major cards use the compact challenge form (`AuraCard`): the trial is
  `TrialCard` (apricot, a ring filling over the last three weeks with the
  real days left), on Home's priority and in Your game alike. Pep's top
  card is always an `AuraCard`: the next session in Pep's violet, a team
  day in blue, and the skill in focus in violet, `roomy` (a little taller)
  with a minimal photo in the circle (`Modules.focusPhoto`). My focus opens
  with the same focus card (owner's picks, Round 13 and after).
- Pep's note under a violet card (My focus) is `PepLine(dark: true)`: the
  dark card, with only Pep's eye, words and button in purple, so two big
  violet blocks never stack.
- Focus (Me › Skills, top right) is where the player chooses what Pep works
  on: up to two skills, only ones with drills, or "Let Pep choose".
- A trial is football too: it shows on its day, in Coming up (even when
  it's after this week), as a calendar dot, and saving it says so.
- Coming up lists real things only; with nothing, a compact `EmptyState`.
  A free day is a `FreeDayCard` with a + to plan something on it.

## Never twice, and changes show at once (Stage 7g round 2)

- Whatever is in Home's priority slot (a match, team training, a game, a
  session) never appears again in Your game, in any form. `_HomeCards.top`
  holds the priority; the session card and row skip the item it shows,
  and a match or team training always belongs to the team card.
- What the player adds or changes in their schedule shows at once on
  every page. Change it through `AppState.scheduleEdited()`; pages that
  keep their own copy (Home, the schedule's other weeks, the month)
  compare `scheduleVersion` and reload quietly, keeping what they show
  until the new data arrives.

## Pep pages (Stage 7g)

Round 2 rules (owner): use the app's own parts (BPage, BLab, BRow lists,
`EmptyState`, `BPepNote`, `BCta`); no new one-off chips, photo cards or
notes. No "What it is / Why / How Pep checks" sections and no info notes
at the bottom of Pep pages (the AI note stays once, in Settings › About).
Pep reports, it doesn't cheer: no "keep working on it" lines. A photo on a
Pep card is only a mood: `PhotoActivityCard(tint: Tk.pep)` blurs it under
Pep's violet so the words lead.


The four Pep pages are views of one player's development and share one
set of parts (`app/lib/widgets/pep_parts.dart`):

- **My focus**: text first, no photo. The skill in a plain card (its
  group's icon, the name, a chip: *Seen in your videos* or *Starter
  focus*, the latest result when there is one), Pep's note (`BPepNote`),
  then "Train it": the session that trains it and the optional test as
  `DayCard`s.
- **My plan**: `PlanCalendar`, the picked day, the next three days, then
  the plan's list (Full schedule, Sessions). EVERY item is the same small
  `DayItemCard` (round icon in the kind's colour, when, what, one line);
  a day with nothing on it is a `FreeDayCard`, never a gap. The plan's
  on/off is the `PlanToggle` switch at the top right.
- **Video feedback**: the latest clip big, Pep's note, the moments (tap to
  open the video at that second), the link to your focus and its session,
  then **Past reviews** (the last three as small cards, See all for every
  one) and All tips. Day one is the app's `EmptyState` with filming tips
  as a list.
- **Progress**: nothing measured → the app's `EmptyState` (one test or
  a clip); one result → a
  starting point; more → the focus chart (`ResultsChart`, real axes,
  dates, your first result dashed) with a 1M/3M/All range once there's
  history; `ResultCard`s for tests and for video measurements in separate
  sections; showing up in its own card. Changes are said in units, never
  as "improving".
