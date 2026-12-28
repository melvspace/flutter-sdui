import 'package:sdui_core/sdui_core.dart';
import 'package:test/test.dart';

void main() {
  test('sessions share compiled code and isolate state', () {
    final program = SduiProgram.compile('''
      widget Count {
        state int count = 0
        Control(value: count, onTap: () => count++)
      }
    ''');
    final first = SduiSession(program);
    final second = SduiSession(program);
    final tap = first.render().single.properties['onTap'] as void Function();

    tap();
    expect(first.render().single.properties['value'], 1);
    expect(second.render().single.properties['value'], 0);

    first.dispose();
    tap();
    expect(first.render, throwsStateError);
  });

  test('large loops stop at the evaluation limit', () {
    final program = SduiProgram.compile('''
      widget List {
        for (final item in items) {
          Tile(item)
        }
      }
    ''');
    final session = SduiSession(program);

    expect(
      () => session.render(data: {'items': List.filled(20000, 'item')}),
      throwsFormatException,
    );
  });
}
