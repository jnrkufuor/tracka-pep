import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import 'guardian_screens.dart' show showAskGuardian;
import 'pitchside_screen.dart' show showAddPitchSheet;

/// Games at pitches (canvas: "Create an event", "Event created", "Games at a
/// pitch where you play"). A player puts a game on at a pitch near them;
/// others say they're interested. Only a plain count shows ("10 interested"),
/// never who, and never "spots left": it's not a booking.
///
/// Under 18: hosting or saying you're interested needs the guardian's `games`
/// yes. The server checks it every time; the app asks the guardian when the
/// server says no (see [_join]).
///
/// Events are blue (colour jobs), so a game is a blue aura card everywhere.

const _kinds = {'match': 'Match', 'casual': 'Casual game', 'training': 'Training', 'other': 'Other'};

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// "Sat 29 Nov, 4:00 pm"
String gameWhen(DateTime d) => DateFormat('EEE d MMM, h:mm a').format(d).replaceAll('AM', 'am').replaceAll('PM', 'pm');

/// One game as a blue aura card: what, when, how many interested, where.
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, this.onChanged, this.big = false});

  final Game game;
  final ValueChanged<Game?>? onChanged;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final g = game;
    return AuraCard(
      aura: Aura.blue,
      icon: 'calendar',
      image: g.kind == 'training' ? Modules.photos['training'] : Modules.photos['match'],
      big: big,
      label: [_kinds[g.kind] ?? 'Game', if (g.pitch?.size.isNotEmpty ?? false) g.pitch!.size].join(' · '),
      title: g.title,
      details: [
        ('calendar', gameWhen(g.startsAt)),
        ('users', '${g.interested} interested'),
        if (g.pitch != null) ('pin', g.pitch!.name),
      ],
      onTap: () async {
        final r = await Navigator.of(context).push<Game?>(MaterialPageRoute(builder: (_) => GameScreen(game: g)));
        onChanged?.call(r);
      },
    );
  }
}

/// Say you're interested (or not). Asks the guardian first when an under-18 needs their yes.
Future<Game?> _join(BuildContext context, Game g, bool on) async {
  final s = context.read<AppState>();
  try {
    return await s.api.setInterest(g.id, on);
  } catch (e) {
    if (!context.mounted) return null;
    if ('$e'.contains('guardian')) {
      await showAskGuardian(context, 'games');
    } else {
      showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
    }
    return null;
  }
}

