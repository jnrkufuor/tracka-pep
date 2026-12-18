import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/brand.dart';
import '../widgets/ds.dart';
import '../widgets/goal_switch.dart';
import '../widgets/pep.dart';
import '../widgets/pitch_picker.dart';
import '../widgets/profile_fields.dart';
import 'auth_screen.dart' show PitchPainter;

/// Onboarding, goal first (UX spec v1.1 §4, Stage 2).
///
///   You            name, shirt, date of birth; under 18: the guardian (and,
///                  while under-18 sign-up is paused, a stop: decision D1)
///   Where          region and town, both optional; how Pep talks to you
///   Your goal      the six goals, with how Pep will work with you for each
///   then only the questions that goal needs (spec §4 matrix):
///     Play more, have fun     How you play (all optional)
///     the four development    Your journey (level; club optional),
///     goals                   Player profile (all optional), Your week
///     Just looking around     nothing more
///   Meet Pep       for the development goals only; Casual and Explore meet
///                  Pep later, in the Pep tab
///   All set        one button in; Explorers land on Pitchside
///
/// Nothing pushes a first clip, a test or a height.
/// Everything is saved with one PATCH /v1/me, plus their football as events
/// (POST /v1/events) so Pep can plan the week around it.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.start, this.goal});

  /// Which page to open on, by name ("goal", "casual", "ready"…), and a goal
  /// already picked. Only the screen pictures and tests use these.
  final String? start;
  final String? goal;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Page { meet, personal, location, goal, journey, plays, profile, schedule, casual, ready }

class _OnboardingScreenState extends State<OnboardingScreen> {
  final d = ProfileDraft();
  late _Page page = _Page.values.firstWhere((p) => p.name == widget.start, orElse: () => _Page.personal);
  bool busy = false;

  // Location
  String voice = 'coach';
  // Schedule (team players)
  final Set<int> teamDays = {};
  bool noTeam = false;
  String matchDay = ''; // none assumed: a match day is only saved when the player picks one
  String extra = '2-3h';
  final Set<String> kit = {'ball'};
  // Casual setup
  // Casual setup starts empty: nothing is assumed about a new player
  // (Stage 2 refinement 7). Every answer is optional.
  String often = '';
  final Set<int> playDays = {};
  final Set<String> games = {};
  final Set<String> help = {};
  bool _eventsSaved = false;
  // Improve my game (Stage 7): how they usually play, and an optional date.
  // Nothing is saved for a question they skip.
  String? playsWith;
  String? dateKind; // trial | match
  DateTime? dateAhead;
  bool noDate = false;

  @override
  void initState() {
    super.initState();
    if (widget.goal != null) d.goal = widget.goal;
    final p = context.read<AppState>().me?.profile;
    if (p != null && p.displayName.isNotEmpty) {
      final parts = p.displayName.split(' ');
      d
        ..firstName = parts.first
        ..lastName = parts.skip(1).join(' ')
        ..birthDate = p.birthDate
        ..sex = p.sex
        ..region = p.region
        ..positionOrder = [...p.positions]
        ..foot = p.foot
        ..heightM = p.heightM;
      // An unfinished setup picks up where it stopped: only what's missing is asked.
      d
        ..goal = widget.goal ?? p.goal
        ..level = p.level;
    }
  }

  /// Development goals: a plan by default (state/goal_config.dart).
  bool get _develops => goalConfig(d.goal)?.plan == PlanActivation.byDefault;

  /// Find my game and the older Play more, have fun: the light Casual setup.
  bool get _casualPlay => d.goal == 'fun' || d.goal == 'play';

  /// Each goal asks only what it needs (Stage 7 for the launch goals):
  ///   Get discovered   position and foot (recommended, skippable)
  ///   Improve my game  how you play + an optional date, position, your week, Pep
  ///   Find my game     the Casual setup
  List<_Page> get flow => [
        _Page.personal,
        _Page.location,
        _Page.goal,
        ...switch (d.goal) {
          'discover' => [_Page.profile],
          'improve' => [_Page.plays, _Page.profile, _Page.schedule, _Page.meet],
          'fun' || 'play' => [_Page.casual],
          _ when _develops => [_Page.journey, _Page.profile, _Page.schedule, _Page.meet],
          _ => const <_Page>[],
        },
        _Page.ready,
      ];

  /// Under 18 while under-18 sign-up is closed for this account (D1).
  bool get _minorBlocked => d.minor && d.birthDate != null && !(context.read<AppState>().me?.under18Signup ?? true);

  /// "Step 2 of 5": the real count for this goal (Meet Pep and All set aren't steps).
  (int, int) get stepOf {
    final steps = flow.where((p) => p != _Page.meet && p != _Page.ready).toList();
    return (steps.indexOf(page) + 1, steps.length);
  }

