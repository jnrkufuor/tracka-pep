import 'package:material_ui/material_ui.dart';

/// Design tokens: the named values every screen is built from.
///
/// Concept: a *design token* is one decision (a colour, a size, a duration)
/// given a name and kept in one place. Screens never write `Color(0xFF...)`;
/// they ask for `Tk.pep` or `context.accent.main`. Change a token here and every
/// screen follows, so the app can't drift into fifty slightly different greys.
/// See docs/handbook/09-mobile-and-web-apps.md, "Design tokens".
///
/// Colours have JOBS, not just names. The same thing has the same colour on
/// every screen (canvas "Visual identity" and "UI features to build"):
///   main colour (lime by default) = you: your clips, progress, the next action
///   violet = Pep            orange = challenges     blue = events, places, people, tests
///   green  = sessions       gold   = needs attention grey = settings and extras
/// A colour that means one thing can't be borrowed for decoration, or players
/// stop being able to read it. See docs/handbook/09-mobile-and-web-apps.md,
/// "Colour with a job".
class Tk {
  Tk._();

  // Surfaces: pure black, then cards a step lighter.
  static const bg = Color(0xFF000000);
  static const card = Color(0xFF0F0F0F);
  static const card2 = Color(0xFF121212);
  static const field = Color(0xFF151515);

  /// Dark pill rows (the + sheet, a clip's more menu, New clip).
  static const pill = Color(0xFF141414);
  static const line = Color(0xFF1E1E1E);
  static const lineStrong = Color(0xFF2A2A2A);

  // Text.
  static const ink = Color(0xFFF2F4EC); // chalk white
  static const inkSoft = Color(0xFFC9CDC2);
  static const muted = Color(0xFFA7AC9C);
  static const faint = Color(0xFF8C9183);
  static const lab = Color(0xFFD5D9CE); // section labels (canvas .lab)
  static const body = Color(0xFFE4E7DE); // card body text

  // Pep (violet). Pep's colour never changes, whatever main colour you pick.
  static const pep = Color(0xFFC9A8FF);
  static const pepTile = Color(0xFF1D1240);

  // Watch out (gold). Also the "Below average" band.
  static const gold = Color(0xFFFFC21A);
  static const goldTile = Color(0xFF1B1505);
  static const goldInk = Color(0xFFEADFB8);

  // Calm extras (stone). Also the "Average" band.
  static const stone = Color(0xFFC8CCC2);
  static const stoneTile = Color(0xFF23251F);

  // The other jobs (icon colours on black circles).
  static const blue = Color(0xFF5AA8E8); // events, places, people, tests
  static const orange = Color(0xFFFF7034); // challenges
  static const green = Color(0xFF3FD58A); // training sessions
  static const red = Color(0xFFFF6B81); // "not interested", stop
  static const amber = Color(0xFFFFB547); // hide
  static const teal = Color(0xFF3FD6C0); // privacy and safety
  static const grey = Color(0xFFD5D8CF); // settings, data, help
  // Round 10 (owner: "more variation, the colours repeat"): more icon colours.
  static const pink = Color(0xFFFF6FB5); // places, your look
  static const indigo = Color(0xFF4F7BFF); // people, messages, your data (bluer: purple is Pep's)
  static const cyan = Color(0xFF34C3F0); // targets, reading, accessibility
  static const violet = Color(0xFF8B5CFF); // Pep's discs (Tk.pep is his text colour)

  /// Something not in effect (a day outside this month, a past item, a
  /// switched-off row): darker than muted, so it's plainly "not now".
  static const off = Color(0xFF55594F);

  // Shapes.
  // Button heights: one scale everywhere, like iOS and Material apps.
  //   main     50  the one main action on a screen (Continue, Start training)
  //   inCard   44  buttons inside a card, or two side by side
  //   small    36  chips, filters and small pills
  // 44 is also the smallest comfortable tap target, so nothing tappable is
  // shorter than 44 except chips, which get extra space around them.
  static const btnMain = 50.0;
  static const btnInCard = 44.0;
  static const btnSmall = 36.0;

