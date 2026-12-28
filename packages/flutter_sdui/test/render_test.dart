import 'package:flutter/material.dart';
import 'package:flutter_sdui/flutter_sdui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

Widget preview(
  String source, {
  Map<String, SduiWidget> widgets = const {},
  Map<String, SduiAction> actions = const {},
}) => MaterialApp(
  home: Scaffold(
    body: SduiView(
      program: SduiProgram.compile(source),
      widgets: widgets,
      actions: actions,
      icons: const {'send': Icons.send},
      colors: const {'brand': Colors.blue},
      app: const {'version': '2.0'},
    ),
  ),
);

void main() {
  testWidgets('bind works in both directions and reports callback values', (
    tester,
  ) async {
    await tester.pumpWidget(
      preview(r"""
      widget Test {
        state String name = ''
        state bool enabled = false
        state bool selected = false

        Column {
          Input.bind(name, placeholder: 'Type')
          Switch.bind(enabled)
          Checkbox(value: selected, onChanged: (value) => selected = value)
          Text('Hello ${name}')
          Button('Reset', enabled: enabled && selected) {
            name = ''
            enabled = false
            selected = false
          }
        }
      }
    """),
    );

    await tester.enterText(find.byType(TextField), 'Ada');
    await tester.pump();
    expect(find.text('Hello Ada'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await tester.tap(find.byType(Switch));
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
  });

  testWidgets('styles, layout, host tokens and environment', (tester) async {
    await tester.pumpWidget(
      preview(r"""
      widget Test {
        SafeArea {
          Box(
            width: media.width > 500 ? 340 : 280,
            minHeight: 100,
            padding: [12, 16],
            radius: [4, 8, 12, 16],
            gradient: Gradient(colors: ['#FFFFFF', '#F3F4F6']),
            border: Border(color: .outline, width: 1),
            shadow: Shadow(blur: 4),
          ) {
            Row(main: .spaceBetween) {
              Text('v${app.version}', size: 22, weight: .bold, color: .brand)
              Icon(.send)
            }
          }
        }
      }
    """),
    );

    final text = tester.widget<Text>(find.text('v2.0'));
    expect(text.style?.fontWeight, FontWeight.bold);
    expect(text.style?.fontSize, 22);
    expect(text.style?.color, Colors.blue);
    expect(find.byIcon(Icons.send), findsOneWidget);
    expect(find.byType(DecoratedBox), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'custom properties, nested values, binding and widget arguments',
    (tester) async {
      final widgets = {
        'Choose': SduiWidget(
          required: {
            'value': SduiType.boolean,
            'onChanged': SduiType.changed,
            'caption': SduiType.widget,
            'item': SduiType.object({'title': SduiType.string}),
          },
          optional: {
            'mode': SduiType.oneOf({'small', 'big'}),
          },
          defaults: const {'mode': 'small'},
          builder: (_, props, _) => ListTile(
            title: Text(
              "${props.string('mode')} ${props.object('item')['title']}",
            ),
            subtitle: props.widget('caption'),
            onTap: () => props.changed('onChanged')!(!props.boolean('value')),
          ),
        ),
      };

      await tester.pumpWidget(
        preview(r"""
        widget Test {
          state bool selected = false
          Choose.bind(
            selected,
            item: {title: 'Plan'},
            caption: Text('Selected: ${selected}'),
          )
        }
      """, widgets: widgets),
      );
      await tester.tap(find.text('small Plan'));
      await tester.pump();
      expect(find.text('Selected: true'), findsOneWidget);

      await tester.pumpWidget(
        preview("widget Test { Choose(mode: .unknown) }", widgets: widgets),
      );
      expect(find.textContaining('expects small or big'), findsOneWidget);
    },
  );

  testWidgets('unlisted network image hosts are rejected before fetching', (
    tester,
  ) async {
    await tester.pumpWidget(
      preview("widget Test { Image('https://example.org/a.png') }"),
    );

    expect(find.textContaining('Image host is not enabled'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('mount, visibility, timers and disposal', (tester) async {
    final detector = VisibilityDetectorController.instance;
    final interval = detector.updateInterval;
    detector.updateInterval = Duration.zero;
    addTearDown(() => detector.updateInterval = interval);
    final events = <Object?>[];
    await tester.pumpWidget(
      preview(
        """
        widget Test {
          onMount { log('mount') }
          onDispose { log('dispose') }

          Column {
            Text('Hello', onVisible: () => log('visible'))
            Timer(milliseconds: 100, repeat: true, onTick: () => log('tick'))
          }
        }
      """,
        actions: {'log': (args) => events.add(args.single)},
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(events, containsAll(['mount', 'visible', 'tick']));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
    expect(events.last, 'dispose');
    expect(events.where((e) => e == 'tick'), hasLength(1));
  });
}
