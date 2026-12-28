part of '../sdui_core.dart';

typedef _Parameter = ({String type, _Expr? fallback});
typedef _Component = ({Map<String, _Parameter> parameters, _Block body});

class _Compiler extends _Reader {
  _Compiler(super.source);

  final components = <String, _Component>{};
  final widgetParameters = <String, String>{};
  static final _widgetName = RegExp(r'^[A-Z]');
  late final _Block root;

  SduiProgram compile() {
    while (eat('component')) {
      final id = name();
      final parameters = <String, _Parameter>{};

      if (components.containsKey(id)) fail('Duplicate component "$id"');

      expect('(');
      series(')', () {
        final type = typeName();
        final key = name();

        if (parameters.containsKey(key)) fail('Duplicate parameter "$key"');

        final baseType = type.replaceFirst('?', '');

        if (baseType == 'Widget' || baseType == 'Widgets') {
          widgetParameters[key] = baseType;
        }

        parameters[key] = (
          type: type,
          fallback: eat('=') ? expression() : null,
        );
      });
      components[id] = (parameters: parameters, body: block(widget: true));
      widgetParameters.clear();
    }

    expect('widget');
    name();
    root = block(widget: true);

    if (current.isNotEmpty) fail('Expected one widget');

    tokens.clear();

    return SduiProgram._(this);
  }

  String typeName() {
    final type = name();

    return eat('?') ? '$type?' : type;
  }

  _Block block({bool widget = false}) {
    enter();
    expect('{');
    final steps = <_Block>[];
    final declarations = <String>{};

    while (!eat('}')) {
      if (current == 'state' || current == 'final') {
        final mutable = take() == 'state';

        if (mutable && !widget) fail('State belongs at widget scope');

        final type = peek(1) == '=' ? 'dynamic' : typeName();
        final key = name();

        if (!declarations.add(key)) fail('Duplicate name "$key"');

        expect('=');
        final initial = expression();
        steps.add((s, _) {
          if (mutable) {
            s.frame.types[key] = type;
            s.frame.values.putIfAbsent(key, () => _typed(type, initial(s)));
          } else {
            s.locals[key] = _typed(type, initial(s));
          }
        });
      } else if (widget && (current == 'onMount' || current == 'onDispose')) {
        final event = take();

        if (!declarations.add(event)) fail('Duplicate $event');

        final run = sequence();
        steps.add((s, _) {
          if (event == 'onMount') {
            s.frame.mount = () => s.invoke(run);
          } else {
            s.frame.unmount = () => s.invoke(run);
          }
        });
      } else if (widgetParameters.containsKey(current)) {
        final key = take();
        final single = widgetParameters[key] == 'Widget';
        steps.add((s, out) {
          final value = s.read(key) as SduiWidgetValue?;

          if (value == null) return;

          if (single) {
            out.add(value.build());
          } else {
            out.addAll(value._build());
          }
        });
      } else if (eat('if')) {
        expect('(');
        final condition = expression();
        expect(')');
        final yes = block();
        final no = eat('else') ? block() : null;
        steps.add((s, out) {
          final branch = condition(s) as bool ? yes : no;
          branch?.call(_Scope.child(s), out);
        });
      } else if (eat('for')) {
        expect('(');
        expect('final');
        final item = name();
        expect('in');
        final items = expression();
        expect(')');
        final body = block();
        steps.add((s, out) {
          var index = 0;

          for (final value in items(s) as List) {
            s.budget.spend();
            final iteration = _Scope.child(
              s,
              bindings: {item: value},
              iteration: '/i${index++}',
            );
            body(iteration, out);
          }
        });
      } else {
        steps.add(element());
      }

      eat(';');
    }

    depth--;

    return (s, out) {
      for (final step in steps) {
        s.budget.spend();
        step(s, out);
      }
    };
  }

  @override
  _Expr primary() {
    if (_widgetName.hasMatch(current) &&
        !_styleConstructors.contains(current) &&
        (peek(1) == '(' ||
            peek(1) == '{' ||
            (peek(1) == '.' && peek(2) == 'bind'))) {
      final body = element();

      return (scope) => _widgetValue(scope, body);
    }

    return super.primary();
  }

