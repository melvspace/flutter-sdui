part of '../sdui_core.dart';

final _token = RegExp(
  r'''\s+|//[^\n]*|[a-zA-Z_]\w*|\d+(?:\.\d+)?|'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|\?\.|\?\?|=>|==|!=|<=|>=|&&|\|\||\+\+|--|.''',
);

const _styleConstructors = {'Border', 'Shadow', 'Gradient'};

class _Reader {
  _Reader(this.source) {
    if (source.length > 262144) throw FormatException('Source exceeds 256 KiB');

    for (final match in _token.allMatches(source)) {
      final value = match[0]!;

      if (value.trim().isEmpty || value.startsWith('//')) continue;

      tokens.add((value, match.start));
    }
  }

  final String source;
  final tokens = <(String, int)>[];
  int index = 0;
  int depth = 0;

  String get current => peek(0);

  String peek(int ahead) =>
      index + ahead < tokens.length ? tokens[index + ahead].$1 : '';

  Never fail(String message) {
    final offset = current.isEmpty ? source.length : tokens[index].$2;

    throw FormatException(message, source, offset);
  }

  String take() {
    if (current.isEmpty) fail('Unexpected end of file');

    return tokens[index++].$1;
  }

  bool eat(String token) {
    if (current != token) return false;

    index++;

    return true;
  }

  void expect(String token) {
    if (!eat(token)) fail('Expected "$token", found "$current"');
  }

  String name() {
    if (!RegExp(r'^[a-zA-Z_]').hasMatch(current)) fail('Expected a name');

    return take();
  }

  void enter() {
    if (++depth > 64) fail('Nesting limit exceeded');
  }

  void series(String end, void Function() parse) {
    while (!eat(end)) {
      parse();

      if (!eat(',')) {
        expect(end);

        break;
      }
    }
  }

  static const precedence = {
    '??': 0,
    '||': 1,
    '&&': 2,
    '==': 3,
    '!=': 3,
    '<': 4,
    '>': 4,
    '<=': 4,
    '>=': 4,
    '+': 5,
    '-': 5,
    '*': 6,
    '/': 6,
    '%': 6,
  };

  _Expr expression([int minimum = 0]) {
    enter();
    var left = primary();
    var count = 0;

    while (true) {
      final previous = left;
      final rank = precedence[current] ?? -1;

      if (++count > 64) fail('Expression too long');

      if (current == '.' || current == '?.') {
        final safe = take() == '?.';
        final field = name();
        final method = eat('(');

        if (method) expect(')');

        left = (s) {
          final object = previous(s);

          if (safe && object == null) return null;
          if (!method && object is Map && object.containsKey(field))
            return object[field];

          return switch ((object, method ? '$field()' : field)) {
            (num n, 'round()') => n.round(),
            (num n, 'ceil()') => n.ceil(),
            (num n, 'floor()') => n.floor(),
            (String t, 'trim()') => t.trim(),
            (String t, 'toUpperCase()') => t.toUpperCase(),
            (String t, 'toLowerCase()') => t.toLowerCase(),
            (String t, 'length') => t.length,
            (List t, 'length') => t.length,
            (Map t, 'length') => t.length,
            (String t, 'isEmpty') => t.isEmpty,
            (List t, 'isEmpty') => t.isEmpty,
            (Map t, 'isEmpty') => t.isEmpty,
            (String t, 'isNotEmpty') => t.isNotEmpty,
            (List t, 'isNotEmpty') => t.isNotEmpty,
            (Map t, 'isNotEmpty') => t.isNotEmpty,
            _ when safe && object is Map => null,
            _ => throw FormatException('Missing field "$field"'),
          };
        };
      } else if (eat('[')) {
        final index = expression();
        expect(']');
        left = (s) {
          final object = previous(s);
          final key = index(s);

          if (object is Map) return object[key];
          if (object is List && key is int) return object[key];
          if (object is String && key is int) return object[key];

          throw FormatException('Invalid index');
        };
      } else if (rank >= minimum) {
        final op = take();
        final right = expression(rank + 1);
        left = (s) {
          s.budget.spend();
          final a = previous(s);

          if (op == '??') return a ?? right(s);
          if (op == '&&') return (a as bool) && (right(s) as bool);
          if (op == '||') return (a as bool) || (right(s) as bool);

          final b = right(s);

          return switch (op) {
            '==' => a == b,
            '!=' => a != b,
            '+' when a is String && b is String => _limit(a + b),
            '+' => (a as num) + (b as num),
            '-' => (a as num) - (b as num),
            '*' => (a as num) * (b as num),
            '/' => (a as num) / (b as num),
            '%' => (a as num) % (b as num),
            '<' => (a as num) < (b as num),
            '>' => (a as num) > (b as num),
            '<=' => (a as num) <= (b as num),
            _ => (a as num) >= (b as num),
          };
        };
      } else if (minimum == 0 && eat('?')) {
        final yes = expression();
        expect(':');
        final no = expression();
        left = (s) => previous(s) as bool ? yes(s) : no(s);
      } else {
        break;
      }
    }

    depth--;

    return left;
  }

