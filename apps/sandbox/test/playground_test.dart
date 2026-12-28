import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdui_sandbox/main.dart';

void main() {
  testWidgets('each story edits, resets and displays its own program', (
    tester,
  ) async {
    for (final name in ['counter', 'lessons', 'plans']) {
      final source = await rootBundle.loadString('assets/$name.sdui');
      await tester.pumpWidget(
        MaterialApp(home: Playground(source, key: ValueKey(name))),
      );

      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller!.text, source);

      await tester.enterText(field, "widget Test { Text('Changed') }");
      await tester.pump();
      expect(find.text('Changed'), findsOneWidget);

      await tester.tap(find.byTooltip('Reset program'));
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, source);
      expect(find.text('Changed'), findsNothing);

      await tester.enterText(field, 'widget Incomplete {');
      await tester.pump();
    }
  });
}