  // Only the account essentials block the way: a name, a date of birth and,
  // under 18, the guardian (spec §4). Everything else can be skipped.
  bool get canContinue => switch (page) {
        _Page.meet || _Page.ready || _Page.schedule || _Page.casual || _Page.location || _Page.profile || _Page.plays => true,
        _Page.personal => d.firstName.trim().isNotEmpty &&
            d.lastName.trim().isNotEmpty &&
            d.birthDate != null &&
            !_minorBlocked &&
            (!d.minor || RegExp(r'\d').allMatches(d.guardianPhone).length >= 7),
        _Page.goal => d.goal != null,
        _Page.journey => d.level != null,
      };

  void _go(int delta) {
    final i = flow.indexOf(page) + delta;
    if (i < 0 || i >= flow.length) return;
    setState(() => page = flow[i]);
  }

  /// The pictures in test/shots_test.dart open a page directly; a page the
  /// goal doesn't use falls back to the first one.
  int get _index => flow.indexOf(page) < 0 ? 0 : flow.indexOf(page);

  int get _sessionsPerWeek => switch (extra) { 'none' => 0, '1h' => 2, 'more' => 4, _ => 3 };

  /// Save everything, then show "All set". Events are created once.
  Future<void> _save() async {
    final s = context.read<AppState>();
    setState(() => busy = true);
    try {
      final casual = _casualPlay || d.goal == 'looking';
      // Fun and Explorer don't ask about level, club or how you play, so
      // nothing chosen on a page they left (or a guess) is saved for them;
      // what the profile already had is kept (spec §4: ask only what's needed).
      final p = s.me?.profile;
      final body = d.toJsonV2();
      if (casual) {
        if (p?.level == null) body.remove('level');
        if ((p?.club ?? '').isEmpty) body.remove('club');
        if (p?.positions.isEmpty ?? true) body.remove('positions');
        for (final k in ['style', 'foot', 'weakFoot', 'heightM']) {
          if (d.goal == 'looking') body.remove(k);
        }
      }
      await s.saveProfile({
        ...body,
        if (_casualPlay) 'casual': {if (often.isNotEmpty) 'often': often, 'games': games.toList(), 'help': help.toList()},
        'settings': {
          'pepVoice': voice,
          // Only goals that plan by default set a number of sessions: for Get
          // discovered a number would switch a plan on they never asked for.
          if (_develops) 'sessionsPerWeek': _sessionsPerWeek,
          if (_develops) 'kit': kit.toList(),
          // Casual: a plan only if they asked for help staying fit (opt-in, spec §5).
          // The stored number is left alone otherwise, for a later goal.
          if (_casualPlay) 'planOptIn': help.contains('fit'),
          if (_casualPlay && help.contains('fit')) 'sessionsPerWeek': 1,
          // Improve my game: only what they answered.
          if (d.goal == 'improve' && playsWith != null) 'playsWith': playsWith,
          if (d.goal == 'improve' && dateKind != null && dateAhead != null)
            'countdown': {
              'title': dateKind == 'trial' ? 'Trial' : 'Big match',
              'date': DateFormat('yyyy-MM-dd').format(dateAhead!),
              'kind': dateKind,
            },
        },
      }, finish: false);
      if (d.minor && d.guardianPhone.trim().isNotEmpty && s.me?.guardianStatus == 'none') {
        // Texts the guardian a link to approve (a placeholder outbox until SMS is live).
        try {
          await s.api.setGuardian(phone: d.guardianPhone, relation: d.guardianRelation);
        } catch (_) {
          // Not fatal: they can send it again from the waiting screen.
        }
      }
      if (!_eventsSaved) {
        if (_casualPlay && playDays.isNotEmpty) {
          await s.api.addEvent({'kind': 'game', 'weekdays': playDays.toList()..sort()});
        } else if (_develops) {
          if (!noTeam && teamDays.isNotEmpty) await s.api.addEvent({'kind': 'team', 'weekdays': teamDays.toList()..sort()});
          final m = switch (matchDay) { 'sat' => [5], 'sun' => [6], _ => <int>[] };
          if (!noTeam && m.isNotEmpty) await s.api.addEvent({'kind': 'match', 'weekdays': m});
        }
        _eventsSaved = true;
      }
      if (mounted) setState(() => page = _Page.ready);
    } catch (e) {
      if (mounted) showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _continue() {
    final next = _index + 1;
    if (flow[next] == _Page.ready) {
      _save();
    } else {
      _go(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (n, total) = stepOf;
    final showSteps = page != _Page.meet && page != _Page.ready;
    final meet = page == _Page.meet;
    // Meet Pep is Pep's own page, so it's violet all over (colour jobs).
    return Scaffold(
      backgroundColor: meet ? const Color(0xFF7C4DFF) : null,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: meet ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8B5CF6), Color(0xFF5B2FE0)]) : null,
        ),
        child: SafeArea(
        child: Column(children: [
          if (showSteps)
            Padding(
              // Canvas: round back button, one bar per step, "Step 2 of 5".
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(children: [
                Semantics(
                  button: true,
                  label: 'Back',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => _go(-1),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Tk.field, shape: BoxShape.circle),
                      child: const TIcon('back', size: 16, color: Tk.ink),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Row(children: [
                    for (var i = 1; i <= total; i++) ...[
                      if (i > 1) const SizedBox(width: 4),
                      Expanded(
                        child: AnimatedContainer(
                          duration: Motion.of(context, Motion.fill),
                          height: 5,
                          decoration: BoxDecoration(color: i <= n ? context.accent.main : const Color(0xFF262626), borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(width: 14),
                Text('$n of $total', style: const TextStyle(fontSize: 12, color: Color(0xFFC2C6BA), fontWeight: FontWeight.w600)),
              ]),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.select),
              child: KeyedSubtree(key: ValueKey(page), child: _body()),
            ),
          ),
          if (page != _Page.ready)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(children: [
                if (meet)
                  Pressable(
                    onTap: _continue,
                    semanticLabel: "Let's go",
                    child: Container(
                      height: Tk.btnMain,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
                      child: const Text("Let's go", style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                    ),
                  )
                else
                  BCta(busy ? 'Saving…' : 'Continue', onTap: canContinue && !busy ? _continue : null),
                if (page == _Page.schedule)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            teamDays.clear();
                            noTeam = true;
                            _save();
                          },
                    child: const Text("Skip, I'll set my week later"),
                  ),
              ]),
            ),
        ]),
        ),
      ),
    );
  }

  Widget _body() => switch (page) {
        _Page.meet => _meet(),
        _Page.personal => _personal(),
        _Page.location => _location(),
        _Page.goal => _goal(),
        _Page.journey => _journey(),
        _Page.plays => _plays(),
        _Page.profile => _profile(),
        _Page.schedule => _schedule(),
        _Page.casual => _casual(),
        _Page.ready => _ready(),
      };

  Widget _scroll(String title, String? sub, List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        children: [
          // The step's name above its question (canvas: "Personal details").
          if (_eyebrow != null) ...[
            Text(_eyebrow!.toUpperCase(), style: TType.eyebrow),
            const SizedBox(height: 6),
          ],
          EnterFade(child: Text(title, style: Theme.of(context).textTheme.headlineLarge)),
          if (sub != null) ...[const SizedBox(height: 6), Text(sub, style: const TextStyle(fontSize: 14, color: Tk.muted))],
          const SizedBox(height: 22),
          ...children,
        ],
      );

  String? get _eyebrow => switch (page) {
        _Page.personal => 'Personal details',
        _Page.location => 'Location',
        _Page.goal => 'Your goal',
        _Page.journey => 'Your journey',
        _Page.plays => 'How you play',
        _Page.profile => 'Player profile',
        _Page.schedule => 'Schedule',
        _Page.casual => 'How you play',
        _ => null,
      };

  // One text, so a long label wraps instead of running off the screen.
  Widget _label(String t, {String? hint}) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(hint == null ? t : '$t · $hint', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Tk.lab)),
      );

  // ───────────────────────────── Meet Pep

  /// Meet Pep (canvas: Meet Pep): Pep big and alone at the top, breathing,
  /// then what he does in three lines.
  Widget _meet() {
    // Canvas "Meet Pep": violet page, Pep big and white, then what he does as
    // three frosted rows.
    Widget row(String ic, String t, String sub) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0x26FFFFFF), shape: BoxShape.circle),
                child: TIcon(ic, size: 16, color: Colors.white, solid: true),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Colors.white)),
                  Text(sub, style: const TextStyle(fontSize: 13, color: Color(0xD9FFFFFF))),
                ]),
              ),
            ]),
          ),
        );
    final h = MediaQuery.sizeOf(context).height;
    final top = (h * 0.36).clamp(200.0, 340.0);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      SizedBox(
        height: top,
        child: Center(child: EnterFade(child: PepFace(PepMood.justHere, size: (top * 0.5).clamp(110.0, 170.0), color: Colors.white))),
      ),
      const Center(child: Text('YOUR AI GUIDE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xD9FFFFFF), letterSpacing: 0.8))),
      const SizedBox(height: 6),
      Center(child: Text('Meet Pep', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 36, color: Colors.white))),
      const SizedBox(height: 24),
      row('clip', 'I watch your videos', 'And show you what to work on'),
      row('calendar', 'I plan your week', 'Around your team and your time'),
      row('chart', 'I track how you grow', 'With real tests, not guesses'),
    ]);
  }

  // ───────────────────────────── 1 · Personal details

  Widget _personal() {
    final age = d.age;
    final group = age == null ? null : age < 13 ? 'U13' : age < 15 ? 'U15' : age < 17 ? 'U17' : age < 20 ? 'U20' : 'Adult';
    return _scroll('Tell us about you', null, [
      _label('Full name', hint: 'private'),
      Row(children: [
        Expanded(
          child: TextFormField(
            initialValue: d.firstName,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'First name'),
            onChanged: (v) => setState(() => d.firstName = v),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            initialValue: d.lastName,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Last name'),
            onChanged: (v) => setState(() => d.lastName = v),
          ),
        ),
      ]),
      const SizedBox(height: 18),
      _label('Name on your shirt'),
      Row(children: [
        Expanded(
          flex: 3,
          child: TextFormField(
            key: ValueKey(d.suggestedShirtName),
            initialValue: d.shirtName.isEmpty ? d.suggestedShirtName : d.shirtName,
            textCapitalization: TextCapitalization.characters,
            maxLength: 20,
            decoration: const InputDecoration(labelText: 'Shirt name', counterText: ''),
            onChanged: (v) => d.shirtName = v,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            initialValue: d.shirtNumber?.toString() ?? '',
            keyboardType: TextInputType.number,
            maxLength: 2,
            decoration: const InputDecoration(labelText: 'No.', counterText: ''),
            onChanged: (v) {
              final x = int.tryParse(v);
              d.shirtNumber = x != null && x >= 1 && x <= 99 ? x : null;
            },
          ),
        ),
      ]),
      const SizedBox(height: 18),
      _label('Date of birth'),
      BirthDateField(value: d.birthDate, onChanged: (v) => setState(() => d.birthDate = v)),
      if (group != null) ...[
        const SizedBox(height: 8),
        Text("You're $age · $group age group", style: TextStyle(fontSize: 13, color: context.accent.main, fontWeight: FontWeight.w600)),
      ],
      // Under-18 sign-up is closed until guardians can approve by text (D1).
      // The stop sits right under the date so it's seen without scrolling.
      if (_minorBlocked) ...[
        const SizedBox(height: 12),
        const SafetyNote(
          "Tracka isn't open to players under 18 yet. We'll open it once a parent or guardian can approve accounts by text. Nothing you typed has been saved.",
          icon: 'shield',
        ),
      ],
      const SizedBox(height: 10),
      const PepNote(
        mood: PepMood.listening,
        title: 'Why your real age matters',
        child: Text("Your age decides which safety rules apply and what training is right for your body, so use your real date of birth."),
      ),
      const SizedBox(height: 18),
      _label('You play in', hint: 'optional'),
      SingleChips<String>(
        options: const {'male': "Boys' or men's football", 'female': "Girls' or women's football"},
        value: d.sex ?? '',
        onChanged: (v) => setState(() => d.sex = v),
        scroll: false,
      ),
      if (!_minorBlocked && d.minor && d.birthDate != null) ...[
        const SizedBox(height: 22),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Under 18? A parent or guardian OKs your account',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Tk.ink)),
            const SizedBox(height: 4),
            Text(
                context.read<AppState>().guardianTextsLive
                    ? "We'll text them a link to say yes. They decide who can see you, and your account stays private until then."
                    : "Tracka will ask them to say yes once guardian texts are switched on. They decide who can see you, and your account stays private until then.",
                style: TextStyle(fontSize: 13, color: Tk.muted)),
            const SizedBox(height: 14),
            SingleChips<String>(
              options: const {'parent': 'Parent', 'guardian': 'Legal guardian'},
              // Only a parent or legal guardian can consent (a coach can't).
              value: d.guardianRelation == 'guardian' ? 'guardian' : 'parent',
              onChanged: (v) => setState(() => d.guardianRelation = v),
              scroll: false,
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: d.guardianPhone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Their phone number', prefixText: '+233  '),
              onChanged: (v) => setState(() => d.guardianPhone = v),
            ),
            const SizedBox(height: 6),
            // The tick counts only in controlled testing while texts are off (D1).
            if (context.read<AppState>().me?.selfConfirm ?? false) CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: d.guardianConsent,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('They have already said yes', style: TextStyle(fontSize: 14)),
              subtitle: const Text('Until approval texts are switched on, tick this once they agree.',
                  style: TextStyle(fontSize: 12.5, color: Tk.faint)),
              onChanged: (v) => setState(() => d.guardianConsent = v ?? false),
            ),
          ]),
        ),
      ],
    ]);
  }

  // ───────────────────────────── 2 · Location

  Widget _location() {
    final regions = context.watch<AppState>().meta?.regions ?? const <String>[];
    return _scroll('Where are you based?', 'Optional. It helps Pep find games and players near you.', [
      _label('Region', hint: 'others see this'),
      RegionPicker(regions: regions, value: d.region, onChanged: (v) => setState(() => d.region = v)),
      const SizedBox(height: 14),
      _label('Town', hint: 'private'),
      TextFormField(
        initialValue: d.town,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Town', hintText: 'Kumasi'),
        onChanged: (v) => d.town = v,
      ),
      const SizedBox(height: 22),
      const Padding(
        padding: EdgeInsets.only(top: 4, bottom: 8),
        child: Row(children: [
          PepFace(PepMood.listening, size: 18),
          SizedBox(width: 8),
          Text('How should Pep talk to you?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Tk.lab)),
        ]),
      ),
      // Two cards with how each one sounds (canvas: Location).
      for (final (k, t, q) in const [
        ('street', 'Street talk', '"Charlie, you dey check your shoulder well!"'),
        ('coach', 'Coach talk', '"Good scanning before you received the ball."'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            inMutuallyExclusiveGroup: true,
            checked: voice == k,
            button: true,
            label: '$t. $q',
            excludeSemantics: true,
            child: Pressable(
              onTap: () => setState(() => voice = k),
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.select),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  // The picked one: a lime outline and a lime tick (like the pitch picker).
                  color: Tk.card,
                  borderRadius: BorderRadius.circular(Tk.rTile),
                  border: voice == k ? Border.all(color: context.accent.main, width: 1.5) : null,
                ),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink)),
                      const SizedBox(height: 2),
                      Text(q, style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: Tk.muted)),
                    ]),
                  ),
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: voice == k ? context.accent.main : null,
                      border: voice == k ? null : Border.all(color: const Color(0xFF3A3A3A), width: 1.5),
                    ),
                    child: voice == k ? TIcon('check', size: 12, color: context.accent.on, stroke: 6) : null,
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  // ───────────────────────────── 3 · Your journey

  static const _levels = {
    'fun': 'Just for fun',
    'amateur': 'Amateur league',
    'school': 'School team',
    'club': 'Local club',
    'academy': 'Academy',
    'pro': 'Semi-pro or pro',
  };

  // The six goals from the shared goal configuration (state/goal_config.dart).
  static final _goals = [for (final g in goalConfigs.values) (g.id, g.icon, g.label, g.line)];

  // The same words as the goal dropdown and the switch question (widgets/goal_switch.dart).
  (String, String) get _mode => Goals.mode(d.goal, level: d.level);

  Widget _goal() {
    final a = context.accent;
    // The goals this server offers (GET /v1/meta), in its order. Explore is a
    // smaller link underneath; Get discovered, when offered, leads (Stage 7).
    final offered = context.watch<AppState>().offered;
    final main = [for (final g in _goals) if (offered.contains(g.$1) && g.$1 != 'looking') g]
      ..sort((x, y) => offered.indexOf(x.$1).compareTo(offered.indexOf(y.$1)));
    Widget option((String, String, String, String) g, {bool lead = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: lead ? 18 : 12),
            border: d.goal == g.$1 ? a.main : null,
            onTap: () => setState(() => d.goal = g.$1),
            child: Semantics(
              selected: d.goal == g.$1,
              child: Row(children: [
                IconTile(icon: g.$2, color: d.goal == g.$1 || lead ? a.main : Tk.stone, size: lead ? 46 : 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.$3, style: TextStyle(fontFamily: lead ? TType.display : null, fontSize: lead ? 18 : 15, fontWeight: FontWeight.w600, color: Tk.ink)),
                    const SizedBox(height: 2),
                    Text(g.$4, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        );
    return _scroll("What's your goal?", 'You can change it any time.', [
      for (final g in main) option(g, lead: g.$1 == 'discover'),
      if (offered.contains('looking'))
        Center(
          child: TextButton(
            onPressed: () => setState(() => d.goal = 'looking'),
            child: Text(
              d.goal == 'looking' ? 'Just looking around ✓' : 'Just looking around? Have a look first',
              style: TextStyle(color: d.goal == 'looking' ? a.main : Tk.inkSoft, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      if (d.goal != null) ...[
        const SizedBox(height: 10),
        PepNote(mood: PepMood.excited, title: 'How Pep will work with you · ${_mode.$1}', child: Text(_mode.$2)),
      ],
    ]);
  }

  // ───────────────────────────── Improve my game · how you play

  Widget _plays() {
    final mode = goalConfig('improve', playsWith: playsWith, hasDate: dateKind != null && dateAhead != null)!;
    return _scroll('How do you usually play?', "Optional. Pep fits your plan around it, and changes it when things change.", [
      SingleChips<String>(
        options: const {'friends': 'With friends', 'team': 'With a team', 'alone': 'On my own', 'starting': 'Just getting started'},
        value: playsWith ?? '',
        onChanged: (v) => setState(() {
          playsWith = v;
          // Only a team brings team days to the week; nothing else is assumed.
          noTeam = v != 'team';
        }),
        scroll: false,
      ),
      const SizedBox(height: 22),
      _label('Anything coming up?', hint: 'optional'),
      SingleChips<String>(
        options: const {'trial': 'A trial', 'match': 'A big match', 'none': 'Nothing yet'},
        value: dateKind ?? (noDate ? 'none' : ''),
        onChanged: (v) => setState(() {
          noDate = v == 'none';
          dateKind = noDate ? null : v;
          if (noDate) dateAhead = null;
        }),
        scroll: false,
      ),
      if (dateKind != null) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: dateAhead ?? now.add(const Duration(days: 14)),
              firstDate: now,
              lastDate: now.add(const Duration(days: 365)),
            );
            if (picked != null) setState(() => dateAhead = picked);
          },
          icon: const TIcon('calendar', size: 16),
          label: Text(dateAhead == null ? 'Pick the date' : DateFormat('EEE d MMM').format(dateAhead!)),
        ),
      ],
      const SizedBox(height: 18),
      PepNote(mood: PepMood.listening, child: Text('${mode.modeText} You can turn the plan off any time in Pep.')),
    ]);
  }

  Widget _journey() => _scroll('Where are you now?', null, [
        _label('Your level now'),
        SingleChips<String>(options: _levels, value: d.level ?? '', onChanged: (v) => setState(() => d.level = v), scroll: false),
        if (d.goal != 'better') ...[
          const SizedBox(height: 18),
          _label('Your club, academy or school', hint: 'optional'),
          TextFormField(
            initialValue: d.club,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Team name'),
            onChanged: (v) => d.club = v,
          ),
        ],
        if (d.level != null) ...[
          const SizedBox(height: 18),
          PepNote(mood: PepMood.listening, child: Text(_mode.$2)),
        ],
      ]);

  // ───────────────────────────── 4 · Player profile

  static const _styles = {
    'gk': ['Shot-stopper', 'Sweeper keeper', 'Commands the box', 'Good with my feet'],
    'cb': ['Ball-playing', 'Stopper', 'Strong in the air', 'Reads the game'],
    'fb': ['Overlapping', 'Defensive', 'Inverted', 'Wing-back'],
    'dm': ['Ball winner', 'Deep playmaker', 'Anchor'],
    'cm': ['Box to box', 'Playmaker', 'Ball winner', 'Engine'],
    'am': ['Creator', 'Shadow striker', 'Dribbler'],
    'w': ['Inside forward', 'Speed winger', 'Crosser', 'Dribbler'],
    'st': ['Poacher', 'Target forward', 'Pressing forward', 'All-round striker'],
  };

  static String _family(String pos) => switch (pos) {
        'GK' => 'gk',
        'CB' => 'cb',
        'LB' || 'RB' || 'LWB' || 'RWB' => 'fb',
        'CDM' => 'dm',
        'CM' => 'cm',
        'CAM' => 'am',
        'LM' || 'RM' || 'LW' || 'RW' => 'w',
        _ => 'st',
      };

  static const _weak = ['Hard to use', 'Simple passes', 'OK for short passes', 'Good for most things', 'Strong as my best'];

  Widget _profile() {
    final main = d.positionOrder.isEmpty ? null : d.positionOrder.first;
    final styles = main == null ? const <String>[] : [..._styles[_family(main)]!, 'Not sure'];
    return _scroll('Positions and playing style', 'All optional. Skip anything you\'re not sure about.', [
      _label('Your positions', hint: 'up to 4'),
      PitchPicker(
        positions: d.positionOrder,
        onChanged: (v) => setState(() {
          final mainChanged = v.isEmpty || main == null || v.first != main;
          d.positionOrder = v;
          if (mainChanged) d.style = null;
        }),
      ),
      const SizedBox(height: 22),
      _label('Stronger foot'),
      SingleChips<String>(
        options: const {'left': 'Left', 'right': 'Right', 'both': 'Both'},
        value: d.foot ?? '',
        onChanged: (v) => setState(() {
          d.foot = v;
          if (v == 'both') d.weakFoot = 5;
        }),
        scroll: false,
      ),
      const SizedBox(height: 18),
      // Two-footed: locked at 5.
      _label('Weaker foot', hint: d.foot == 'both' ? '5 · you use both' : d.weakFoot == null ? 'tap 1 to 5' : '${d.weakFoot} · ${_weak[d.weakFoot! - 1]}'),
      IgnorePointer(
        ignoring: d.foot == 'both',
        child: Opacity(
          opacity: d.foot == 'both' ? .6 : 1,
          child: SingleChips<int>(
            options: const {1: '1', 2: '2', 3: '3', 4: '4', 5: '5'},
            value: d.foot == 'both' ? 5 : d.weakFoot ?? 0,
            onChanged: (v) => setState(() => d.weakFoot = v),
            scroll: false,
          ),
        ),
      ),
      const SizedBox(height: 18),
      _label('Height', hint: 'optional'),
      HeightField(value: d.heightM, onChanged: (v) => setState(() => d.heightM = v)),
      if (styles.isNotEmpty) ...[
        const SizedBox(height: 18),
        _label('Your style as a ${PitchPicker.nameOf(main!).toLowerCase()}'),
        SingleChips<String>(
          options: {for (final s in styles) s: s},
          value: d.style ?? '',
          onChanged: (v) => setState(() => d.style = v == 'Not sure' ? null : v),
          scroll: false,
        ),
        const SizedBox(height: 8),
        const PepNote(
          mood: PepMood.thinking,
          child: Text("This is how you see your game. After a few videos I'll give you my read too, and you can compare."),
        ),
      ],
    ]);
  }

  // ───────────────────────────── 5 · Schedule

  static const _days = {0: 'Mon', 1: 'Tue', 2: 'Wed', 3: 'Thu', 4: 'Fri', 5: 'Sat', 6: 'Sun'};

  Widget _schedule() {
    final sessions = _sessionsPerWeek;
    return _scroll('Your training week', null, [
      _label('Team training'),
      MultiChips<int>(
        options: _days,
        values: noTeam ? <int>{} : teamDays,
        onChanged: (v) => setState(() {
          noTeam = false;
          teamDays
            ..clear()
            ..addAll(v);
        }),
      ),
      const SizedBox(height: 8),
      MultiChips<String>(
        options: const {'none': 'No team right now'},
        values: noTeam ? {'none'} : <String>{},
        onChanged: (v) => setState(() => noTeam = v.isNotEmpty),
      ),
      if (!noTeam) ...[
        const SizedBox(height: 20),
        _label('Matches usually on'),
        SingleChips<String>(
          options: const {'sat': 'Saturday', 'sun': 'Sunday', 'weekdays': 'Weekdays', 'unsure': 'Not sure'},
          value: matchDay,
          onChanged: (v) => setState(() => matchDay = v),
          scroll: false,
        ),
      ],
      const SizedBox(height: 20),
      _label('Time for extra training each week'),
      SingleChips<String>(
        options: const {'none': 'None', '1h': '1 hour', '2-3h': '2–3 hours', 'more': 'More'},
        value: extra,
        onChanged: (v) => setState(() => extra = v),
        scroll: false,
      ),
      const SizedBox(height: 20),
      _label("What you've got"),
      MultiChips<String>(
        options: const {'ball': 'A ball', 'wall': 'A wall', 'space': 'Space to run', 'cones': 'Cones', 'gym': 'A gym'},
        values: kit,
        onChanged: (v) => setState(() {
          kit
            ..clear()
            ..addAll(v);
        }),
      ),
      const SizedBox(height: 16),
      PepNote(
        mood: PepMood.reading,
        child: Text(
          sessions == 0
              ? 'No extra sessions for now. You can add them any time.'
              : '$sessions short sessions a week, none on match days, light the day before a match.',
        ),
      ),
    ]);
  }

  // ───────────────────────────── 5 · Casual setup

  Widget _casual() {
    return _scroll('When and where do you play?', 'All optional. Pick what fits, or skip.', [
      _label('How often'),
      SingleChips<String>(
        options: const {'most': 'Most days', 'weekly': 'Every week', 'monthly': 'A few times a month', 'whenever': 'Whenever I can'},
        value: often,
        onChanged: (v) => setState(() => often = v),
        scroll: false,
      ),
      const SizedBox(height: 20),
      _label('Usually on'),
      MultiChips<int>(
        options: _days,
        values: playDays,
        onChanged: (v) => setState(() {
          playDays
            ..clear()
            ..addAll(v);
        }),
      ),
      const SizedBox(height: 20),
      _label('What kind of games'),
      MultiChips<String>(
        options: const {
          '5-a-side': '5-a-side',
          '7-a-side': '7-a-side',
          '11-a-side': '11-a-side',
          'astro': 'Astro turf',
          'grass': 'Grass',
          'beach': 'Beach',
        },
        values: games,
        onChanged: (v) => setState(() {
          games
            ..clear()
            ..addAll(v);
        }),
      ),
      const SizedBox(height: 20),
      _label('What would help'),
      MultiChips<String>(
        options: const {
          'pitches': 'Find pitches near me',
          'games': 'Find a game to join',
          'fit': 'Stay fit between games',
          'warmups': "Warm-ups so I don't get hurt",
          'tricks': 'Learn a few tricks',
        },
        values: help,
        onChanged: (v) => setState(() {
          help
            ..clear()
            ..addAll(v);
        }),
      ),
    ]);
  }

  // ───────────────────────────── All set

  Widget _ready() {
    final s = context.read<AppState>();
    final a = context.accent;
    final age = s.me?.profile.age;
    final goal = _goals.where((g) => g.$1 == d.goal).firstOrNull;
    final explorer = d.goal == 'looking';
    final here = [
      if (d.level != null) _levels[d.level] else 'Starting out',
      if (d.positionOrder.isNotEmpty) d.positionOrder.first,
      if (age != null) (age < 13 ? 'U13' : age < 15 ? 'U15' : age < 17 ? 'U17' : age < 20 ? 'U20' : 'Adult'),
    ].join(' · ');
    final h = MediaQuery.sizeOf(context).height;
    final hero = (h * 0.6).clamp(300.0, 540.0);
    Widget stop(Widget mark, String title, String sub, Color colour) => Row(children: [
          SizedBox(width: 30, child: Center(child: mark)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: colour)),
              Text(sub, style: const TextStyle(fontSize: 13, color: Tk.muted)),
            ]),
          ),
        ]);
    // Canvas "All set": a pitch at the top fading to black, your road below it.
    return ListView(padding: EdgeInsets.zero, children: [
      SizedBox(
        height: hero,
        child: Stack(fit: StackFit.expand, children: [
          const CustomPaint(painter: PitchPainter()),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .4, 1],
                colors: [Color(0x4D000000), Color(0x1A000000), Color(0xFF000000)],
              ),
            ),
          ),
          const Positioned(left: 24, top: 40, child: TrackaLogo(size: 30)),
          Positioned(
            left: 24,
            right: 24,
            bottom: 8,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('All set, ${d.firstName.trim()}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: a.main)),
              const SizedBox(height: 6),
              // Explorers may not play at all: no "your game" for them.
              Text(
                  explorer
                      ? 'Have a look\naround.'
                      : _casualPlay
                          ? 'Your game\nstarts today.'
                          : d.goal == 'discover'
                              ? 'Your profile\nstarts today.'
                              : 'Your road\nstarts today.',
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 40, height: 1)),
            ]),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
        child: Stack(children: [
          // The road: main colour from you, fading through grey to your gold goal.
          Positioned(
            left: 14,
            top: 20,
            bottom: 20,
            child: Container(
              width: 2,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, .45, .6, 1],
                  colors: [a.main, a.main, const Color(0xFF3A3D36), Tk.gold],
                ),
              ),
            ),
          ),
          Column(children: [
            stop(
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: a.main, boxShadow: [BoxShadow(color: a.main.withValues(alpha: .18), spreadRadius: 6)]),
                child: TIcon('pin', size: 14, color: a.on, solid: true),
              ),
              "You're here",
              // No club, position or level is ever assumed for an Explorer.
              explorer ? 'Just looking, no football needed' : here.isEmpty ? 'Starting out' : here,
              a.main,
            ),
            const SizedBox(height: 24),
            stop(
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Tk.bg, border: Border.all(color: a.main, width: 2)),
                child: Text('1', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: a.main)),
              ),
              _casualPlay
                  ? 'Keep playing'
                  : explorer
                      ? 'Watch, save, follow'
                      : d.goal == 'discover'
                          ? 'Show how you play'
                          : 'Put in the work',
              _casualPlay
                  ? 'Games, pitches, staying fit'
                  : explorer
                      ? 'Videos and challenges on Pitchside'
                      : d.goal == 'discover'
                          ? 'A video your way, then share your card'
                          : 'Small steps, every week',
              Tk.ink,
            ),
            const SizedBox(height: 24),
            stop(
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Tk.gold, borderRadius: BorderRadius.circular(9)),
                child: const TIcon('flag', size: 14, color: Colors.black, solid: true),
              ),
              explorer ? 'A goal, if you want one' : goal?.$3 ?? 'Find your goal',
              explorer ? 'Tell Pep any time' : 'Your goal',
              Tk.gold,
            ),
          ]),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(children: [
          // One way in (spec §4). Explorers land on Pitchside (the shell reads
          // the goal's landing tab); Pep's Home tour is offered to everyone else.
          if (d.goal == 'looking')
            BCta('Start exploring', onTap: s.finishOnboarding)
          else ...[
            BCta("Let's go", onTap: s.finishOnboarding),
            TextButton(
              onPressed: () async {
                await showHowPepWorks(context);
                s.startTour();
                await s.finishOnboarding();
              },
              child: const Text('Show me around first'),
            ),
          ],
        ]),
      ),
    ]);
  }
}