  _Block element() {
    final site = index;
    final id = name();

    if (!_widgetName.hasMatch(id)) fail('Expected a widget name');

    final args = <String, _Expr>{};
    var position = 0;

    if (eat('.')) {
      expect('bind');
      expect('(');
      final binding = name();
      args['value'] = (s) => s.read(binding);
      args['onChanged'] = (s) {
        s.checkMutable(binding);

        return (Object? value) =>
            s.invoke((scope) => scope.write(binding, value));
      };

      if (current != ')') expect(',');
    } else if (current == '(') {
      take();
    } else {
      position = -1;
    }

    if (position >= 0) {
      series(')', () {
        final String key;

        if (peek(1) == ':') {
          key = name();
          expect(':');
        } else {
          key = '${position++}';
        }

        if (args.containsKey(key)) fail('Duplicate argument "$key"');

        if (current == '(' &&
            ((peek(1) == ')' && const {'=>', '{'}.contains(peek(2))) ||
                (peek(2) == ')' && const {'=>', '{'}.contains(peek(3))))) {
          args[key] = callback();
        } else {
          args[key] = expression();
        }
      });
    }

    _Block? children;

    if (current == '{') {
      final startsAction =
          const {'await', 'try'}.contains(peek(1)) ||
          (id == 'Button' && args.containsKey('0') && peek(1) == 'if') ||
          RegExp(r'^[a-z_]').hasMatch(peek(1)) &&
              !const {'for', 'if', 'final', 'state'}.contains(peek(1)) &&
              const {'(', '=', '++', '--'}.contains(peek(2));

      if (startsAction) {
        if (args.containsKey('onTap')) fail('Duplicate onTap');

        final run = sequence();
        args['onTap'] = (s) =>
            () => s.invoke(run);
      } else {
        children = block();
      }
    }

    return (s, out) {
      s.budget.spend(args.length);
      final props = {for (final e in args.entries) e.key: e.value(s)};
      final component = components[id];
      final key = props.remove('key');

      if (key != null && key is! String && key is! int) {
        throw FormatException('Expected a string or integer key');
      }

      if (component != null) {
        if (children != null) {
          if (props.containsKey('children'))
            throw FormatException('Duplicate children');

          props['children'] = _widgetValue(s, children);
        }

        final locals = <String, Object?>{};
        var i = 0;

        for (final e in component.parameters.entries) {
          final arg = props.containsKey(e.key) ? e.key : '$i';
          final fallback = e.value.fallback;

          if (props.containsKey(arg)) {
            locals[e.key] = _typed(e.value.type, props.remove(arg));
          } else if (fallback != null) {
            locals[e.key] = _typed(e.value.type, fallback(s));
          } else {
            throw FormatException('Missing ${e.key} in $id');
          }

          i++;
        }

        if (props.isNotEmpty)
          throw FormatException('Unexpected argument in $id');

        final scope = _Scope.child(
          s,
          bindings: locals,
          component: s.componentPath(site, key),
        );
        final start = out.length;
        component.body(scope, out);

        if (key != null && out.length == start + 1) {
          final node = out.last;
          out.last = SduiNode(
            node.name,
            node.properties,
            node.children,
            key: key,
          );
        }

        return;
      }

      final nested = <SduiNode>[];

      if (children != null) children(_Scope.child(s), nested);

      out.add(SduiNode(id, props, nested, key: key));
    };
  }
}

SduiWidgetValue _widgetValue(_Scope s, _Block body) => SduiWidgetValue._(() {
  final output = <SduiNode>[];
  body(_Scope.child(s), output);

  return output;
});

Object? _typed(String type, Object? value) {
  if (type.endsWith('?')) {
    if (value == null) return null;

    type = type.substring(0, type.length - 1);
  }

  if (type == 'double' && value is num) return value.toDouble();

  final valid = switch (type) {
    'String' => value is String,
    'bool' => value is bool,
    'int' => value is int,
    'num' => value is num,
    'Action' => value is _Callback,
    'Changed' => value is SduiChanged,
    'Widget' || 'Widgets' => value is SduiWidgetValue,
    'List' => value is List,
    'Map' => value is Map,
    'dynamic' => true,
    _ => false,
  };

  if (!valid) throw FormatException('Expected $type');

  return value;
}
