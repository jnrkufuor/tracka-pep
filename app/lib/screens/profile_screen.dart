import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/clip_card.dart';
import '../widgets/goal_switch.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/pitch_picker.dart';
import '../widgets/profile_fields.dart';
import '../widgets/skill_areas_view.dart';
import 'card_screens.dart';
import 'games_screens.dart' show WhereYouPlay;
import 'feed_screens.dart' show FeedScreen;
import 'pep_destinations.dart' show planIsOn;
import 'pep_screen.dart' show NumbersScreen;
import 'pitchside_screen.dart' show AllChallengesScreen;
import 'saved_screen.dart';
import 'training_screens.dart' show SessionsScreen;
import 'settings_screen.dart';
import 'videos_screen.dart';
import 'home_screen.dart' show openUpload;

/// Your profile and settings.
/// Me (canvas: Me). Your card, what scouts look for, your bests, your clips,
/// what you're working towards, your details, and who can see your profile.
/// Private by default; bands, never a 0-100 score.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.initialTab});

  /// Open on this destination: growth (Skills), clips, activity or about.
  final String? initialTab;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  CardState? card;
  FocusState? focus;

  /// Where you play: the pitches of your games (canvas: Me for casual players).
  List<Place> places = const [];

  /// Skills · Videos · Activity · About (UX spec v1.1 §9). Null: the default
  /// for this player (Skills when there's evidence, else Videos).
  String? tab;

  /// Activity counts (existing records only: no new history system, D7).
  int? savedCount;
  int? triedCount;

  /// Videos tab: all | feed | portfolio (one list with a dropdown).
  String videoView = 'all';

  int? _visit;

  /// Coming back to Me starts on Skills again, not the tab you left it on.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = TabVisit.of(context);
    if (v != null && _visit != null && v != _visit) {
      tab = null;
      videoView = 'all';
    }
    _visit = v;
  }

  @override
  void initState() {
    super.initState();
    tab = widget.initialTab;
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final c = await api.card();
      if (mounted) setState(() => card = c);
    } catch (_) {}
    try {
      final f = await api.focus();
      if (mounted) setState(() => focus = f);
    } catch (_) {}
    try {
      final g = await api.games();
      if (mounted) setState(() => places = g.places);
    } catch (_) {}
    try {
      final sv = await api.saved();
      if (mounted) setState(() => savedCount = sv.length);
    } catch (_) {}
    try {
      final ch = await api.challenges();
      if (mounted) setState(() => triedCount = ch.past.length);
    } catch (_) {}
  }

  void _go(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)).then((_) => _load());
  void _portfolio() => _go(const PortfolioScreen());

  // Goal names come from the shared goal configuration (state/goal_config.dart).
  static final _goals = {for (final g in goalConfigs.values) g.id: g.label};
  static const _levelWords = {'fun': 'Just for fun', 'amateur': 'Amateur league', 'school': 'School team', 'club': 'Local club', 'academy': 'Academy', 'pro': 'Semi-pro or pro'};
  static const _weak = ['Hard to use', 'Simple passes', 'OK for short passes', 'Good for most things', 'Strong as my best'];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final me = s.me;
    if (me == null) return const SizedBox.shrink();
    final c = card;
    final areas = s.coach?.skillAreas;
    final seen = (areas?.measured ?? 0) > 0 || (focus?.bests.isNotEmpty ?? false);
    final p = me.profile;
    final explorer = p.goal == 'looking';
    // Explore (D6): a community profile, with the player card only if they
    // turned it on, or already had one before switching (it's kept, private).
    final hasCard = !explorer || (s.settings.playerCard ?? p.positions.isNotEmpty);
    // Skills only where development is on and relevant, never an empty grid
    // for a Casual or Explore player (spec §9).
    // Find my game and Get discovered too: Pep's measurements are optional
    // there (Stage 7), so Skills appears once there's something measured.
    final skills = !explorer && (!const ['fun', 'play', 'discover'].contains(p.goal) || seen);
    final shown = tab ?? (skills && seen ? 'growth' : 'clips');
    // Stage 7c: no About tab with a card: the details live on its back.
    // Explorers without a card keep About (their community profile).
    final tabs = {if (skills) 'growth': 'Skills', 'clips': 'Videos', 'activity': 'Activity', if (!hasCard) 'about': 'About'};
    final current = tabs.containsKey(shown) ? shown : 'clips';
    if (!hasCard) return _explorer(s, p, tabs, current);
    final cc = c?.card;
    final shirt = cc?.shirtName ?? p.shirtName ?? p.displayName;
    // The card shows the first name small and the last name big, from the
    // player's name (the shirt name is often "K. ASANTE").
    final full = p.displayName.trim().isNotEmpty ? p.displayName : shirt;
    final names = full.split(RegExp(r'[ .]+')).where((x) => x.isNotEmpty).toList();
    String cap(String x) => x.isEmpty ? x : '${x[0].toUpperCase()}${x.substring(1)}';
    // Canvas "1 · Me": the player card, your facts, then Skills · Videos ·
    // About. Share sits by Settings at the top (Edit lives in Settings).
    final children = <Widget>[
      Row(children: [
        Expanded(child: Text('Me', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: 30))),
        // Share only when it's allowed (spec §9: "share when eligible"; under 18
        // that means the guardian said yes to card sharing).
        BRoundButton(icon: 'gear', label: 'Settings', onTap: () => _go(const SettingsScreen())),
      ]),
      PlayerCardHero(
        number: cc?.shirtNumber ?? p.shirtNumber,
        first: names.length > 1 ? names.first : null,
        last: names.isEmpty ? shirt : names.last,
        position: (cc?.positions.isNotEmpty ?? false) ? cc!.positions.first : (p.positions.isEmpty ? null : p.positions.first),
        // Your club, academy or school by name, and your town (only you see
        // the town; a shared card shows the region).
        line: [
          if (p.club?.isNotEmpty ?? false) p.club! else if (cc?.level != null) cc!.level!,
          if (p.town?.isNotEmpty ?? false) p.town! else if ((cc?.region ?? p.region) != null) cc?.region ?? p.region!,
        ].join(', '),
        photo: p.photoUrl,
        // Stage 7b: the card is a summary. Front: name and age. Back (tap
        // to turn it): style and the details that used to sit under it.
        age: p.age,
        style: cc?.style ?? p.style,
        // Everything About used to hold (Stage 7c), on the back of the card.
        facts: [
          // The group from the same age, always (server: scoring/norms.age_band).
          ('Age', p.age == null ? '–' : '${p.age} (${ageGroupFor(p.age!)})'),
          ('Positions', p.positions.isEmpty ? '–' : p.positions.join(', ')),
          ('Foot', p.foot == null ? '–' : cap(p.foot!)),
          ('Weaker foot', p.weakFoot == null ? '–' : '${p.weakFoot}'), // drawn as 5 dots on the card
          ('Height', p.heightM == null ? '–' : '${(p.heightM! * 100).round()} cm'),
          ('Level', cc?.level ?? (p.level == null ? '–' : _levelWords[p.level] ?? p.level!)),
          ('Club', p.club?.isNotEmpty ?? false ? p.club! : '–'),
          ('Town', p.town?.isNotEmpty ?? false ? p.town! : (p.region ?? '–')),
        ],
      ),
      // Round 5: two glass buttons under the card, words and icon, instead
      // of the share icon at the top and the preview/portfolio/share rows.
      // Preview lives in Share (it shows what people see). Under 18, Share
      // says the guardian's yes comes first.
      Row(children: [
        Expanded(child: _GlassAction(icon: 'portfolio', label: 'Portfolio', onTap: () => _go(const PortfolioScreen()))),
        // Sharing only when it's allowed (under 18: the guardian's yes).
        if (me.can('shareCard')) ...[
          const SizedBox(width: 10),
          Expanded(child: _GlassAction(icon: 'share', label: 'Share', onTap: () => _go(const ShareCardScreen()))),
        ],
      ]),
      if (!me.can('shareCard')) Text('Under 18: your guardian says yes first', style: bNote),
      UnderlineTabs<String>(options: tabs, value: current, onChanged: (v) => setState(() => tab = v)),
      ..._tab(s, current, areas, seen),
    ];
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await s.refresh();
            await _load();
          },
          child: ListView(padding: EdgeInsets.fromLTRB(16, 14, 16, 110 + MediaQuery.paddingOf(context).bottom), children: [
            for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 14), FadeInUp(index: i, child: w)],
          ]),
        ),
      ),
    );
  }

  /// One of Me's four destinations (spec §9): Skills (evidence, not the plan:
  /// that's Pep), Videos (one library: All, On your feed, Portfolio),
  /// Activity (links to existing records) and About.
  List<Widget> _tab(AppState s, String t, SkillAreas? areas, bool seen) => switch (t) {
        'clips' => _clips(s),
        // Stage 7c: About is gone when there's a card (details are on its
        // back), so an explorer's "Hide my player card" sits under Activity.
        'activity' => [
            ..._activity(s),
            if (s.me!.profile.goal == 'looking' && (s.settings.playerCard ?? s.me!.profile.positions.isNotEmpty)) _about(s.me!.profile).first,
          ],
        'about' => _about(s.me!.profile),
        _ => [
            if (!seen)
              BPepNote(
                mood: PepMood.watching,
                title: "I haven't seen you play yet",
                text: 'Your skills fill in from your videos and tests. What to work on next is in Pep.',
                onTap: () => s.openTab(2),
              ),
            ..._growth(areas),
          ],
      };

  /// Activity (D7): a few doors to records that already exist. No new history.
  List<Widget> _activity(AppState s) {
    final posted = s.videos.where((v) => v.postId != null).length;
    final w = s.week;
    final sessionsDone = [for (final d in w?.days ?? const <WeekDay>[]) ...d.items.where((i) => i.isPep && i.status == 'done')].length;
    final rows = <(String, Color, String, String, VoidCallback)>[
      ('bookmark', Tk.gold, 'Saved posts', savedCount == null ? 'Videos you saved on Pitchside' : '$savedCount saved', () => _go(const SavedScreen())),
      ('users', Tk.blue, 'Following feed', 'Videos from players you follow', () => _go(const FeedScreen(initialTab: 'following'))),
      ('clip', Tk.green, 'Your posts on Pitchside', posted == 1 ? '1 video posted' : '$posted videos posted', () => setState(() {
            tab = 'clips';
            videoView = 'feed';
          })),
      ('trophy', Tk.gold, 'Challenges you tried', triedCount == null ? 'Your results, private unless posted' : '$triedCount tried', () => _go(const AllChallengesScreen())),
      if (planIsOn(s)) ('cone', Tk.green, 'Sessions done this week', sessionsDone == 1 ? '1 session' : '$sessionsDone sessions', () => _go(const SessionsScreen())),
    ];
    return [
      Panel(flat: true, 
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          for (final (k, (icon, colour, title, sub, go)) in rows.indexed)
            BRow(icon: icon, iconColor: colour, title: title, sub: sub, chevron: true, divider: k < rows.length - 1, onTap: go),
        ]),
      ),
      const InfoNote('Only you see your activity.'),
    ];
  }

  /// Explore without a player card (D6): a minimal community profile, the same
  /// destinations minus Skills, and the card as an option, never a must.
  Widget _explorer(AppState s, Profile p, Map<String, String> tabs, String current) {
    final a = context.accent;
    final initials = p.displayName.split(' ').where((x) => x.isNotEmpty).take(2).map((x) => x[0]).join().toUpperCase();
    final children = <Widget>[
      Row(children: [
        Expanded(child: Text('Me', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: 30))),
        _GlassButton(icon: 'gear', label: 'Settings', onTap: () => _go(const SettingsScreen())),
      ]),
      Row(children: [
        _Avatar(url: p.photoUrl, initials: initials, size: 64, ring: a.main),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.firstName, style: const TextStyle(fontFamily: TType.display, fontSize: 24, fontWeight: FontWeight.w600, color: Tk.ink)),
            Text(['Just looking around', if (p.region != null) p.region!].join(' · '), style: bNote),
          ]),
        ),
      ]),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.positions.isNotEmpty ? 'Your player card is hidden' : 'Want a player card?', style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink)),
          const SizedBox(height: 4),
          Text(
            p.positions.isNotEmpty
                ? 'Your football details and videos are all kept. Show it again whenever you like.'
                : "It's optional and private until you choose to share it. You can keep just looking around.",
            style: bNote,
          ),
          const SizedBox(height: 12),
          BCta(p.positions.isNotEmpty ? 'Show my player card' : 'Create my player card', ghost: true, onTap: () async {
            try {
              await s.saveSettings({'playerCard': true});
            } catch (e) {
              if (mounted) showToast(context, "Couldn't do that", detail: '$e', ok: false);
            }
          }),
        ]),
      ),
      UnderlineTabs<String>(options: tabs, value: current, onChanged: (v) => setState(() => tab = v)),
      ..._tab(s, current, null, false),
    ];
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await s.refresh();
            await _load();
          },
          child: ListView(padding: EdgeInsets.fromLTRB(20, 14, 20, 110 + MediaQuery.paddingOf(context).bottom), children: [
            for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 16), FadeInUp(index: i, child: w)],
          ]),
        ),
      ),
    );
  }

  void _openSkill(SkillAreas areas, SkillItem i) {
    final g = areas.groups.where((g) => g.items.contains(i)).firstOrNull;
    _go(SkillScreen(item: i, group: g?.name ?? '', comparedWith: areas.comparedWith));
  }

  List<Widget> _growth(SkillAreas? areas) {
    final bests = focus?.bests ?? const [];
    return [
      if (areas != null) ...[
        BLab('Your skill profile', link: 'About', onLink: () => _go(const AreasScreen())),
        // Round 3, option C: the main position as a row, like the goal pill
        // and other rows: a glass circle with the short code, the name, a
        // chevron. It decides which skills Pep rates.
        Builder(builder: (context) {
          final code = context.read<AppState>().me?.profile.positions.firstOrNull;
          return Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            onTap: () => _go(const EditProfileScreen(tab: 'football')),
            child: Semantics(
              button: true,
              label: 'Main position, ${_posName(code)}. Change',
              excludeSemantics: true,
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: GlassCircle.decoration,
                  child: Text(code ?? '–', style: TType.rowTitle.copyWith(fontSize: 13, color: context.accent.main)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('MAIN POSITION', style: TType.eyebrow.copyWith(fontSize: 10.5, color: Tk.muted)),
                    const SizedBox(height: 2),
                    Text(_posName(code), style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.ink)),
                  ]),
                ),
                const TIcon('chevron', size: 12, color: Tk.muted),
              ]),
            ),
          );
        }),
        SkillAreasView(areas: areas, onOpen: (i) => _openSkill(areas, i)),
      ],
      if (bests.isNotEmpty) ...[
        BLab('Your bests', link: 'Progress', onLink: () => _go(const NumbersScreen())),
        // One list card (canvas: Bests), opening Focus and tests.
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          onTap: () => _go(const NumbersScreen()),
          child: Column(children: [
            for (final b in bests)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: null, // Round 6: no lines in lists
                child: Row(children: [
                  IconTile(icon: b.unit == 's' ? 'clock' : 'target', size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.label, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                      Text(b.unit == 's' ? 'Pep timed this from your video' : 'Pep counted this from your video', style: bNote),
                    ]),
                  ),
                  Text('${b.value}${b.unit.isEmpty ? '' : ' ${b.unit}'}', style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
                ]),
              ),
          ]),
        ),
      ],
    ];
  }

  List<Widget> _clips(AppState s) {
    final usable = s.videos.where(PortfolioScreen.usable).toList();
    final ids = card?.portfolio ?? const <String>[];
    final shown = switch (videoView) {
      'portfolio' => [for (final id in ids) ...usable.where((v) => v.id == id)],
      'feed' => s.videos.where((v) => v.postId != null).toList(),
      _ => s.videos.take(12).toList(),
    };
    // One list with a dropdown (feedback 9): All videos, On your feed,
    // Portfolio. Manage shows when you're looking at the portfolio. Press and
    // hold any video for its menu.
    return [
      Row(children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Dropdown<String>(
              options: const {'all': 'All videos', 'feed': 'On your feed', 'portfolio': 'Portfolio'},
              value: videoView,
              onChanged: (v) => setState(() => videoView = v),
            ),
          ),
        ),
        if (videoView == 'portfolio') SeeAll('Manage', onTap: _portfolio),
        if (videoView == 'all' && s.videos.length > 12) SeeAll('See all', onTap: () => _go(const VideosScreen())),
      ]),
      if (shown.isEmpty)
        switch (videoView) {
          'portfolio' => EmptyState(compact: true, icon: 'portfolio', title: 'Nothing in your portfolio', message: 'Pick up to 6 videos that show your best. They go with your card when you share it.', actionLabel: 'Pick videos', onAction: _portfolio),
          'feed' => const EmptyState(compact: true, icon: 'clip', title: 'Not on Pitchside yet', message: 'Post one of your videos to Pitchside and other players can see it here.'),
          _ => EmptyState(compact: true, icon: 'clip', title: 'No videos yet', message: 'Film a match, a drill or a challenge. Pep watches it and tells you what went well.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
        }
        gap(),
        const FieldLabel('You play in'),
        SingleChips<String>(
          options: const {'male': "Boys' or men's", 'female': "Girls' or women's"},
          value: sex ?? '',
          scroll: false,
          onChanged: (v) {
            setState(() => sex = v);
            _set('sex', v, now: true);
          },
        ),
        gap(),
        // Stage 7, Get discovered: optional words for the player profile.
        // Adults' show on the shared card; under 18 they stay in the app.
        const FieldLabel('A few words about your game (optional)'),
        TextFormField(
          initialValue: _t('bio', p.bio),
          maxLength: 400,
          maxLines: 3,
          minLines: 2,
          decoration: const InputDecoration(hintText: 'How you play, where you play, what you are working on'),
          onChanged: (v) => _set('bio', v.trim()),
        ),
        Text(
          (p.age ?? 99) < 18
              ? "Stays in the app: it isn't on your shared card while you're under 18. Don't add your phone, school or address."
              : "Shows on your card when you share it. Don't add your phone, school or address.",
          style: bNote,
        ),
        ] else if (_tab == 'football') ...[
        const FieldLabel('Your positions'),
        PitchPicker(positions: positions, onChanged: (v) {
          setState(() => positions = v);
          if (v.isNotEmpty) _set('positions', v, now: true);
        }),
        gap(),
        const FieldLabel('Stronger foot'),
        SingleChips<String>(
          options: const {'left': 'Left', 'right': 'Right', 'both': 'Both'},
          value: foot ?? '',
          scroll: false,
          onChanged: (v) {
            setState(() {
              foot = v;
              if (v == 'both') weakFoot = 5;
            });
            _set('foot', v, now: true);
          },
        ),
        gap(),
        // Two-footed: both feet are your best, so the weaker foot is locked at 5.
        FieldLabel(foot == 'both' ? 'Weaker foot: 5, you use both' : 'Weaker foot, 1 to 5'),
        IgnorePointer(
          ignoring: foot == 'both',
          child: Opacity(
            opacity: foot == 'both' ? .6 : 1,
            child: SingleChips<int>(
              options: const {1: '1', 2: '2', 3: '3', 4: '4', 5: '5'},
              value: foot == 'both' ? 5 : weakFoot ?? 0,
              scroll: false,
              onChanged: (v) {
                setState(() => weakFoot = v);
                _set('weakFoot', v, now: true);
              },
            ),
          ),
        ),
        gap(),
        const FieldLabel('Height'),
        HeightField(value: height, onChanged: (v) {
          setState(() => height = v);
          _set('heightM', v);
        }),
        gap(),
        const FieldLabel('Your style'),
        TextFormField(initialValue: style, maxLength: 40, decoration: const InputDecoration(counterText: '', hintText: 'Playmaker'), onChanged: (v) => _set('style', v.trim())),
        ] else ...[
        RegionPicker(regions: meta?.regions ?? const [], value: region, onChanged: (v) {
          setState(() => region = v);
          if (v != null) _set('region', v, now: true);
        }),
        const SizedBox(height: 12),
        TextFormField(initialValue: _t('town', p.town), decoration: const InputDecoration(labelText: 'Town (private)'), onChanged: (v) => _set('town', v.trim())),
        const SizedBox(height: 12),
        TextFormField(initialValue: _t('club', p.club), decoration: const InputDecoration(labelText: 'Club, academy or school'), onChanged: (v) => _set('club', v.trim())),
        gap(),
        DropdownField<String>(label: 'Your level now', options: {'': 'Not set', ..._levels}, value: level ?? '', onChanged: (v) {
          if (v.isEmpty) return;
          setState(() => level = v);
          _set('level', v, now: true);
        }),
        gap(),
        DropdownField<String>(
          label: 'Your goal',
          // The offered goals, plus your own if it isn't offered any more.
          options: {'': 'Pick a goal', for (final id in Goals.forPicker(context.read<AppState>())) id: _goals[id] ?? id},
          value: goal ?? '', onChanged: (v) async {
          if (v.isEmpty) return;
          if (v == goal) return;
          // A new goal means a new Home: Pep asks first, then rearranges it,
          // takes you Home and says what changed (widgets/goal_switch.dart).
          if (await changeGoal(context, v) && mounted) setState(() => goal = v);
        }),
        ],
        const SizedBox(height: 14),
        const InfoNote('Others only ever see your shirt name, position, age group and region. Your full name, date of birth and town stay private.'),
      ])),
    );
  }
}