/// "How Pep works" (canvas: Pep › Before you start). Shown once, before the
/// player's first day: what Pep is, where numbers come from, that Pep is not
/// a doctor, that their coach comes first, and that clips stay private.
Future<void> showHowPepWorks(BuildContext context) {
  Widget row(String ic, Color c, Color bg, String t, String d) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconTile(icon: ic, size: 40),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Tk.ink)),
              const SizedBox(height: 2),
              Text(d, style: const TextStyle(fontSize: 13, height: 1.45, color: Tk.muted)),
            ]),
          ),
        ]),
      );
  return showEditSheet<void>(
    context,
    title: 'How Pep works',
    child: Builder(
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        row('pep', Tk.pep, Tk.pepTile, 'Pep is an AI guide', 'It can get things wrong or miss things in a video. Its tips are a guide, not orders.'),
        row('chart', ctx.accent.main, ctx.accent.tile, 'Numbers come from your videos',
            'Times and counts are measured from video, not guessed. A far or shaky camera can throw them off.'),
        row('hurt', Tk.gold, Tk.goldTile, 'Pep is not a doctor',
            'It never diagnoses injuries or gives food plans. If something hurts, stop and see a doctor or physio.'),
        row('users', Tk.stone, Tk.stoneTile, 'Your coach comes first', 'Check big changes to your training with your coach or a trusted adult.'),
        row('lock', Tk.stone, Tk.stoneTile, 'Your videos stay private', 'Nothing is shared unless you choose to. Under 18? Your guardian decides too.'),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Got it'))),
      ]),
    ),
  );
}
