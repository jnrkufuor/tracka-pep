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
import '../widgets/swipe_tabs.dart';
import '../widgets/clip_card.dart';
import '../widgets/goal_switch.dart';
import '../widgets/ds.dart';
import '../widgets/focus_picker.dart' show pickFocus;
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
    // Stage 7f: to get discovered, your videos are what people look at, so
    // Videos comes first (and opens first); Skills follows.
    final videosFirst = p.goal == 'discover';
    final shown = tab ?? (skills && seen && !videosFirst ? 'growth' : 'clips');
    // Stage 7c: no About tab with a card: the details live on its back.
    // Explorers without a card keep About (their community profile).
    final tabs = videosFirst
        ? {'clips': 'Videos', if (skills) 'growth': 'Skills', 'activity': 'Activity', if (!hasCard) 'about': 'About'}
        : {if (skills) 'growth': 'Skills', 'clips': 'Videos', 'activity': 'Activity', if (!hasCard) 'about': 'About'};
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
        // Round 11: the card's own colour (Settings › Customise).
        look: context.watch<AppState>().settings.cardLook,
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
      // Stage 7g: swipeable tabs; each keeps its place (widgets/swipe_tabs.dart).
      SwipeTabs<String>(
        key: ValueKey(tabs.keys.join()),
        tabs: tabs,
        value: current,
        onChanged: (v) => tab = v,
        page: (context, t) => SwipeTabs.stack(_tab(s, t, areas, seen), gap: 14),
      ),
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
      ('pitch', Tk.green, 'Your posts on Pitchside', posted == 1 ? '1 video posted' : '$posted videos posted', () => setState(() {
            tab = 'clips';
            videoView = 'feed';
          })),
      ('trophy', Tk.gold, 'Challenges you tried', triedCount == null ? 'Your results, private unless posted' : '$triedCount tried', () => _go(const AllChallengesScreen())),
      if (planIsOn(s)) ('pep', Kinds.pep, 'Sessions done this week', sessionsDone == 1 ? '1 session' : '$sessionsDone sessions', () => _go(const SessionsScreen())),
    ];
    return [
      Panel(flat: true, 
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          for (final (k, (icon, colour, title, sub, go)) in rows.indexed)
            BRow(icon: icon, iconColor: colour, title: title, sub: sub, chevron: true, divider: k < rows.length - 1, onTap: go),
        ]),
      ),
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
      SwipeTabs<String>(
        key: ValueKey(tabs.keys.join()),
        tabs: tabs,
        value: current,
        onChanged: (v) => tab = v,
        page: (context, t) => SwipeTabs.stack(_tab(s, t, null, false), gap: 16),
      ),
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
    _go(SkillScreen(item: i, group: g?.name ?? '', comparedWith: areas.comparedWith, onFilm: () => openUpload(context)));
  }

  List<Widget> _growth(SkillAreas? areas) {
    final bests = focus?.bests ?? const [];
    return [
      if (areas != null) ...[
        // Owner, Stage 7h: change what Pep works on right here (Focus, top
        // right). About moves under the skills, where it explains them.
        BLab('Your skill profile', link: 'Focus', onLink: () async {
          if (await pickFocus(context)) _load();
        }),
        // Round 3, option C: the main position as a row, like the goal pill
        // and other rows: a glass circle with the short code, the name, a
        // chevron. It decides which skills Pep rates.
        Builder(builder: (context) {
          final code = context.read<AppState>().me?.profile.positions.firstOrNull;
          return Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            // Round 10: change it right here in a sheet; you stay on Skills.
            onTap: () => editPositions(context),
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
        Center(child: TextButton(onPressed: () => _go(const AreasScreen()), child: const Text('About your skill profile'))),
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
          'feed' => const EmptyState(compact: true, icon: 'pitch', title: 'Not on Pitchside yet', message: 'Post one of your videos to Pitchside and other players can see it here.'),
          _ => EmptyState(compact: true, icon: 'clip', title: 'No videos yet', message: 'Film a match, a drill or a challenge. Pep watches it and tells you what went well.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
        }
      else
        ClipGrid(videos: shown, portfolio: ids, onChanged: _load),
    ];
  }

  List<Widget> _about(Profile p) {
    Widget detail(String k, String v, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: null, // Round 6: no lines in lists
          child: Row(children: [
            Expanded(child: Text(k, style: const TextStyle(fontSize: 14, color: Tk.muted))),
            Flexible(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Tk.ink))),
          ]),
        );
    final rows = <(String, String)>[
      ('Positions', p.positions.isEmpty ? '–' : p.positions.join(', ')),
      if (p.style != null) ('Your style', p.style!),
      ('Stronger foot', p.foot == null ? '–' : '${p.foot![0].toUpperCase()}${p.foot!.substring(1)}'),
      if (p.weakFoot != null) ('Weaker foot', '${p.weakFoot} · ${_weak[p.weakFoot! - 1]}'),
      ('Height', p.heightM == null ? '–' : '${(p.heightM! * 100).round()} cm'),
      ('Club, academy or school', p.club?.isNotEmpty ?? false ? p.club! : '–'),
      if (p.level != null) ('Level', _levelWords[p.level] ?? p.level!),
      if (p.town?.isNotEmpty ?? false) ('Town or city', p.town!),
      if (p.region != null) ('Region', p.region!),
      if (p.shirtName != null) ('Shirt', [p.shirtName!, if (p.shirtNumber != null) '${p.shirtNumber}'].join(' · ')),
      ('Born', p.birthDate == null ? '–' : DateFormat.yMMMd().format(p.birthDate!)),
    ];
    final st = context.read<AppState>();
    final explorerCard = p.goal == 'looking' && (st.settings.playerCard ?? p.positions.isNotEmpty);
    return [
      // Explore: the card is optional, so it can be hidden again. Nothing is
      // deleted, and a shared link stops working while it's hidden.
      if (explorerCard)
        Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: BRow(
            icon: 'pep',
            title: 'Hide my player card',
            sub: 'Your details and videos stay. Show it again any time.',
            divider: false,
            onTap: () async {
              final sure = await confirmSheet(context,
                  title: 'Hide your player card?',
                  text: "Me shows your community profile instead, and a shared card link stops working. Nothing is deleted.",
                  action: 'Hide it',
                  keep: 'Keep it');
              if (sure) {
                await st.saveSettings({'playerCard': false});
                if (mounted) setState(() => tab = null);
              }
            },
          ),
        ),
      const BLab('Working towards'),
      Panel(
        onTap: () => _go(const EditProfileScreen()),
        child: Row(children: [
          // The goal's own icon and colour, as on Home's goal pill.
          IconTile(icon: goalConfigs[p.goal]?.icon ?? 'flag', color: goalConfigs[p.goal]?.colour ?? Tk.stone, size: 38),
          const SizedBox(width: 12),
          Expanded(child: Text(_goals[p.goal] ?? 'Pick a goal', style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink))),
          const Text('Change', style: TextStyle(fontSize: 13, color: Tk.muted)),
        ]),
      ),
      if (p.goal == 'looking' && !(context.read<AppState>().settings.playerCard ?? p.positions.isNotEmpty)) ...[
        if (p.region != null || (p.town?.isNotEmpty ?? false))
          Panel(
            flat: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              if (p.town?.isNotEmpty ?? false) detail('Town or city', p.town!, last: p.region == null),
              if (p.region != null) detail('Region', p.region!, last: true),
            ]),
          ),
        BCta('Edit profile', ghost: true, onTap: () => _go(const EditProfileScreen())),
        WhereYouPlay(places: places),
      ] else ...[
      const BLab('Player details', list: true),
      Panel(
        flat: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [for (final (i, (k, v)) in rows.indexed) detail(k, v, last: i == rows.length - 1)]),
      ),
      ],
    ];
  }
}