  /// Pill rows in sheets: one height so every sheet lines up.
  static const pillRow = 56.0;

  // Corners (canvas): cards 28, clip cards 22, tiles inside cards 20,
  // small photos and icons fully round.
  static const rCard = 28.0;
  static const rClip = 22.0;
  static const rTile = 20.0;
  static const rField = 16.0;
  static const rSheet = 28.0;
}

/// Aura colours: the coloured cards (challenges, events, Pep, skills). Each is
/// a radial gradient from a bright corner to a deeper shade of the same colour,
/// with two light tints for the label and the details on top of it.
///
/// Concept: *one source of truth*. A challenge or skill picks its aura once
/// (in [Modules]) and every screen draws it from there, so "Crossbar" is teal
/// on Home, Pitchside, search and its result page alike.
enum Aura {
  orange(Color(0xFFFF7034), Color(0xFFE04A12), Color(0xFF9C3009), Color(0xFFFFE3D4), Color(0xFFFFF1EA)),
  pep(Color(0xFF9468FF), Color(0xFF6436E0), Color(0xFF33197D), Color(0xFFE6DAFF), Color(0xFFF6F1FF)),
  teal(Color(0xFF2BC9AC), Color(0xFF11927C), Color(0xFF075C4F), Color(0xFFD6FFF6), Color(0xFFEFFFFB)),
  red(Color(0xFFFF6A4D), Color(0xFFD9402A), Color(0xFF8E1E10), Color(0xFFFFE0DA), Color(0xFFFFF0EC)),
  blue(Color(0xFF5AB0F5), Color(0xFF2A78C0), Color(0xFF123E6B), Color(0xFFDCEEFF), Color(0xFFF0F8FF)),
  green(Color(0xFF3FD58A), Color(0xFF1E9E5E), Color(0xFF0C5A34), Color(0xFFD9FFEA), Color(0xFFF0FFF6)),
  amber(Color(0xFFFFB547), Color(0xFFE0861A), Color(0xFF8A4A06), Color(0xFFFFF0D6), Color(0xFFFFF8EC)),
  // More colours for challenges, so every card in a row looks different.
  pink(Color(0xFFFF6FB5), Color(0xFFE0367F), Color(0xFF7D1446), Color(0xFFFFDDEC), Color(0xFFFFF0F7)),
  indigo(Color(0xFF7C8BFF), Color(0xFF4552D9), Color(0xFF1E2470), Color(0xFFE0E4FF), Color(0xFFF2F4FF)),
  cyan(Color(0xFF3FD3F0), Color(0xFF1597B8), Color(0xFF0A4F63), Color(0xFFD6F7FF), Color(0xFFEFFCFF)),
  magenta(Color(0xFFE36BFF), Color(0xFFB12DD6), Color(0xFF5A1170), Color(0xFFF7DBFF), Color(0xFFFCF0FF)),
  crimson(Color(0xFFFF5A6E), Color(0xFFC81E3A), Color(0xFF6A0A1C), Color(0xFFFFDCE1), Color(0xFFFFF0F2)),
  // Stage 7g round 3: your trial (Kinds.trial), never a challenge colour.
  apricot(Color(0xFFFFB15C), Color(0xFFE0751A), Color(0xFF7A3305), Color(0xFFFFE8D1), Color(0xFFFFF4EA));

  const Aura(this.bright, this.mid, this.deep, this.label, this.detail);

  final Color bright;
  final Color mid;
  final Color deep;

  /// Small uppercase label on the card.
  final Color label;

  /// Details (icon and text) on the card.
  final Color detail;

  /// The card's background: bright top-left corner to a deeper shade.
  Gradient get gradient => RadialGradient(
        center: const Alignment(-1, -1),
        radius: 1.6,
        colors: [bright, mid, deep],
        stops: const [0, .42, 1],
      );
}

