import 'dart:async';

import 'package:sdui_core/sdui_core.dart';
import 'package:test/test.dart';

SduiSession session(String source) => SduiSession(SduiProgram.compile(source));

void tap(SduiNode node) => (node.properties['onTap'] as void Function())();

void main() {
  test('expressions short circuit and only run registered functions', () {
    final view = session(r"""
      widget Test {
        final price = data.items[0].price.round()
        final user = data['user']
        Text('${user?.name ?? "Guest"} ${money(max(0, price))}')
        Text(data.items.isNotEmpty ? 'full' : 'empty')
        Text('ready' ?? unknown())
      }
    """);

    final nodes = view.render(
      data: {
        'items': [
          {'price': 3.8},
        ],
      },
      functions: {'money': (args) => '€${args.single}'},
    );

    expect(nodes.map((n) => n.properties['0']), ['Guest €4', 'full', 'ready']);
  });

  test('widget arguments capture caller state and keys retain local state', () {
    final view = session(r"""
      component Panel(Widget heading, Widgets children, double gap = 12) {
        state int count = 0

        Column(spacing: gap) {
          heading
          Button('${count}') { count++ }
          children
        }
      }

      widget Test {
        for (final item in items) {
          Panel(key: item, heading: Text(item)) {
            Text('Body ${item}')
          }
        }
      }
    """);

    List<SduiNode> render(List<String> items) =>
        view.render(data: {'items': items});

    final initial = render(['one', 'two']);
    tap(initial.first.children[1]);
    final reversed = render(['two', 'one']);

    expect(reversed.last.properties['spacing'], 12.0);
    expect(reversed.last.children.map((n) => n.properties['0']), [
      'one',
      '1',
      'Body one',
    ]);
    expect(reversed.first.children[1].properties['0'], '0');
    render(['two']);
    expect(render(['one']).single.children[1].properties['0'], '0');
  });

  test('nested widget arguments retain caller bindings through forwarding', () {
    final view = session(r"""
      component Wrapper(Widget content) {
        Box { content }
      }

      component Header(Widget title, Widget? leading = null) {
        Row {
          leading
          title
        }
      }

      widget Test {
        state int count = 0

        Wrapper(
          Header(
            title: Row(spacing: 8) {
              Text('Count: ${count}')
              Button('Add') { count++ }
            },
            leading: count == 0 ? null : Icon(.star),
          ),
        )
      }
    """);

    final before = view.render().single.children.single;
    expect(before.children.single.name, 'Row');
    tap(before.children.single.children.last);

    final after = view.render().single.children.single;
    expect(after.children.first.name, 'Icon');
    expect(after.children.last.children.first.properties['0'], 'Count: 1');
  });

  test('single widget arguments reject multiple roots and obsolete syntax', () {
    final view = session("""
      component Pair() { Text('A') Text('B') }
      component Header(Widget title) { title }
      widget Test { Header(Pair()) }
    """);

    expect(view.render, throwsFormatException);
    expect(
      () => SduiProgram.compile(
        "widget Test { Header(title: slot { Text('A') }) }",
      ),
      throwsFormatException,
    );
  });

  test('widget arguments respect the parser nesting limit', () {
    final nested = "${'Wrapper(' * 100}Text('A')${')' * 100}";

    expect(
      () => SduiProgram.compile('widget Test { $nested }'),
      throwsFormatException,
    );
  });

  test('async actions sequence, recover and always clean up', () async {
    final view = session(r"""
      widget Save {
        state bool busy = false
        state String message = ''
        Button('Save', loading: busy) {
          busy = true
          try {
            message = await save()
            if (message.isNotEmpty) { log(message) }
          } catch (error) {
            message = error
          } finally {
            busy = false
          }
        }
        Text(message)
      }
    """);
    final calls = <List<Object?>>[];
    var pending = Completer<String>();

    List<SduiNode> render() => view.render(
      actions: {'log': calls.add},
      asyncActions: {'save': (_) => pending.future},
    );

    tap(render().first);
    expect(render().first.properties['loading'], isTrue);
    pending.complete('done');
    await Future<void>.delayed(Duration.zero);
    expect(calls.single, ['done']);
    expect(render().first.properties['loading'], isFalse);

    pending = Completer<String>();
    tap(render().first);
    pending.completeError('offline');
    await Future<void>.delayed(Duration.zero);
    expect(render().last.properties['0'], 'offline');
    expect(render().first.properties['loading'], isFalse);
    expect(calls, hasLength(1));
  });

  test(
    'unmounted components drop late completions and run hooks once',
    () async {
      final view = session("""
      component Child() {
        state String value = ''
        onMount { log('mounted') }
        onDispose { log('removed') }
        Button('Load') { value = await load() log(value) }
      }

      widget Test {
        if (show) { Child() }
      }
    """);
      final pending = Completer<String>();
      final log = <List<Object?>>[];

      List<SduiNode> render(bool show) => view.render(
        data: {'show': show},
        actions: {'log': log.add},
        asyncActions: {'load': (_) => pending.future},
      );

      tap(render(true).single);
      render(true);
      render(false);
      pending.complete('late');
      await Future<void>.delayed(Duration.zero);
      expect(log, [
        ['mounted'],
        ['removed'],
      ]);
    },
  );

  test('bindings require mutable variables', () {
    expect(
      session("widget Test { final text = '' Input.bind(text) }").render,
      throwsFormatException,
    );
  });
}
