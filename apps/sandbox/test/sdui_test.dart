import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_sdui/flutter_sdui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Widget app(SduiProgram program, {Map<String, SduiAction> actions = const {}}) =>
    MaterialApp(
      home: Scaffold(
        body: SduiView(program: program, actions: actions),
      ),
    );

void main() {
  final url = Uri.https('example.s3.amazonaws.com', '/plans.sdui');

  testWidgets('one static GET is enough for all plan interactions', (
    tester,
  ) async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      expect(request.url, url);
      expect(request.method, 'GET');

      return http.Response.bytes(
        File('assets/plans.sdui').readAsBytesSync(),
        200,
      );
    });
    final program = await SduiLoader.network(url, client: client);
    await tester.pumpWidget(app(program));
    expect(find.text('Save €36 a year'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(find.text('Selected: Monthly'), findsOneWidget);
    expect(find.text('Save €36 a year'), findsNothing);

    await tester.tap(find.text('Show benefits'));
    await tester.pumpAndSettle();
    expect(find.text('Offline lessons'), findsOneWidget);
    expect(requests, 1);
  });

  testWidgets('local file recomputes totals and resets on replacement', (
    tester,
  ) async {
    final source = File('assets/counter.sdui').readAsStringSync();
    final program = SduiProgram.compile(source);
    await tester.pumpWidget(app(program));

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Add'));
      await tester.pump();
    }

    expect(find.text('Total: €10'), findsOneWidget);
    await tester.pumpWidget(app(program));
    expect(find.text('Tickets: 2'), findsOneWidget);
    await tester.pumpWidget(app(SduiProgram.compile(source)));
    expect(find.text('Tickets: 0'), findsOneWidget);
  });

  testWidgets('actions execute only on interaction and only if registered', (
    tester,
  ) async {
    final calls = <List<Object?>>[];
    final program = SduiProgram.compile("""
      widget Test {
        Button('Send') { submit(1 + 2 * 3, true || missing) }
        Button('Other') { unknown() }
      }
    """);
    await tester.pumpWidget(app(program, actions: {'submit': calls.add}));
    expect(calls, isEmpty);
    await tester.tap(find.text('Send'));
    expect(calls.single, [7, true]);
    await tester.tap(find.text('Other'));
    await tester.pump();
    expect(find.textContaining('Unregistered action'), findsOneWidget);
  });

  test('rejects invalid and oversized downloads', () async {
    await expectLater(
      SduiLoader.network(Uri.parse('http://example.org')),
      throwsArgumentError,
    );

    for (final (code, text, error) in [
      (404, '', isA<http.ClientException>()),
      (200, 'x' * 262145, isA<FormatException>()),
    ]) {
      final client = MockClient(
        (_) async => http.Response.bytes(utf8.encode(text), code),
      );
      await expectLater(
        SduiLoader.network(url, client: client),
        throwsA(error),
      );
    }
  });

  test('rejects unsupported syntax and excessive nesting', () {
    for (final source in [
      'widget Broken {',
      'widget Broken { while (true) {} }',
      'widget Broken { Text(${"(" * 100}0${")" * 100}) }',
      'widget Broken { state x = 1 state x = 2 }',
    ]) {
      expect(() => SduiProgram.compile(source), throwsFormatException);
    }
  });

  testWidgets('limits recursive components', (tester) async {
    final program = SduiProgram.compile(
      'component A() { A() } widget Test { A() }',
    );
    await tester.pumpWidget(app(program));
    expect(find.textContaining('Too many nested components'), findsOneWidget);
  });
}
