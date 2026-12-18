import 'touchline.g.dart';

/// TOUCHLINE: Tracka's icon system (docs/DESIGN.md › Touchline, handbook
/// ch. 9, workbook 77).
///
/// Every icon in the app is drawn by [TIcon], and [TIcon] asks this class
/// what to draw. That one door is the point: a SINGLE SOURCE OF TRUTH, so
/// a new screen can't bring in a stray icon style, and changing an icon
/// changes it everywhere at once.
///
/// Each Touchline icon comes in two weights on the same 24 px grid:
/// - outline (1.75 px lines): controls, inactive tabs, anything you act on;
/// - solid: the open tab, feature cards and coloured icon circles, and a
///   social action once it's on (respected, saved).
/// Both carry the same small 45-degree cut, Touchline's signature, taken
/// from the breaks in pitch markings.
///
/// Pep is not an icon: his eye is his character, so "pep" stays his own.
///
/// To add an icon: draw it in scripts/build_touchline.py (same grid, weight
/// and cut), run the script, then give it a name here if older code uses a
/// different word for it. Never add a Material or Cupertino icon instead.
class Touchline {
  Touchline._();

  /// The names screens use for things, mapped to the Touchline icon that
  /// draws them. Most screens predate Touchline, so their words stay and
  /// this table translates. A name that's already a Touchline name needs
  /// no entry.
  static const Map<String, String> names = {
    'accel': 'sprint',
    'back': 'back',
    'bell': 'notifications',
    'bookmark': 'save',
    'burst': 'for-you',
    'calendar': 'schedule',
    'chart': 'progress',
    'clip': 'feedback', // a video: the camera with play
    'pitch': 'pitchside',
    'portfolio': 'player-card',
    'clock': 'pending',
    'compare': 'balance',
    'cone': 'training',
    'cover': 'gallery',
    'crop': 'fullscreen',
    'doc': 'drills',
    'eye2': 'scanning',
    'flag': 'report',
    'globe': 'public',
    'heart': 'respect',
    'hurt': 'recovery',
    'lock': 'private',
    'longpass': 'passing',
    'mind': 'scanning',
    'pass': 'passing',
    'pace': 'speed',
    'mail': 'request',
    'nosignal': 'offline',
    'pencil': 'edit',
    'pin': 'games',
    'plus': 'add',
    'settings': 'filters', // the sliders: "Customise" on Home
    'gear': 'settings',
    'shield': 'safety',
    'signout': 'sign-out',
    'slowmo': 'duration',
    'spot': 'for-you',
    'star': 'personal-best',
    'tackle': 'team-training',
    'target': 'my-focus',
    'text': 'captions',
    'trash': 'delete',
    'trophy': 'challenges',
    'turn': 'refresh',
    'up': 'trends',
    'upload': 'upload-video',
    'users': 'team',
    'vision': 'scanning',
    'you': 'profile',
    'goal': 'goal-net', // a match (Kinds)
    'school': 'academy',
    'moon': 'rest-day',
  };

  /// Never Touchline: Pep's eye is his character.
  static const Set<String> own = {'pep'};

  /// The Touchline icon for [name], and whether to draw it solid. A name
  /// ending in "-on" (an open tab, a respected post) is the solid one.
  /// Null when [name] isn't drawn by Touchline (Pep).
  static (String, bool)? resolve(String name) {
    final on = name.endsWith('-on');
    final base = on ? name.substring(0, name.length - 3) : name;
    if (own.contains(base)) return null;
    final tl = names[base] ?? base;
    return touchlineOutline.containsKey(tl) ? (tl, on) : null;
  }

  static final Map<String, String> _cache = {};

  /// The SVG for one icon in one colour, built once and kept (rebuilding
  /// strings every frame costs time on low-end phones).
  static String svg(String name, {required bool solid, required String hex}) =>
      _cache.putIfAbsent('$name|$solid|$hex', () {
        final d = (solid ? touchlineSolid : touchlineOutline)[name]!;
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">'
            '<path fill="$hex" fill-rule="evenodd" d="$d"/></svg>';
      });

  /// Every Touchline icon name (the master sheet, tests).
  static Iterable<String> get all => touchlineOutline.keys;
}