/// Age group from age, the same bands as the server (pep/scoring/norms.py
/// age_band + skill_areas.AGE_LABEL): U13, U15, U17, U20, Adult.
String ageGroupFor(int age) => age < 13 ? 'U13' : age < 15 ? 'U15' : age < 17 ? 'U17' : age < 20 ? 'U20' : 'Adult';

/// The see-through round button on Me (canvas: "Share").
class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.label, required this.onTap});

  final String icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 44,
            constraints: const BoxConstraints(minWidth: 44),
            padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              TIcon(icon, size: 16, color: Tk.ink),
              if (label != null) ...[const SizedBox(width: 7), Text(label!, style: TType.rowTitle.copyWith(fontSize: 14, color: Tk.ink))],
            ]),
          ),
        ),
      );
}

/// Your photo in a main-colour ring, or your initials when there's none.
String _posName(String? code) => switch (code) {
      null => 'Not set',
      'GK' => 'Goalkeeper',
      'CB' => 'Centre back',
      'RB' => 'Right back',
      'LB' => 'Left back',
      'RWB' => 'Right wing back',
      'LWB' => 'Left wing back',
      'CDM' || 'DM' => 'Defensive midfield',
      'CM' => 'Central midfield',
      'CAM' || 'AM' => 'Attacking midfield',
      'RM' => 'Right midfield',
      'LM' => 'Left midfield',
      'RW' => 'Right winger',
      'LW' => 'Left winger',
      'CF' => 'Centre forward',
      'ST' => 'Striker',
      _ => code,
    };

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.initials, required this.size, required this.ring});

  final String? url;
  final String initials;
  final double size;
  final Color ring;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        // A photo fills the circle with no coloured ring around it; the ring
        // only frames initials.
        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF1A1A1A), border: url == null ? Border.all(color: ring, width: 2.5) : null),
        clipBehavior: Clip.antiAlias,
        child: url == null
            ? Text(initials, style: TextStyle(fontFamily: TType.display, fontSize: size * .36, fontWeight: FontWeight.w600, color: Tk.ink))
            : Image.network(url!, width: size, height: size, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Text(initials, style: TextStyle(fontFamily: TType.display, fontSize: size * .36, fontWeight: FontWeight.w600, color: Tk.ink))),
      );
}