/// The single source for every challenge and skill: its aura and photo.
///
/// Screens look a module up by name; a name we don't know gets a stable
/// colour picked from its name, so a new challenge from the server still
/// looks the same everywhere without an app update.
class Modules {
  Modules._();

  static const _challenges = {
    'Weak-foot wall passes': Aura.orange,
    'Crossbar challenge': Aura.teal,
    'Crossbar': Aura.teal,
    'Keepy-uppies': Aura.red,
  };
  static const _skills = {
    'Passing forward': Aura.green,
    'Weaker foot': Aura.amber,
    'Looking around': Aura.cyan, // purple is only Pep (round 3)
  };

  /// Challenges: any bright aura except Pep's violet (that's Pep's job).
  /// Ten colours for challenges, in order: the weekly one is first (orange),
  /// then each card in a list takes the next, so neighbours never match.
  static const challengeColours = [Aura.orange, Aura.teal, Aura.indigo, Aura.pink, Aura.cyan, Aura.crimson, Aura.amber, Aura.blue, Aura.red];
  static const _challengePool = challengeColours;

  /// Photos (placeholders from Unsplash, see assets/PHOTOS-CREDITS.md). A
  /// challenge or card without its own photo gets one by its name, the same
  /// one every time.
  static const photos = {
    'wall': 'assets/photos/wall-passes.jpg',
    'keepy': 'assets/photos/keepy-ups.jpg',
    'training': 'assets/photos/training.jpg',
    'match': 'assets/photos/match.jpg',
    'shooting': 'assets/photos/shooting.jpg',
    'pitch': 'assets/photos/pitch.jpg',
    'team': 'assets/photos/team.jpg',
  };

  /// The photo in the circle of the skill in focus (owner, round 13: "a
  /// minimal one" from Pexels or Unsplash, not an icon). A ball on grass, the
  /// calmest picture we have; swap the file when a chosen one arrives.
  static const focusPhoto = 'assets/photos/keepy-ups.jpg';

  static String photoFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('wall') || n.contains('pass')) return photos['wall']!;
    if (n.contains('keepy') || n.contains('juggl')) return photos['keepy']!;
    if (n.contains('crossbar') || n.contains('shot') || n.contains('bin')) return photos['shooting']!;
    if (n.contains('sprint') || n.contains('shuttle') || n.contains('speed')) return photos['training']!;
    final all = photos.values.toList();
    return all[_hash(n) % all.length];
  }

  /// The colour for the challenge at this place in a list (0 = this week's).
  static Aura challengeAt(int i) => challengeColours[i % challengeColours.length];

  static Aura challenge(String name) => _challenges[name] ?? _challengePool[_hash(name) % _challengePool.length];
  // Purple is Pep's and apricot is the trial's: never a skill's colour.
  static final _skillPool = [for (final a in Aura.values) if (a != Aura.pep && a != Aura.apricot) a];
  static Aura skill(String name) => _skills[name] ?? _skillPool[_hash(name) % _skillPool.length];

  // A small, stable string hash (String.hashCode can change between runs on web).
  static int _hash(String s) => s.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x7fffffff);
}

/// The five main colours a player can pick in Settings › Main colour.
///
/// Only the "you" colour changes. Each option is fully saturated (like Volt)
/// and keeps black text readable on it (WCAG AA or better). Purple, gold,
/// orange and red are never offered: they already mean Pep, warnings or errors.
enum MainColour {
  volt('Volt', Color(0xFFE5FF00), Color(0xFFC3D46A)),
  blue('Electric blue', Color(0xFF1A8CFF), Color(0xFF699ED3)),
  pink('Electric pink', Color(0xFFFF1AA6), Color(0xFFD369AA)),
  ice('Ice', Color(0xFF00E5FF), Color(0xFF69C9D3)),
  aqua('Aqua', Color(0xFF00FFB3), Color(0xFF69D3B4));

