# Stage 7g audit: the refinement brief against the code (18 Dec 2026)

What the brief asks, what the app does today, and what changes. "Central"
means one place in the code that every screen uses.

## 1. Home priority

- Today: `resolveHome` (state/relevance.dart) is already the one resolver,
  but the top card comes from each goal's own `primaryOrder`. Its facts are
  week-level: `hasTeam` is "anything this week", `hasGame` is "a game still to
  come". So a match today can lose to profile preparation or a challenge.
- Your game already drops the top card, but "Your week" can still show
  today's match under a top card about that match.
- Change: one universal ladder before the goal's own order: safety →
  match today → trial today → team training today → a big commitment soon
  (match or trial in the next 2 days) → today's Pep session → new review →
  the goal's priority → a next action. New day-level facts come from the
  week the app already loads (no new server work). Your week leaves out the
  item that's on top. Done activities drop out because the week marks them
  done.

## 2. Tabs

- Today: `UnderlineTabs` is tap only, in 10 places (Your videos, Feedback,
  Me ×2, Notifications, Schedule, Progress, My focus, skill page, sign in).
  Content is swapped with `if (tab == …)`, so state and scroll are lost and
  there is no swipe. The shell has its own sideways flick between main tabs.
- Change: one `SwipeTabs` component. The pages sit in a `PageView` that
  follows your finger, the indicator moves with the page position, pages
  stay alive once visited (state and scroll kept), and its height follows
  the page so it works inside our scrolling pages. A swipe past the first or
  last tab is handed to the shell. All 10 places use it.

## 3. Back

- Today: back on any main tab other than the landing tab jumps to the
  landing tab (usually Home), whatever you came from. Detail pages are
  pushed over the whole app, so back from them is already right. Sheets
  close first (Flutter's default).
- Change: the shell remembers the order you visited main tabs; back goes to
  the previous one, then the landing tab, then "press back again to close".
  Each tab keeps its scroll (IndexedStack, already).

## 4. Pep

- My focus mixes "what it is" tabs, the test and the next focus; it doesn't
  say whether Pep saw the skill or picked it from your position, though the
  server already sends `reason` (review, video, position, starter).
- My plan doesn't say which skill a session trains. Sessions have `focus`
  on the session plan, but week items don't carry it: one added field.
- Feedback: the data is there (went well, to work on, tips, areas).
- Progress: latest, best, first, every result with date and source, and the
  conditions, are all there. Missing only "which result is your focus".
- Wireframes on the board (Round 12) before any change here.

## 5–7. Gradient, search glass, motion

- Skill card: a single radial with three hard stops; it shows rings.
- Pitchside search: `Glass(strong)` uses a white frost; the back button
  uses the dark smoked glass. Make search the same dark glass.
- Motion: tokens exist (`Motion`, `MotionSprings`); tab changes and
  indicators animate after the tap instead of following the finger.

## New functionality this needs (kept small)

1. Server: week items get `focus` (the skills a Pep session trains), added
   field.
2. Server: progress marks the series that measure your focus, added field.

Everything else uses data the app already has.
