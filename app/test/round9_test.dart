// Round 9 (Stage 7f): colour-circle icons, the skill page's numbers and
// colours, and capital letters on Pep's sentences.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracka/api/models.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/ds.dart';
import 'package:tracka/widgets/skill_areas_view.dart' show SkillScreen;

void main() {
  test('the big number and its words, words starting with a capital', () {
    expect(SkillScreen.bigAndLine('4.2 head checks a minute'), ('4.2', 'Head checks a minute'));
    expect(SkillScreen.bigAndLine('10 m in 1.92 s'), ('1.92 s', 'Time for 10 m'));
    expect(SkillScreen.bigAndLine('12 wall passes in 30 s'), ('12', 'Wall passes in 30 s'));
    expect(SkillScreen.bigAndLine('120 m a minute'), ('120 m', 'Metres a minute'));
    expect(SkillScreen.bigAndLine('Set for 60% of shots'), ('60%', 'Set for 60% of shots'));
  });

  test("the top level is the main colour; lower levels walk round the wheel", () {
    const lime = Color(0xFFE5FF00);
    final top = SkillScreen.levelColour(lime, 4);
    expect(HSLColor.fromColor(top).hue, closeTo(HSLColor.fromColor(lime).hue, 1));
    final low = SkillScreen.levelColour(lime, 0);
    expect(HSLColor.fromColor(low).hue, isNot(closeTo(HSLColor.fromColor(lime).hue, 20)));
  });

  test('icons on light circles are black, on dark ones white', () {
    expect(JobCircle.on(const Color(0xFFE5FF00)), Colors.black);
    expect(JobCircle.on(const Color(0xFF3D6FC2)), Colors.white);
    expect(JobCircle.on(Tk.grey), Colors.white); // neutral icons get a deep grey disc
  });

  test("Pep's measurement sentences start with a capital", () {
    final i = SkillItem.fromJson({'id': 'x', 'name': 'X', 'state': 'measured', 'average': 'set for 60% of shots'});
    expect(i.average, 'Set for 60% of shots');
    expect(capFirst('4.2 head checks a minute'), '4.2 head checks a minute');
  });
}