  const MainColour(this.label, this.main, this.soft);

  final String label;

  /// Buttons, selected chips, your progress, "Strong" and "Standout".
  final Color main;

  /// A calmer tone of the same colour: the "Above average" band.
  final Color soft;

  /// Dark tile behind your icons: the main colour at ~16% on black.
  Color get tile => Color.lerp(Tk.bg, main, 0.16)!;

  /// A faint glow for large areas: ~7% on black.
  Color get glow => Color.lerp(Tk.bg, main, 0.07)!;

  /// Text and icons drawn ON the main colour. Always black: every option was
  /// chosen so black reads well on it.
  Color get on => Tk.bg;

  /// The stored setting ("volt", "blue"...) back to a colour. Unknown or
  /// missing values fall back to Volt, so an older server can't break the app.
  static MainColour fromName(String? name) =>
      MainColour.values.firstWhere((c) => c.name == name, orElse: () => MainColour.volt);
}

/// The main colour as a [ThemeExtension], so any widget can read it with
/// `context.accent` and the whole app re-colours when the player picks another.
///
/// Concept: Flutter's [ThemeData] holds Material's own colours; a
/// ThemeExtension is how you add your own typed values to the same theme, and
/// get smooth animation between them (see [lerp]) for free.
@immutable
class Accent extends ThemeExtension<Accent> {
  const Accent(this.colour);

  final MainColour colour;

  Color get main => colour.main;
  Color get soft => colour.soft;
  Color get tile => colour.tile;
  Color get glow => colour.glow;
  Color get on => colour.on;

  @override
  Accent copyWith({MainColour? colour}) => Accent(colour ?? this.colour);

  @override
  Accent lerp(covariant Accent? other, double t) => t < 0.5 || other == null ? this : other;
}

extension AccentContext on BuildContext {
  /// The player's main colour (Volt if no theme sets one, e.g. in tests).
  Accent get accent => Theme.of(this).extension<Accent>() ?? const Accent(MainColour.volt);
}

/// Rating bands: how a measured skill compares with players of the same age group.
///
/// Never a number out of 100 and never an overall score: a band, plus the
/// measured average, how sure we are, and which way it's going.
enum Band {
  below('Below average'),
  average('Average'),
  above('Above average'),
  strong('Strong'),
  standout('Standout');

  const Band(this.label);
  final String label;

  /// The one word on the pill (canvas "Rating system"): Low · Average · Good · Strong · Standout.
  String get word => switch (this) {
        Band.below => 'Low',
        Band.average => 'Average',
        Band.above => 'Good',
        Band.strong => 'Strong',
        Band.standout => 'Standout',
      };

  static Band? fromName(String? name) {
    for (final b in Band.values) {
      if (b.name == name || b.label == name) return b;
    }
    return null;
  }

  /// Text colour of the band pill: dark text on a solid pill.
  Color fg(Accent a) => switch (this) {
        Band.standout => a.on,
        _ => Tk.bg,
      };

  /// The pill (canvas): gold Low, grey Average, green Good, lime Strong and Standout.
  Color bg(Accent a) => switch (this) {
        Band.below => Tk.gold,
        Band.average => const Color(0xFFC8CCC2),
        Band.above => Tk.green,
        Band.strong => a.main,
        Band.standout => a.main,
      };
}

/// How sure Pep is about a rating: shown as 3 dots (filled = sure).
enum Confidence {
  low('Low confidence', 1),
  medium('Medium confidence', 2),
  high('High confidence', 3);

  const Confidence(this.label, this.dots);
  final String label;
  final int dots;

  /// Accepts the API's "LOW" / "MEDIUM" / "HIGH" (any case). Unknown → low.
  static Confidence fromName(String? name) => switch (name?.toLowerCase()) {
        'high' => Confidence.high,
        'medium' => Confidence.medium,
        _ => Confidence.low,
      };
}

