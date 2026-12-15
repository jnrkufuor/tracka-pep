# Launch scope (Stage 7)

Tracka launches for street footballers, grassroots players and undiscovered
talent in Ghana. New players choose from three experiences, with Explore as a
smaller option:

| Experience | Goal id | What it is | Plan |
|---|---|---|---|
| **Get discovered** (flagship) | `discover` | Profile first: player card, portfolio, preview, sharing | Opt-in |
| **Improve my game** | `improve` | Personal development with Pep | On by default, can be turned off |
| **Find my game** | `play` | Community first: games nearby, challenges, Pitchside | Opt-in |
| Just looking around | `looking` | Explore | None |

The six goals from before Stage 7 (`fun`, `school`, `academy`, `standout`,
`better`, `looking`) are unchanged and keep working for every account that has
them.

## Which goals are offered

- **Server setting:** `PEP_OFFERED_GOALS` sets the list, as JSON (for example
  `["discover","improve","play","looking"]`). That example is the default.
  `GET /v1/meta` returns the list as `offeredGoals`, with unknown ids removed.
- **Any order, any mix:** the server can return the goals in any order and in
  any combination. To bring back a specialised pathway, add its id, for
  example `"academy"`. Nothing else needs to change.
- **Where the app uses it:** the app reads the list in onboarding and in the
  goal switch (`offeredGoals()` in `app/lib/state/goal_config.dart`).
- **A player's own goal stays visible:** if their goal is no longer offered,
  the goal switch still shows it first, marked as theirs.

## Compatibility

| | Result |
|---|---|
| New app, old server (no `offeredGoals`) | The app offers the six goals, as before. The old server can't save the new ids, so they are never offered to it. |
| Old app, new server | The old app ignores `offeredGoals` and keeps showing the six goals. All six still save. |
| Existing accounts | The stored goal, Home layouts (saved per goal) and data are never rewritten. |
| Hidden goals | Every goal keeps its configuration and keeps working when it is hidden from new onboarding. |

## Reusing existing behaviour

- **Each goal has a behaviour.** Every `GoalConfig` has a `behaviour`: the
  goal whose existing logic it reuses. Screens switch on `behaviour`, never on
  `id`.
- **Improve my game picks one of three.** It works as Trial-ready (`school`),
  Push (`standout`) or Steady (`better`):

  | The player… | Behaves as |
  |---|---|
  | has a trial or match date still to come | Trial-ready |
  | plays with a team | Push |
  | plays with friends, alone, is just starting, or skipped the question | Steady |

  The label is always "Improve my game". If the date or the way they play
  changes, the plan changes with it.
- **Find my game** is the Casual experience (`fun`) under its launch name.
- **Get discovered** has its own configuration.

## Get discovered

- **Home leads with "Your player profile":**
  - Three optional steps:
    1. Add your position and foot (recommended, can be skipped).
    2. Add a photo and a few words. Under 18, this step asks only for words.
    3. Show how you play: street football, a kickabout, a match, drills or
       individual footage all count.
  - "Preview my card" and "Share my card" are always there. Sharing never
    waits for the steps.
- **Me** puts Preview, Portfolio and Share directly under the card.
- **Pep:** feedback and timed tests are optional extras. The plan is opt-in.
- **The steps are not a rating.** Done means "added", never "good enough".
  The copy says this in plain words.
- **No promises.** Nothing says scouts are watching or that a place is
  guaranteed.

## Improve my game

- **Onboarding** asks how the player usually plays (with friends, with a team,
  on my own, or just getting started) and for an optional trial or match date.
  It never asks them to pick a pathway.
- **What gets saved:** `settings.playsWith`, and `settings.countdown` when a
  date is given. Nothing is saved for a question they skip.
- **My plan** has "How you usually play" and "Turn the plan off" (which saves
  0 sessions), and "Turn on a plan" to switch it back on.

## Find my game

- The lightweight Casual setup, community first.
- Pep is optional, and there is no plan unless the player asks for one.

## Safeguarding and privacy (unchanged)

- Under-18 public registration stays paused.
- The guardian's yes still gates posting, card sharing, being findable and
  games. The server decides this.
- **Bio (new in Stage 7):** the few words a player writes about their game go
  on the shared card for adults only. Under 18, the words, like the photo,
  stay in the app. The edit screen asks players not to add a phone number,
  school or address.
- Uploads stay private. Only clips the player picks appear on a shared card.

## Where it lives

| Part | Files |
|---|---|
| Server | `pep/players/details.py` (GOALS), `pep/players/store.py` (plan rules), `pep/players/routes.py` (`/v1/meta`, `playsWith`), `pep/players/card.py` (bio), `pep/config.py` (`offered_goals`) |
| App | `state/goal_config.dart`, `state/relevance.dart`, `state/app_state.dart` (`goalCfg`, `offered`), `widgets/scout_road.dart` (`profileSteps`), `widgets/goal_switch.dart`, `screens/onboarding_screen.dart`, `screens/pep_destinations.dart`, `screens/profile_screen.dart` |
| Tests | `tests/test_stage7_launch.py`, `app/test/stage7_test.dart`, pictures `g-discover-*`, `g-improve-*`, `g-play-*`, `g-launch-*` |
