import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show Color;
import 'package:tracka/api/models.dart';
import 'package:tracka/state/relevance.dart';
import 'package:tracka/widgets/skill_areas_view.dart' show SkillScreen;

WeekDay _day(DateTime d, List<(String kind, String status, String? mode)> items) => WeekDay.fromJson({
      'date': '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      'weekday': 'Mon',
      'isToday': false,
      'matchDay': false,
      'items': [
        for (final (i, (k, st, m)) in items.indexed) {'id': '$i', 'kind': k, 'title': k, 'status': st, if (m != null) 'mode': m},
      ],
    });

void main() {
  final today = DateTime(2026, 12, 18, 9);

  test("today's facts: only planned items count, and a match tomorrow is 'soon'", () {
    final days = [
      _day(DateTime(2026, 12, 18), [('match', 'planned', null), ('pep', 'planned', 'light')]),
      _day(DateTime(2026, 12, 19), [('match', 'planned', null)]),
    ];
    final f = todayFacts(days, today);
    expect(f.match, isTrue);
    expect(f.session, isTrue);
    expect(f.team, isFalse);
    expect(f.soon, isTrue);

    // Once it's done, it stops being today's priority.
    final done = todayFacts([
      _day(DateTime(2026, 12, 18), [('match', 'done', null), ('pep', 'planned', 'rest')]),
    ], today);
    expect(done.match, isFalse);
    expect(done.session, isFalse, reason: 'a rest day is not a session');
  });

  test('the skill glow eases out with no hard stops and no see-through steps', () {
    const c = Color(0xFF8B5CFF);
    final g = SkillScreen.glowGradient(c, 3);
    expect(g.colors.length, greaterThanOrEqualTo(8));
    for (final x in g.colors) {
      expect((x.a * 255).round(), 255, reason: 'every step is opaque');
    }
    // Each step is closer to the card than the one before (a smooth fade).
    double dist(Color x) => (x.r - g.colors.last.r).abs() + (x.g - g.colors.last.g).abs() + (x.b - g.colors.last.b).abs();
    for (var i = 1; i < g.colors.length; i++) {
      expect(dist(g.colors[i]), lessThanOrEqualTo(dist(g.colors[i - 1]) + 1e-9));
    }
  });
}