/// Which way a skill is going since the last measurement.
enum Trend {
  growing('↑ Growing'),
  steady('→ Steady'),
  dipping('↓ Dipping'),
  fresh('New');

  const Trend(this.label);
  final String label;
}

/// The circle behind an icon on a dark surface: subtle frosted glass (visual
/// pass, Dec 2026). A whisper of white (about 4%, 6% at the top edge where
/// light would catch it), a 5% hairline rim and no shadow. The icon keeps its
/// job colour (IconJobs). Real blurred Glass stays for things over photos and
/// coloured cards; on flat black there's nothing to blur, so this only lifts
/// the circle off the card.
///
/// Concept: ONE DESIGN TOKEN. Every icon circle points here, so a change of
/// mind is one edit, not twenty-four (handbook chapter 09, exercise 35).
class GlassCircle {
  GlassCircle._();

  static const decoration = BoxDecoration(
    shape: BoxShape.circle,
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0x10FFFFFF), Color(0x09FFFFFF), Color(0x03FFFFFF)],
      stops: [0, .3, 1],
    ),
    border: Border.fromBorderSide(BorderSide(color: Color(0x0DFFFFFF))),
  );
}

/// Card sizes (Stage 7f card audit, docs/CARDS.md). Four sizes, so a card's
/// size says how important it is:
///
///   feature  the one big card at the top of a screen (photo, 272 tall)
///   card     a standard card in a section (photo or aura, 156 tall)
///   compact  a card in a sideways carousel (104 tall, 80% of the width)
///   tile     a small fact in a grid of two (68 tall)
///
/// Rows (lists) and notes (Pep, info, safety) take the height of their words.
class CardSize {
  CardSize._();

  // 320, then 15% shorter at the owner's request (Stage 7f).
  static const double feature = 272;
  static const double card = 156;
  static const double compact = 104;
  static const double tile = 68;
}

/// Stage 7g round 3 RULE "one kind, one colour, one icon, everywhere"
/// (owner: "if it's a game, have the same colour everywhere... nothing
/// repeating"). Every place that shows a day's thing (My plan, the
/// schedule, the month, Home's week strip, the calendar dots) asks here,
/// so a match is always gold with a goal, a game with friends always
/// grass green with a ball on the move, and so on. Purple is only ever
/// Pep: his sessions and tests use his violet and his eye.
///
/// Concept: a SINGLE SOURCE OF TRUTH. One table, many readers, so the
/// screens can't drift apart (handbook ch. 9, workbook 76).
class Kinds {
  Kinds._();

  static const pep = Tk.violet; // Pep's sessions and tests
  static const team = Color(0xFF3D8BFF); // your team's training
  static const school = Color(0xFF22C1C3); // school training
  static const match = Tk.gold; // a match
  static const game = Color(0xFF9BE15D); // a game with friends
  static const trial = Color(0xFFFF9F43); // your trial / countdown day
  static const rest = Color(0xFF8E938A); // rest and recovery
  static const event = Color(0xFFB8BEC9); // anything else you add

  /// The kind a week item counts as (a rest-mode session is rest).
  static String of(String kind, {String? mode}) => switch (kind) {
        'pep' when mode == 'rest' => 'rest',
        'pep' || 'test' => 'pep',
        'team' || 'school' || 'match' || 'game' || 'rest' || 'trial' => kind,
        'countdown' => 'trial',
        _ => 'event',
      };

  static Color colour(String kind, {String? mode}) => switch (of(kind, mode: mode)) {
        'pep' => pep,
        'team' => team,
        'school' => school,
        'match' => match,
        'game' => game,
        'trial' => trial,
        'rest' => rest,
        _ => event,
      };

  static String icon(String kind, {String? mode}) => switch (of(kind, mode: mode)) {
        'pep' => 'pep',
        'team' => 'users',
        'school' => 'school',
        'match' => 'goal',
        'game' => 'kickabout',
        'trial' => 'trial',
        'rest' => 'moon',
        _ => 'calendar',
      };
}