  _Expr primary() {
    if (eat('(')) {
      final value = expression();
      expect(')');

      return value;
    }

    if (eat('!')) {
      final value = expression(7);

      return (s) => !(value(s) as bool);
    }

    if (eat('-')) {
      final value = expression(7);

      return (s) => -(value(s) as num);
    }

    if (eat('[')) {
      final items = <_Expr>[];
      series(']', () => items.add(expression()));

      return (s) {
        s.budget.spend(items.length);

        return [for (final item in items) item(s)];
      };
    }

    if (eat('{')) {
      final fields = <String, _Expr>{};
      series('}', () {
        final key = name();
        expect(':');
        fields[key] = expression();
      });

      return (s) {
        s.budget.spend(fields.length);

        return {for (final e in fields.entries) e.key: e.value(s)};
      };
    }

    if (eat('.')) {
      final symbol = name();

      return (_) => symbol;
    }

    final token = current;
    final number = num.tryParse(token);

    if (number != null && number.isFinite) {
      take();

      return (_) => number;
    }

    if (token.length >= 2 && (token.startsWith("'") || token.startsWith('"'))) {
      take();
      final text = token.substring(1, token.length - 1);
      if (!text.contains(r'$') && !text.contains('\\')) {
        final constant = _limit(text);

        return (_) => constant;
      }

      final parts = <_Expr>[];

      for (final match in RegExp(
        r'\\.|\$\{([^{}]*)\}|[^\\$]+|\$',
      ).allMatches(text)) {
        final part = match[0]!;

        if (match[1] != null) {
          final reader = _Reader(match[1]!)..depth = depth;
          parts.add(reader.expression());

          if (reader.current.isNotEmpty) reader.fail('Invalid interpolation');
        } else {
          final literal = part == r'\n'
              ? '\n'
              : part.startsWith('\\')
              ? part[1]
              : part;
          parts.add((_) => literal);
        }
      }

      return (s) {
        s.budget.spend(parts.length);
        final buffer = StringBuffer();

        for (final part in parts) {
          final value = part(s);

          if (value is List || value is Map)
            throw FormatException('Expected scalar');

          buffer.write(value);

          if (buffer.length > 65536) throw FormatException('Text too long');
        }

        s.budget.spend(buffer.length ~/ 128);

        return buffer.toString();
      };
    }

    final key = name();

    if (eat('(')) {
      if (_styleConstructors.contains(key)) {
        final fields = <String, _Expr>{};
        series(')', () {
          final field = name();

          if (fields.containsKey(field)) fail('Duplicate field "$field"');

          expect(':');
          fields[field] = expression();
        });

        return (s) => {for (final e in fields.entries) e.key: e.value(s)};
      }

      final args = <_Expr>[];
      series(')', () => args.add(expression()));

      return (s) {
        s.budget.spend(args.length + 1);
        final values = [for (final arg in args) arg(s)];
        final function = s.view._functions[key];

        if (function != null) return function(values);

        return switch ((key, values)) {
          ('min', [num a, num b]) => a < b ? a : b,
          ('max', [num a, num b]) => a > b ? a : b,
          ('clamp', [num n, num a, num b]) => n.clamp(a, b),
          ('abs', [num n]) => n.abs(),
          ('round', [num n]) => n.round(),
          _ => throw FormatException(
            'Unknown function or invalid arguments "$key"',
          ),
        };
      };
    }

    return switch (key) {
      'true' => (_) => true,
      'false' => (_) => false,
      'null' => (_) => null,
      _ => (s) => s.read(key),
    };
  }
}

String _limit(String value) {
  if (value.length > 65536) throw FormatException('Text too long');

  return value;
}