/// Settings › Main colour (canvas: "Settings › Main colour"). Tap a colour and
/// the whole app re-colours at once; it saves straight away. Pep stays purple
/// and warnings stay gold whatever you pick.
class MainColourPicker extends StatelessWidget {
  const MainColourPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final current = MainColour.fromName(s.settings.mainColour);
    Future<void> pick(MainColour c) async {
      try {
        await s.saveSettings({'mainColour': c.name});
      } catch (_) {
        if (context.mounted) {
          showToast(context, "Couldn't save that", detail: 'Check your connection and try again.', aboveTabs: false, ok: false);
        }
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('The colour that marks you: your buttons, your progress and your player card.',
          style: TextStyle(fontSize: 14, color: Tk.muted, height: 1.45)),
      const SizedBox(height: 20),
      Wrap(spacing: 14, runSpacing: 16, children: [
        for (final c in MainColour.values)
          Semantics(
            button: true,
            selected: c == current,
            label: c.label,
            excludeSemantics: true,
            child: Pressable(
              onTap: () => pick(c),
              child: SizedBox(
                width: 64,
                child: Column(children: [
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.select),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.main,
                      border: Border.all(color: c == current ? Tk.ink : Colors.transparent, width: 2.5),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(c.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: c == current ? Tk.ink : Tk.muted, fontWeight: c == current ? FontWeight.w600 : FontWeight.w500)),
                ]),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 22),
      const InfoNote('Pep always stays purple and warnings always stay gold. People you share your card with see your colour.'),
    ]);
  }
}


/// A wide glass button with an icon and a word (Round 5): the same clear
/// glass as the round buttons, pressed in while held.
class _GlassAction extends StatefulWidget {
  const _GlassAction({required this.icon, required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_GlassAction> createState() => _GlassActionState();
}

class _GlassActionState extends State<_GlassAction> {
  bool _held = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: Listener(
          onPointerDown: (_) => setState(() => _held = true),
          onPointerUp: (_) => setState(() => _held = false),
          onPointerCancel: (_) => setState(() => _held = false),
          child: Pressable(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: GlassCircle.decoration.gradient,
                border: GlassCircle.decoration.border,
                color: _held ? const Color(0x14FFFFFF) : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TIcon(widget.icon, size: 18, color: Tk.ink),
                const SizedBox(width: 8),
                Flexible(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
              ]),
            ),
          ),
        ),
      );
}
