part of '../sdui_core.dart';

typedef _Step = FutureOr<void> Function(_Scope);

extension _Actions on _Compiler {
  _Expr callback() {
    expect('(');
    final parameter = current == ')' ? null : name();
    expect(')');
    final run = eat('=>') ? statement() : sequence();

    if (parameter == null)
      return (s) =>
          () => s.invoke(run);

    return (s) =>
        (Object? value) => s.invoke(run, {parameter: value});
  }

  _Step sequence() {
    enter();
    expect('{');
    final steps = <_Step>[];

    while (!eat('}')) {
      steps.add(statement());
      eat(';');
    }

    depth--;

    return (s) {
      var index = 0;

      FutureOr<void> resume() {
        while (index < steps.length && s.active) {
          s.budget.spend();
          final result = steps[index++](s);

          if (result is Future<void>) return result.then((_) => resume());
        }
      }

      return resume();
    };
  }

  _Step statement() {
    if (eat('if')) {
      expect('(');
      final condition = expression();
      expect(')');
      final yes = sequence();
      final no = eat('else') ? sequence() : null;

      return (s) => condition(s) as bool ? yes(s) : no?.call(s);
    }

    if (eat('try')) {
      final body = sequence();
      expect('catch');
      expect('(');
      final errorName = name();
      expect(')');
      final recover = sequence();
      final cleanup = eat('finally') ? sequence() : null;

      return (s) async {
        try {
          await body(s);
        } on Object catch (error) {
          if (s.active) {
            await recover(
              _Scope.child(s, bindings: {errorName: error.toString()}),
            );
          }
        } finally {
          if (s.active) await cleanup?.call(s);
        }
      };
    }

    final awaited = eat('await');
    final key = name();

    if (current == '(') return hostCall(key, awaited: awaited);
    if (awaited) fail('Expected an action call');

    final operator = take();

    if (!const ['=', '++', '--'].contains(operator)) fail('Expected an action');

    if (operator == '=' && eat('await')) {
      return hostCall(name(), awaited: true, target: key);
    }

    final value = operator == '=' ? expression() : null;

    return (s) {
      final next = value != null
          ? value(s)
          : (s.read(key) as num) + (operator == '++' ? 1 : -1);

      s.write(key, next);
    };
  }

  _Step hostCall(String key, {required bool awaited, String? target}) {
    expect('(');
    final args = <_Expr>[];
    series(')', () => args.add(expression()));

    return (s) {
      final values = [for (final arg in args) arg(s)];

      if (awaited) {
        final handler = s.view._asyncActions[key];

        if (handler == null)
          throw FormatException('Unregistered async action "$key"');
        if (target != null) s.checkMutable(target);

        return handler(values).then<void>((result) {
          if (target != null) s.write(target, result);
        });
      }

      if (s.hasLocal(key)) {
        final action = s.read(key);

        if (action is _Callback && values.isEmpty) {
          action();

          return null;
        }
        if (action is SduiChanged && values.length == 1) {
          action(values.single);

          return null;
        }

        throw FormatException('Invalid callback "$key"');
      }

      final handler = s.view._actions[key];

      if (handler == null) throw FormatException('Unregistered action "$key"');

      handler(values);
    };
  }
}