/// One game: the card, where it is, who put it on, and "I'm interested".
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.game});

  final Game game;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late Game g = widget.game;
  bool busy = false;

  Future<void> _toggle() async {
    setState(() => busy = true);
    final r = await _join(context, g, !g.interestedByMe);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (r != null) g = r;
    });
  }

  Future<void> _callOff() async {
    final s = context.read<AppState>();
    if (!await confirmSheet(context, title: 'Call off ${g.title}?', text: "Everyone who's interested is told it's off.", action: 'Call it off')) return;
    try {
      await s.api.cancelGame(g.id);
      if (mounted) Navigator.of(context).pop<Game?>(null);
    } catch (e) {
      if (mounted) showToast(context, "Couldn't call it off", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  Future<void> _maps(Place p) async {
    // A search link: Google Maps finds the pitch by name and town. Opens the
    // Maps app if it's there, the website if not. No location permission.
    final q = Uri.encodeComponent([p.name, p.town].where((x) => x.isNotEmpty).join(', '));
    await launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$q'), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final p = g.pitch;
    final a = context.accent;
    final end = g.startsAt.add(const Duration(hours: 2));
    String t(DateTime d) => DateFormat('h:mm a').format(d).replaceAll('AM', 'am').replaceAll('PM', 'pm');
    Widget row(String icon, String title, String sub) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            IconTile(icon: icon, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                Text(sub, style: bNote),
              ]),
            ),
          ]),
        );
    // Canvas "11 · One event": a photo at the top with frosted back and share,
    // the name, how many are interested, the details, Google Maps, a safety
    // note, then I'm in and Share.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.of(context).pop<Game?>(g);
      },
      child: Scaffold(
        body: Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              SizedBox(
                height: 280,
                child: Stack(fit: StackFit.expand, children: [
                  Image.asset(Modules.photos['pitch']!, fit: BoxFit.cover),
                  const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0xFF000000)]))),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        GlassButton(icon: 'back', label: 'Back', size: 44, onTap: () => Navigator.of(context).maybePop()),
                        const Spacer(),
                        GlassButton(icon: 'share', label: 'Share', size: 44, onTap: _share),
                      ]),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 12,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      IconDetail('calendar', gameWhen(g.startsAt), color: Tk.inkSoft, size: 12.5),
                      const SizedBox(height: 4),
                      Text(g.title, style: const TextStyle(fontFamily: TType.display, fontSize: 28, fontWeight: FontWeight.w600, color: Colors.white, height: 1.05)),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(children: [
                      // A count, never who: plain circles stand for the players.
                      for (var i = 0; i < g.interested.clamp(0, 4); i++)
                        Align(
                          widthFactor: .7,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: [Tk.blue, Tk.green, Tk.orange, Tk.pep][i], border: Border.all(color: Tk.card, width: 2)),
                          ),
                        ),
                      if (g.interested > 4)
                        Container(
                          margin: const EdgeInsets.only(left: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
                          child: Text('+${g.interested - 4}', style: const TextStyle(fontSize: 11, color: Tk.ink)),
                        ),
                      const SizedBox(width: 12),
                      Text('${g.interested} interested', style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Column(children: [
                      row('calendar', DateFormat('EEEE d MMMM').format(g.startsAt), '${t(g.startsAt)} to ${t(end)}'),
                      if (p != null) row('pin', [p.name, p.town].where((x) => x.isNotEmpty).join(', '), [_cap(p.surface), p.size].where((x) => x.isNotEmpty).join(' · ')),
                      row('users', '${g.players} players', _kinds[g.kind] ?? 'Game'),
                      row('check', g.mine ? 'You set this up' : 'Set up by ${g.hostName}', g.mine ? 'Only you can call it off' : g.hostLine),
                    ]),
                  ),
                  if (p != null) ...[
                    const SizedBox(height: 10),
                    Panel(
                      onTap: () => _maps(p),
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        const _MapsPin(),
                        const SizedBox(width: 12),
                        Expanded(child: Text('Open in Google Maps', style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
                        const TIcon('share', size: 16, color: Tk.muted),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 10),
                  const SafetyNote('Games are in public places. Go with a friend and tell an adult where you are.'),
                ]),
              ),
            ]),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: g.mine
                  ? BCta('Call it off', ghost: true, onTap: _callOff)
                  : Row(children: [
                      Expanded(
                        flex: 3,
                        child: Pressable(
                          onTap: busy ? null : _toggle,
                          semanticLabel: g.interestedByMe ? "You're in. Tap to undo" : "I'm in",
                          child: Container(
                            height: Tk.btnMain,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: g.interestedByMe ? Tk.pill : a.main, borderRadius: BorderRadius.circular(999)),
                            child: Text(g.interestedByMe ? "You're in · undo" : "I'm in", style: TType.rowTitle.copyWith(color: g.interestedByMe ? Tk.ink : a.on)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Pressable(
                          onTap: _share,
                          semanticLabel: 'Share',
                          child: Container(
                            height: Tk.btnMain,
                            decoration: BoxDecoration(color: Tk.pill, borderRadius: BorderRadius.circular(999)),
                            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const TIcon('share', size: 16, color: Tk.ink),
                              const SizedBox(width: 6),
                              Text('Share', style: TType.rowTitle.copyWith(color: Tk.ink)),
                            ]),
                          ),
                        ),
                      ),
                    ]),
            ),
          ),
        ]),
      ),
    );
  }

  void _share() => Share.share('${g.title}, ${gameWhen(g.startsAt)}${g.pitch == null ? '' : ' at ${g.pitch!.name}'}. On Tracka.');
}