/// Change your positions in a sheet over the page you're on (round 10:
/// from Me › Skills you stay where you were). Saves as you tap; Save closes.
Future<void> editPositions(BuildContext context) async {
  final s = context.read<AppState>();
  var positions = [...?s.me?.profile.positions];
  await showEditSheet<void>(
    context,
    child: StatefulBuilder(
      builder: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const IconTile(icon: 'target', color: Tk.blue, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text('Your positions', style: TType.cardTitle.copyWith(fontSize: 20, color: Tk.ink))),
        ]),
        const SizedBox(height: 16),
        PitchPicker(
          positions: positions,
          onChanged: (v) {
            setS(() => positions = v);
            if (v.isNotEmpty) s.saveProfile({'positions': v}).ignore();
          },
        ),
        const SizedBox(height: 18),
        BCta('Save', onTap: () => Navigator.of(ctx).pop()),
      ]),
    ),
  );
}

/// Edit profile (Stage 7f, round 9: option B, "one calm list"). Your photo
/// and name in the middle, then short groups of rows (You, Football, Your
/// goal, Locked), each with a colour icon. Tap a row and a small sheet opens
/// to change just that thing; it saves as you type, and Save closes it.
///
/// Date of birth is LOCKED once set: it decides the under-18 rules, so it
/// can't be changed by hand (the server refuses a new one too; routes.py,
/// BIRTH_DATE_LOCKED). An account with no date yet can set it once.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.tab = 'you'});

  /// Where you came from: 'football' opens Positions, 'where' opens Your goal.
  final String tab;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final Map<String, dynamic> _pending = {};
  Timer? _timer;
  late Profile p;
  late List<String> positions;
  String? sex, foot, region, level, goal;
  int? weakFoot;
  double? height;
  DateTime? birth;
  bool _photoBusy = false;

  static const _levels = {'fun': 'Just for fun', 'amateur': 'Amateur league', 'school': 'School team', 'club': 'Local club', 'academy': 'Academy', 'pro': 'Semi-pro or pro'};
  static final _goals = {for (final g in goalConfigs.values) g.id: g.label};
  static const _sexes = {'male': "Boys' or men's", 'female': "Girls' or women's"};

  @override
  void initState() {
    super.initState();
    p = context.read<AppState>().me!.profile;
    positions = [...p.positions];
    sex = p.sex;
    foot = p.foot;
    region = p.region;
    level = p.level;
    goal = p.goal;
    weakFoot = p.weakFoot;
    height = p.heightM;
    birth = p.birthDate;
    // Opened from "add your position" or "choose a goal": go straight there.
    if (widget.tab != 'you') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.tab == 'football' ? _positions() : _goal();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_pending.isNotEmpty) _flush();
    super.dispose();
  }

  /// What you've typed this visit, so a sheet opened again shows it.
  final Map<String, Object?> _typed = {};
  String? _t(String key, String? saved) => _typed.containsKey(key) ? _typed[key]?.toString() : saved;

  void _set(String key, Object? value, {bool now = false}) {
    _typed[key] = value;
    _pending[key] = value;
    _timer?.cancel();
    if (mounted) setState(() {});
    _timer = Timer(Duration(milliseconds: now ? 0 : 700), _flush);
  }

  Future<void> _flush() async {
    _timer?.cancel();
    if (_pending.isEmpty) return;
    final changes = {..._pending};
    _pending.clear();
    final s = context.read<AppState>();
    try {
      await s.saveProfile(changes);
    } catch (e) {
      if (mounted) showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  /// One small sheet per row: the fields, then Save (it saves as you type;
  /// Save just makes sure and closes).
  Future<void> _sheet(String title, String icon, Color colour, Widget Function(StateSetter setS) body, {String? sub}) async {
    await showEditSheet<void>(
      context,
      child: StatefulBuilder(
        builder: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            IconTile(icon: icon, color: colour, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: TType.cardTitle.copyWith(fontSize: 20, color: Tk.ink))),
          ]),
          if (sub != null) ...[const SizedBox(height: 8), Text(sub, style: bNote)],
          const SizedBox(height: 16),
          body(setS),
          const SizedBox(height: 18),
          BCta('Save', onTap: () async {
            await _flush();
            if (ctx.mounted) Navigator.of(ctx).pop();
          }),
        ]),
      ),
    );
    if (mounted) setState(() {});
  }

  void _positions() => _sheet('Your positions', 'target', Tk.blue, (setS) => PitchPicker(positions: positions, onChanged: (v) {
        setS(() => positions = v);
        if (v.isNotEmpty) _set('positions', v, now: true);
      }));

  void _goal() => _sheet('Your goal', 'flag', Tk.gold, (setS) => DropdownField<String>(
        label: 'Your goal',
        // The offered goals, plus your own if it isn't offered any more.
        options: {'': 'Pick a goal', for (final id in Goals.forPicker(context.read<AppState>())) id: _goals[id] ?? id},
        value: goal ?? '',
        onChanged: (v) async {
          if (v.isEmpty || v == goal) return;
          // A new goal means a new Home: Pep asks first (widgets/goal_switch.dart).
          if (await changeGoal(context, v) && mounted) setState(() => goal = v);
        },
      ));

  Future<void> _photo() async {
    final s = context.read<AppState>();
    final has = s.me?.profile.photoUrl != null;
    Future<void> pick() async {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 800, imageQuality: 85);
      if (file == null || !mounted) return;
      setState(() => _photoBusy = true);
      try {
        await s.api.setPhoto(file);
        await s.refresh();
        if (mounted) showToast(context, 'Photo saved', aboveTabs: false);
      } catch (e) {
        if (mounted) showToast(context, "Couldn't save the photo", detail: '$e', ok: false, aboveTabs: false);
      } finally {
        if (mounted) setState(() => _photoBusy = false);
      }
    }

    if (!has) return pick();
    await showEditSheet<void>(
      context,
      title: 'Your photo',
      sub: 'Face and shoulders, no team badges. Only you see it.',
      child: Column(children: [
        BRow(icon: 'camera', title: 'Change photo', chevron: true, onTap: () {
          Navigator.of(context).pop();
          pick();
        }),
        BRow(icon: 'trash', iconColor: Tk.red, title: 'Remove photo', divider: false, onTap: () async {
          Navigator.of(context).pop();
          try {
            await s.api.clearPhoto();
            await s.refresh();
          } catch (e) {
            if (mounted) showToast(context, "Couldn't remove it", detail: '$e', ok: false, aboveTabs: false);
          }
        }),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final meta = s.meta;
    final a = context.accent;
    final me = s.me?.profile ?? p;
    final name = _t('displayName', me.displayName) ?? '';
    final shirt = _t('shirtName', me.shirtName);
    final number = _t('shirtNumber', me.shirtNumber?.toString());
    final initials = (shirt ?? name).split(RegExp(r'[ .]+')).where((x) => x.isNotEmpty).take(2).map((x) => x[0]).join().toUpperCase();
    final town = _t('town', me.town);
    final club = _t('club', me.club);
    final bio = _t('bio', me.bio);
    final style = _t('style', me.style);
    final under18 = (me.age ?? 99) < 18;
    String posLine() => positions.isEmpty
        ? 'Not set'
        : [PitchPicker.nameOf(positions.first), if (positions.length > 1) 'also ${positions.skip(1).join(', ')}'].join(', ');
    String feetLine() => switch (foot) {
          null => 'Not set',
          'both' => 'Both feet',
          final f => '${f == 'left' ? 'Left' : 'Right'} foot${weakFoot == null ? '' : ' · weaker foot $weakFoot'}',
        };
    final where = [if (town != null && town.isNotEmpty) town, if (region != null) region!, if (club != null && club.isNotEmpty) club].join(' · ');

    // Round 10: our list format (no panels): a small grey label, then rows.
    Widget group(String title, List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BLab(title, list: true),
          const SizedBox(height: 4),
          BGroup(rows),
        ]);

    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
          Row(children: [BRoundButton(icon: 'back', label: 'Back', onTap: () => Navigator.of(context).maybePop())]),
          const SizedBox(height: 4),
          // Your photo and name, in the middle.
          Center(
            child: Semantics(
              button: true,
              label: me.photoUrl == null ? 'Add a photo' : 'Change or remove your photo',
              excludeSemantics: true,
              child: Pressable(
                onTap: _photoBusy ? null : _photo,
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(clipBehavior: Clip.none, children: [
                    _Avatar(url: me.photoUrl, initials: initials.isEmpty ? '?' : initials, size: 96, ring: a.main),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: SizedBox(width: 38, height: 38, child: Glass(strong: true, child: Center(child: _photoBusy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const TIcon('camera', size: 16, color: Tk.ink)))),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(name.isEmpty ? 'Your name' : name, textAlign: TextAlign.center, style: TType.cardTitle.copyWith(fontSize: 24, color: Tk.ink)),
          const SizedBox(height: 2),
          Text(
            [if (positions.isNotEmpty) PitchPicker.nameOf(positions.first), if (level != null) _levels[level] ?? ''].where((x) => x.isNotEmpty).join(' · '),
            textAlign: TextAlign.center,
            style: bNote,
          ),
          group('You', [
            _EditRow(icon: 'you', colour: a.main, label: 'Name', value: name.isEmpty ? 'Add your name' : name, onTap: () => _sheet('Your name', 'you', a.main, (_) => TextFormField(
                  initialValue: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (v) => _set('displayName', v.trim()),
                ))),
            _EditRow(
              icon: 'portfolio',
              colour: Tk.green,
              label: 'On your shirt',
              value: shirt == null || shirt.isEmpty ? 'Add it' : '$shirt${number == null ? '' : ' · $number'}',
              onTap: () => _sheet('On your shirt', 'portfolio', Tk.green, sub: 'This is what shows on your card.', (_) => Row(children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        initialValue: shirt,
                        maxLength: 20,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(counterText: '', labelText: 'Name', hintText: 'K. ASANTE'),
                        onChanged: (v) => _set('shirtName', v.trim()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        initialValue: number,
                        keyboardType: TextInputType.number,
                        maxLength: 2,
                        decoration: const InputDecoration(counterText: '', labelText: 'No.'),
                        onChanged: (v) {
                          final n = int.tryParse(v);
                          if (n != null && n >= 1 && n <= 99) _set('shirtNumber', n);
                        },
                      ),
                    ),
                  ])),
            ),
            _EditRow(
              icon: 'pin',
              colour: Tk.pep,
              label: 'Where you play',
              value: where.isEmpty ? 'Add your region' : where,
              onTap: () => _sheet('Where you play', 'pin', Tk.pep, sub: 'Others only see your region. Your town stays private.', (setS) => Column(children: [
                    RegionPicker(regions: meta?.regions ?? const [], value: region, onChanged: (v) {
                      setS(() => region = v);
                      if (v != null) _set('region', v, now: true);
                    }),
                    const SizedBox(height: 12),
                    TextFormField(initialValue: town, decoration: const InputDecoration(labelText: 'Town (private)'), onChanged: (v) => _set('town', v.trim())),
                    const SizedBox(height: 12),
                    TextFormField(initialValue: club, decoration: const InputDecoration(labelText: 'Club, academy or school'), onChanged: (v) => _set('club', v.trim())),
                  ])),
            ),
            _EditRow(
              icon: 'users',
              colour: Tk.blue,
              label: 'You play in',
              value: _sexes[sex] ?? 'Not set',
              onTap: () => _sheet('You play in', 'users', Tk.blue, (setS) => SingleChips<String>(
                    options: _sexes,
                    value: sex ?? '',
                    scroll: false,
                    onChanged: (v) {
                      setS(() => sex = v);
                      _set('sex', v, now: true);
                    },
                  )),
            ),
            _EditRow(
              icon: 'doc',
              colour: Tk.orange,
              label: 'About your game',
              value: bio == null || bio.isEmpty ? 'Optional: a few words' : bio,
              last: true,
              onTap: () => _sheet(
                'About your game',
                'doc',
                Tk.orange,
                sub: under18
                    ? "Stays in the app: it isn't on your shared card while you're under 18. Don't add your phone, school or address."
                    : "Shows on your card when you share it. Don't add your phone, school or address.",
                (_) => TextFormField(
                  initialValue: bio,
                  maxLength: 400,
                  maxLines: 4,
                  minLines: 3,
                  decoration: const InputDecoration(hintText: 'How you play, where you play, what you are working on'),
                  onChanged: (v) => _set('bio', v.trim()),
                ),
              ),
            ),
          ]),
          group('Football', [
            _EditRow(icon: 'target', colour: Tk.blue, label: 'Positions', value: posLine(), onTap: _positions),
            _EditRow(
              icon: 'ball',
              colour: Tk.gold,
              label: 'Feet',
              value: feetLine(),
              onTap: () => _sheet('Your feet', 'ball', Tk.gold, (setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FieldLabel('Stronger foot'),
                    SingleChips<String>(
                      options: const {'left': 'Left', 'right': 'Right', 'both': 'Both'},
                      value: foot ?? '',
                      scroll: false,
                      onChanged: (v) {
                        setS(() {
                          foot = v;
                          if (v == 'both') weakFoot = 5;
                        });
                        _set('foot', v, now: true);
                      },
                    ),
                    const SizedBox(height: 16),
                    // Two-footed: both feet are your best, so the weaker foot is 5.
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
                            setS(() => weakFoot = v);
                            _set('weakFoot', v, now: true);
                          },
                        ),
                      ),
                    ),
                  ])),
            ),
            _EditRow(
              icon: 'up',
              colour: Tk.orange,
              label: 'Height',
              value: height == null ? 'Not set' : '${(height! * 100).round()} cm',
              onTap: () => _sheet('Your height', 'up', Tk.orange, (setS) => HeightField(value: height, onChanged: (v) {
                    setS(() => height = v);
                    _set('heightM', v);
                  })),
            ),
            _EditRow(
              icon: 'spot',
              colour: Tk.pep,
              label: 'Your style',
              value: style == null || style.isEmpty ? 'Optional, like Playmaker' : style,
              onTap: () => _sheet('Your style', 'spot', Tk.pep, (_) => TextFormField(
                    initialValue: style,
                    maxLength: 40,
                    autofocus: true,
                    decoration: const InputDecoration(counterText: '', hintText: 'Playmaker'),
                    onChanged: (v) => _set('style', v.trim()),
                  )),
            ),
            _EditRow(
              icon: 'streak',
              colour: Tk.green,
              label: 'Your level now',
              value: _levels[level] ?? 'Not set',
              last: true,
              onTap: () => _sheet('Your level now', 'streak', Tk.green, (setS) => SingleChips<String>(
                    options: _levels,
                    value: level ?? '',
                    scroll: false,
                    onChanged: (v) {
                      setS(() => level = v);
                      _set('level', v, now: true);
                    },
                  )),
            ),
          ]),
          group('Your goal', [
            _EditRow(icon: 'flag', colour: Tk.gold, label: 'Goal', value: _goals[goal] ?? 'Pick a goal', last: true, onTap: _goal),
          ]),
          group('Locked', [
            if (birth != null)
              _EditRow(icon: 'lock', colour: Tk.grey, label: 'Date of birth', value: DateFormat('d MMMM y').format(birth!), locked: true, last: true)
            else
              // No date yet (an older account): it can be set once.
              _EditRow(
                icon: 'calendar',
                colour: Tk.blue,
                label: 'Date of birth',
                value: 'Add it once',
                last: true,
                onTap: () => _sheet('Your date of birth', 'calendar', Tk.blue, sub: "You can only set this once, so check it's right.", (setS) => BirthDateField(value: birth, onChanged: (d) {
                      setS(() => birth = d);
                      _set('birthDate', DateFormat('yyyy-MM-dd').format(d), now: true);
                    })),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: Text(
              birth != null ? "Set when you joined, to keep under-18s safe. If it's wrong, ask us to fix it." : 'It decides which safety rules apply to you, so it can only be set once.',
              style: bNote,
            ),
          ),
          const SizedBox(height: 16),
          const InfoNote('Others only ever see your shirt name, position, age group and region. Your full name, date of birth and town stay private.'),
        ]),
      ),
    );
  }
}

/// One row on Edit profile: a colour icon, a small label, the value, and a
/// chevron (or a lock when it can't be changed).
class _EditRow extends StatelessWidget {
  const _EditRow({required this.icon, required this.colour, required this.label, required this.value, this.onTap, this.locked = false, this.last = false});

  final String icon;
  final Color colour;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool locked;
  final bool last;

  // Round 10: the same row as every list (Settings, Pep): colour icon,
  // what it is, what you've set under it, and a chevron or a lock.
  @override
  Widget build(BuildContext context) => BRow(
        icon: icon,
        iconColor: colour,
        title: label,
        sub: value,
        divider: !last,
        chevron: !locked && onTap != null,
        trailing: locked ? const TIcon('lock', size: 15, color: Tk.faint) : null,
        onTap: onTap,
      );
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
      const Text('The colour that marks you: your buttons, tabs and progress. Your card has its own colour in Customise.',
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
