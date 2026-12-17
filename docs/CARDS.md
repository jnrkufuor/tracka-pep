# Tracka cards: sizes, jobs and looks

A card audit (Stage 7f): every card-like piece in the app, sorted three ways,
with one naming rule so a card's name says what it is. Proposal for review.

## The three ways to sort a card

**Size: how important it is right now.**

| Size | Height | Where | Rule |
|---|---|---|---|
| Feature | 320 | The top of a screen | One per screen. The thing that matters most today |
| Card | 156 to 200 | Inside a section | The standard size |
| Compact | 104 | Sideways carousels | 80% of the screen wide, so the next one peeks in |
| Tile | 68 | A grid of two | One fact: a label and a short value. Fixed order |
| Row | Its words | Lists | No box, no lines (option E) |
| Note | Its words | Inside a page | Pep's word, a tip, a warning, an empty state |
| Banner | Its words | The top of a screen | Something about the app's state (offline, uploading) |

**Job: what it's for.**

| Job | Means | Examples |
|---|---|---|
| Do | Something to do now | Today's session, a Pep test, a challenge, a game, add a video |
| Track | How you're doing | Focus, progress, countdown, your week, profile steps |
| Show | Videos and the player | Reels, clips, portfolio, the player card |
| Tell | Pep or the app explaining | Pep's notes, tips, feedback, safety, empty states |
| Status | What the app is doing | Uploads, offline, guardian approval |

**Look: how it's drawn.**

| Look | What it is | Used for |
|---|---|---|
| Photo | Full-bleed photo, dark fade, white words, a glass action button | Do (things that happen on a pitch) |
| Aura | A colour gradient with a round photo | Challenges, Pep's offers, playful things |
| Panel | Solid dark box | Numbers, countdown, the week |
| Media | A video's own picture, 9:16 or square | Show |
| Glass | Liquid glass over a photo or video | Buttons and small labels on pictures, never whole cards |
| Flat | No box at all | Rows, notes, empty states |

## The naming rule

**`<Subject><Size>`** for a card about one thing, for example
`SessionFeature`, `GameCompact`, `FocusTile`, `ClipRow`.

**`<Look><Size>`** for the shared building blocks they're made from, for
example `PhotoFeature`, `PhotoCard`, `AuraCompact`, `PanelCard`, `StatTile`,
`ListRow`, `PepNote`, `StatusBanner`.

So a name always answers "how big?" and either "about what?" or "drawn how?".
Words we stop using for sizes: Hero, Visual, Mini, Big, Activity.

## Every card today, and its proposed name

| Today (code) | Where | Size | Job | Look | Proposed name |
|---|---|---|---|---|---|
| TodayHero | Home top, My plan | Feature | Do | Photo | SessionFeature |
| _NextGameHero | Home top (Find my game) | Feature | Do | Photo | GameFeature |
| _FocusHero (Home) | Home top (Improve) | Feature | Track | Photo | FocusFeature |
| CountdownCard | Home top (with a date) | Feature | Track | Panel | CountdownFeature |
| PlayerCardHero | Me, Share | Feature | Show | Media | PlayerCardFeature |
| AuraCard (big) | Challenges | Feature | Do | Aura | ChallengeFeature |
| PhotoActivityCard | Your game (session, team) | Card | Do | Photo | PhotoCard |
| VisualTile (wide) | Your game (older layouts) | Card | Track | Panel | PanelCard |
| WeekCard | Home (week) | Card | Track | Panel | WeekCard |
| ProgressCard | Home, Pep | Card | Track | Panel | ProgressCard |
| PortfolioCard | Your game (Get discovered) | Card | Show | Media | PortfolioCard |
| PepOffer | Home, Pep | Card | Tell | Aura | PepOfferCard |
| GameCard | Game lists | Card | Do | Panel | GameCard |
| TipCard | Pep's tips | Card | Tell | Panel | TipCard |
| NextTestCard | My focus | Card | Do | Aura | TestCard |
| _FocusHero (Pep) | My focus | Card | Track | Photo | FocusCard |
| GuardianCard | Home, Me (under 18) | Banner | Status | Panel | GuardianBanner |
| UploadsCard | Home | Banner | Status | Panel | UploadsBanner |
| OfflineBanner | Any screen | Banner | Status | Flat | OfflineBanner |
| CompactGameCard | Play carousel | Compact | Do | Photo | GameCompact |
| AuraCard (compact) | Play carousel | Compact | Do | Aura | ChallengeCompact |
| ReelCard | Reels rows | Compact | Show | Media | ReelCompact |
| ClipCard | Video grids | Compact | Show | Media | ClipCompact |
| SavedTile | Saved | Compact | Show | Media | SavedCompact |
| MiniTile | Your game grid | Tile | Track | Panel | StatTile |
| VisualTile (compact) | Older layouts | Tile | Track | Panel | StatTile |
| IconTile, PepTile | Icons in rows | (icon) | n/a | Glass | IconBadge, PepBadge |
| BRow, BSettingRow, EventRow, NumberRow, PillRow, UploadRow | Lists | Row | any | Flat | ListRow, SettingRow, EventRow, NumberRow, ActionRow, UploadRow |
| BPepNote, PepNote | Pep's words | Note | Tell | Aura (violet) | PepNote |
| InfoNote, SafetyNote | Tips, warnings | Note | Tell | Flat | InfoNote, SafetyNote |
| EmptyState, StateView | Empty or failed | Note | Tell | Flat | EmptyState, FailState |

## The rules that follow from it

1. **One Feature per screen,** always at the top. It's the biggest thing on
   the screen.
2. **Nothing twice.** A card never repeats what the Feature above it already
   shows. If the Feature leads into today's session, there's no session card
   under it. Two photo cards in a row never share a photo.
3. **Tiles come in twos, in a fixed order** (Focus, From Pep, Progress,
   Portfolio, Videos, Saved). Only which tiles show changes.
4. **Carousels hold only Compact cards.**
5. **Photo for doing, Aura for playing, Panel for numbers, Media for
   videos.** A card's look follows its job.
6. **Glass is for small things on pictures** (buttons, labels, the search
   button), never a whole card.
7. **Empty is never blank.** Every list has an EmptyState: an icon, a title
   that says what will be here, one line on how it fills up, and one next
   step when there is one.

## What's built already, and what's next

- **Built:** the sizes are tokens in `app/lib/theme/tokens.dart`
  (`CardSize.feature`, `card`, `compact`, `tile`). Home's top cards all use
  Feature, rule 2 for the focus card and today's session, rule 3, and rule 7
  everywhere.
- **Next, after you agree the names:** rename the widgets to match, one at a
  time. Each rename is a mechanical change with no visible difference.