/// The map pin in Google's colours (canvas: "Open in Google Maps").
class _MapsPin extends StatelessWidget {
  const _MapsPin();

  @override
  Widget build(BuildContext context) => const Glass(
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Stack(alignment: Alignment.center, children: [
              TIcon('pin', size: 22, color: Color(0xFFEA4335), stroke: 5),
            ]),
          ),
        ),
      );
}

/// Plan a game (canvas: "Create an event"): name, kind, day and time, how many
/// players, and the pitch. Picked pitch: lime outline and lime tick.
class CreateGameScreen extends StatefulWidget {
  const CreateGameScreen({super.key, this.pitchId});

  /// Start with this pitch picked ("Plan a game here").
  final String? pitchId;

  @override
  State<CreateGameScreen> createState() => _CreateGameScreenState();
}

class _CreateGameScreenState extends State<CreateGameScreen> {
  final name = TextEditingController(text: 'Saturday 5-a-side');
  String kind = 'match';
  late DateTime day = _nextSaturday();
  TimeOfDay time = const TimeOfDay(hour: 16, minute: 0);
  int players = 10;
  List<Pitch>? pitches;
  late String? pitchId = widget.pitchId;
  bool busy = false;

  static DateTime _nextSaturday() {
    final t = DateUtils.dateOnly(DateTime.now());
    return t.add(Duration(days: (DateTime.saturday - t.weekday) % 7 == 0 ? 7 : (DateTime.saturday - t.weekday) % 7));
  }

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.pitches().then((p) {
      if (mounted) setState(() => pitches = p);
    }).catchError((_) {
      if (mounted) setState(() => pitches = const []);
    });
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  DateTime get starts => DateTime(day.year, day.month, day.day, time.hour, time.minute);

  Future<void> _create() async {
    final s = context.read<AppState>();
    setState(() => busy = true);
    try {
      final g = await s.api.createGame(title: name.text.trim(), kind: kind, pitchId: pitchId!, startsAt: starts, players: players);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => GameCreatedScreen(game: g)));
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      if ('$e'.contains('guardian')) {
        await showAskGuardian(context, 'games');
      } else {
        showToast(context, "Couldn't create it", detail: '$e', ok: false, aboveTabs: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final ok = name.text.trim().length >= 3 && pitchId != null && !busy;
    Widget field(String label, String value, VoidCallback onTap) => Expanded(
          child: Pressable(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rTile)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 16, color: Tk.ink)),
              ]),
            ),
          ),
        );
    Widget round(String icon, String label, bool main, VoidCallback? onTap) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Pressable(
            onTap: onTap,
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: main ? a.main : const Color(0xFF262626), shape: BoxShape.circle),
              // The line pack has no minus, so "fewer" is a short bar.
              child: icon == 'minus'
                  ? Container(width: 14, height: 2.5, color: Tk.ink)
                  : TIcon(icon, size: 18, color: main ? a.on : Tk.ink, stroke: 5),
            ),
          ),
        );
    return BPage(
      title: 'Plan a game',
      sub: 'Players near you can say they are interested.',
      gap: 14,
      children: [
        TextField(controller: name, maxLength: 60, decoration: const InputDecoration(labelText: 'Name'), onChanged: (_) => setState(() {})),
        SingleChips<String>(options: _kinds, value: kind, onChanged: (v) => setState(() => kind = v)),
        Row(children: [
          field('Day', DateFormat('EEE d MMM').format(day), () async {
            final d = await showDatePicker(
              context: context,
              initialDate: day,
              firstDate: DateUtils.dateOnly(DateTime.now()),
              lastDate: DateTime.now().add(const Duration(days: 59)),
            );
            if (d != null) setState(() => day = d);
          }),
          const SizedBox(width: 8),
          field('Time', time.format(context), () async {
            final t = await showTimePicker(context: context, initialTime: time);
            if (t != null) setState(() => time = t);
          }),
        ]),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rTile)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Players expected', style: TextStyle(fontSize: 12.5, color: Tk.muted)),
                Text('$players players', style: const TextStyle(fontSize: 16, color: Tk.ink)),
              ]),
            ),
            round('minus', 'Fewer players', false, players > 2 ? () => setState(() => players--) : null),
            const SizedBox(width: 8),
            round('plus', 'More players', true, players < 40 ? () => setState(() => players++) : null),
          ]),
        ),
        const BLab('Where'),
        if (pitches == null)
          const Skeleton(height: 72)
        else ...[
          for (final p in pitches!) PitchChoice(pitch: p, picked: p.id == pitchId, onTap: () => setState(() => pitchId = p.id)),
          Panel(
            radius: Tk.rTile,
            padding: const EdgeInsets.all(12),
            onTap: () async {
              final p = await showAddPitchSheet(context);
              if (p != null && mounted) {
                setState(() {
                  pitches = p;
                  pitchId = p.where((x) => x.addedByMe).lastOrNull?.id ?? pitchId;
                });
              }
            },
            child: const Row(children: [
              IconTile(icon: 'plus', color: Tk.blue, size: 40),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("Can't find it? Add a pitch", style: TextStyle(fontFamily: TType.display, fontSize: 15.5, fontWeight: FontWeight.w600, color: Tk.ink)),
                  Text('It shows on the map once 2 more players confirm it.', style: bNote),
                ]),
              ),
            ]),
          ),
        ],
      ],
      bottom: BCta('Create game', onTap: ok ? _create : null),
    );
  }
}

