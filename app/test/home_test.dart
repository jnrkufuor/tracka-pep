import 'package:flutter_test/flutter_test.dart';
import 'package:tracka/api/models.dart';
import 'package:tracka/screens/home_screen.dart';

void main() {
  test('your road is always first; the rest follows your choice or Pep\'s', () {
    expect(homeCardsFor(AppSettings(), 'academy').take(3), ['road', 'start', 'week']);
    expect(homeCardsFor(AppSettings(), 'fun'), contains('pitchside'));
    // Your order stays; unknown cards drop out; old names map to new ones.
    expect(homeCardsFor(AppSettings(homeCards: ['clips', 'road', 'nope', 'streak']), null), ['clips', 'road', 'progress']);
  });

  test('progress reads tests, streak and readiness', () {
    final p = ProgressState.fromJson({
      'tests': [
        {'label': '30 m sprint', 'unit': 's', 'first': 4.9, 'latest': 4.6, 'change': 0.3, 'better': true, 'weeks': 4, 'line': 'About 2 metres ahead.'},
      ],
      'streak': {'weeks': 6, 'best': 9, 'thisWeek': {'done': 2, 'planned': 3}},
      'readiness': {'done': 3, 'total': 5, 'next': 'A full-match video', 'steps': [{'name': 'Baseline tests', 'done': true}]},
    });
    expect(p.tests.single.better, isTrue);
    expect(p.streakWeeks, 6);
    expect(p.readyNext, 'A full-match video');
  });
}
