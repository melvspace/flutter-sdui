import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_sdui/flutter_sdui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdui_sandbox/custom_widgets.dart';

Widget preview(String source, {bool registered = true}) => MaterialApp(
  home: Scaffold(
    body: SduiView(
      program: SduiProgram.compile(source),
      widgets: registered ? customWidgets : const {},
    ),
  ),
);

void main() {
  testWidgets('a custom widget can update local widget state', (tester) async {
    final source = File('assets/lessons.sdui').readAsStringSync();
    await tester.pumpWidget(preview(source));
    expect(find.text('Choose a lesson'), findsOneWidget);
    expect(find.text('12 min'), findsOneWidget);

    await tester.tap(find.text('Composition'));
    await tester.pumpAndSettle();
    expect(find.text('Composition'), findsNWidgets(2));

    await tester.pumpWidget(preview(source, registered: false));
    expect(find.textContaining('Unknown widget "Lesson"'), findsOneWidget);
  });

  testWidgets('invalid properties do not reach the custom builder', (
    tester,
  ) async {
    for (final (source, error) in [
      ("Lesson('Intro')", 'Missing Lesson.minutes'),
      ("Lesson('Intro', minutes: true)", 'expects integer'),
      ("Lesson('Intro', minutes: 3, typo: 5)", 'Unknown Lesson argument'),
      ("Lesson('Intro', minutes: 3) { Text('x') }", 'cannot have children'),
      ("Lesson('Intro', title: 'X', minutes: 3)", 'Duplicate Lesson'),
    ]) {
      await tester.pumpWidget(preview('widget Bad { $source }'));
      expect(find.textContaining(error), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
    }
  });
}