/// A pitch to pick (canvas: the "Where" list): dark row, blue pin, surface and
/// details as icon and text. Picked: a lime outline and a lime tick.
class PitchChoice extends StatelessWidget {
  const PitchChoice({super.key, required this.pitch, required this.picked, required this.onTap});

  final Pitch pitch;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final p = pitch;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: picked,
        label: p.name,
        excludeSemantics: true,
        child: Panel(
          radius: Tk.rTile,
          color: Tk.pill,
          border: picked ? a.main : null,
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          onTap: onTap,
          child: Row(children: [
            const IconTile(icon: 'pin', size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink)),
                const SizedBox(height: 4),
                Wrap(spacing: 14, runSpacing: 4, children: [
                  IconDetail('ball', _cap(p.surface)),
                  if (p.addedByMe || !p.confirmed) const IconDetail('users', 'Added by players') else IconDetail('pin', p.town),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: picked ? a.main : null,
                border: picked ? null : Border.all(color: const Color(0xFF3A3A3A), width: 1.5),
              ),
              child: picked ? TIcon('check', size: 13, color: a.on, stroke: 6) : null,
            ),
          ]),
        ),
      ),
    );
  }
}

/// Event created (canvas): one blue card with the name, the day and the
/// players, Pep's note, then Done.
class GameCreatedScreen extends StatelessWidget {
  const GameCreatedScreen({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final s = context.read<AppState>();
    return BPage(
      children: [
        Center(
          child: Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: a.main, shape: BoxShape.circle),
            child: TIcon('check', size: 32, color: a.on, stroke: 6),
          ),
        ),
        Column(children: [
          Text('EVENT CREATED', style: TType.eyebrow.copyWith(color: a.main)),
          const SizedBox(height: 6),
          Text("You're all set", style: Theme.of(context).textTheme.headlineLarge),
        ]),
        AuraCard(
          aura: Aura.blue,
          icon: 'calendar',
          image: Modules.photos['match'],
          label: _kinds[game.kind] ?? 'Game',
          title: game.title,
          details: [('calendar', gameWhen(game.startsAt)), ('users', '${game.players} players')],
        ),
        const BPepNote(mood: PepMood.happy, title: 'Have a good game', text: "Film it if you can, and I'll give you my read."),
      ],
      bottom: Column(mainAxisSize: MainAxisSize.min, children: [
        BCta('Done', onTap: () => Navigator.of(context).pop()),
        TextButton(
          onPressed: () async {
            if (!await confirmSheet(context, title: 'Delete this event?', text: "It's gone for everyone.", action: 'Delete it')) return;
            try {
              await s.api.cancelGame(game.id);
              if (context.mounted) Navigator.of(context).pop();
            } catch (e) {
              if (context.mounted) showToast(context, "Couldn't delete it", detail: '$e', ok: false, aboveTabs: false);
            }
          },
          child: const Text('Delete event'),
        ),
      ]),
    );
  }
}

