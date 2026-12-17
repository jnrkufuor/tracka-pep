import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracka/api/models.dart';
import 'package:tracka/screens/card_screens.dart' show CardLook;

void main() {
  test('the card colour: warm by default, "app" follows the main colour', () {
    expect(AppSettings().cardColour, 'warm');
    expect(AppSettings.fromJson({'cardColour': 'app', 'mainColour': 'pink'}).cardLook, 'pink');
    expect(AppSettings.fromJson({'cardColour': 'ice', 'mainColour': 'pink'}).cardLook, 'ice');
  });

  test('each card look keeps a dark base so white words stay readable', () {
    expect(CardLook.of('warm'), CardLook.warm);
    expect(CardLook.of('gold'), CardLook.warm); // unknown names fall back
    for (final name in CardLook.names) {
      final c = CardLook.of(name);
      expect(c, hasLength(5));
      expect(c.first.computeLuminance(), lessThan(.05), reason: name);
      for (final blob in c.skip(1)) {
        expect(blob.computeLuminance(), lessThan(.35), reason: name);
      }
    }
    expect(CardLook.label('warm'), 'Warm');
    expect(CardLook.label('blue'), 'Electric blue');
  });
}