/// Games at a pitch where you play (canvas): the pitch, then the games coming
/// up there, then "Plan a game here".
class PitchGamesScreen extends StatefulWidget {
  const PitchGamesScreen({super.key, required this.pitchId});

  final String pitchId;

  @override
  State<PitchGamesScreen> createState() => _PitchGamesScreenState();
}

class _PitchGamesScreenState extends State<PitchGamesScreen> {
  Place? place;
  List<Game>? games;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (p, g) = await context.read<AppState>().api.pitchGames(widget.pitchId);
      if (mounted) {
        setState(() {
          place = p;
          games = g;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = place;
    if (failed) return BPage(children: [StateView.error(onRetry: _load)]);
    if (p == null) return const BPage(children: [Skeleton(height: 90), Skeleton(height: 120)]);
    return BPage(
      eyebrow: 'Where you play',
      title: p.name,
      children: [
        Wrap(spacing: 14, runSpacing: 4, children: [
          if (p.surface.isNotEmpty) IconDetail('ball', _cap(p.surface)),
          if (p.size.isNotEmpty) IconDetail('users', p.size),
          if (p.town.isNotEmpty) IconDetail('pin', p.town),
        ]),
        const BLab('Coming up here'),
        if (games!.isEmpty)
          const EmptyNote('No games planned here yet.')
        else
          for (final g in games!) GameCard(game: g, onChanged: (_) => _load()),
      ],
      bottom: Row(children: [
        Expanded(
          child: Pressable(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CreateGameScreen(pitchId: p.id))).then((_) => _load()),
            child: Container(
              height: Tk.btnMain,
              decoration: BoxDecoration(color: Tk.pill, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TIcon('calendar', size: 18, color: context.accent.main),
                const SizedBox(width: 8),
                Text('Plan a game here', style: TType.rowTitle.copyWith(color: context.accent.main)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Pitchside › Near you: the games coming up at pitches near you.
class GamesNearYou extends StatefulWidget {
  const GamesNearYou({super.key});

  @override
  State<GamesNearYou> createState() => _GamesNearYouState();
}

class _GamesNearYouState extends State<GamesNearYou> {
  GamesState? v;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<AppState>().api.games();
      if (mounted) setState(() => v = r);
    } catch (_) {
      if (mounted) setState(() => v = GamesState());
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = v;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BLab('Games near you', link: 'Plan a game', onLink: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateGameScreen())).then((_) => _load())),
      const SizedBox(height: 10),
      if (x == null)
        const Skeleton(height: 110)
      else if (x.games.isEmpty)
        const EmptyNote('No games near you yet.')
      else
        for (final g in x.games) Padding(padding: const EdgeInsets.only(bottom: 10), child: GameCard(game: g, onChanged: (_) => _load())),
      const SizedBox(height: 8),
    ]);
  }
}

/// Me › Where you play (canvas: Me for casual players): the pitches of your
/// games, each opening the games coming up there.
class WhereYouPlay extends StatelessWidget {
  const WhereYouPlay({super.key, required this.places});

  final List<Place> places;

  @override
  Widget build(BuildContext context) {
    if (places.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const BLab('Where you play'),
      const SizedBox(height: 10),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          for (final (i, p) in places.indexed)
            BRow(
              icon: 'pin',
              title: p.name,
              sub: p.comingUp == 0 ? 'Nothing coming up' : '${p.comingUp} game${p.comingUp == 1 ? '' : 's'} coming up',
              divider: i < places.length - 1,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PitchGamesScreen(pitchId: p.id))),
            ),
        ]),
      ),
    ]);
  }
}
