library;

import 'dart:async';

part 'src/actions.dart';
part 'src/compiler.dart';
part 'src/expressions.dart';

typedef _Callback = void Function();
typedef _Expr = Object? Function(_Scope);
typedef _Block = void Function(_Scope, List<SduiNode>);
typedef SduiAction = void Function(List<Object?> arguments);
typedef SduiFunction = Object? Function(List<Object?> arguments);
typedef SduiAsyncAction = Future<Object?> Function(List<Object?> arguments);
typedef SduiChanged = void Function(Object? value);

final class SduiNode {
  const SduiNode(this.name, this.properties, this.children, {this.key});

  final String name;
  final Map<String, Object?> properties;
  final List<SduiNode> children;
  final Object? key;
}

final class SduiWidgetValue {
  SduiWidgetValue._(this._build);

  final List<SduiNode> Function() _build;

  SduiNode build() {
    final nodes = _build();

    if (nodes.length != 1) {
      throw FormatException('Expected one widget, got ${nodes.length}');
    }

    return nodes.single;
  }
}

final class SduiProgram {
  SduiProgram._(this._compiler);

  factory SduiProgram.compile(String source) => _Compiler(source).compile();

  final _Compiler _compiler;
}

class _Frame {
  final values = <String, Object?>{};
  final types = <String, String>{};
  _Callback? mount;
  _Callback? unmount;
  bool active = true;
  bool mounted = false;

  void dispose() {
    try {
      if (mounted) unmount?.call();
    } finally {
      active = false;
    }
  }
}

final class SduiSession {
  SduiSession(this.program, {this.onChanged, this.onError});

  final SduiProgram program;
  final _Callback? onChanged;
  final void Function(Object error)? onError;
  final _frames = <String, _Frame>{};
  final _used = <String>{};
  Map<String, Object?> _data = const {};
  Map<String, SduiAction> _actions = const {};
  Map<String, SduiAsyncAction> _asyncActions = const {};
  Map<String, SduiFunction> _functions = const {};
  bool _disposed = false;
  bool _disposing = false;

  _Frame _frame(String id) {
    if (!_used.add(id)) throw FormatException('Duplicate component key "$id"');

    return _frames.putIfAbsent(id, _Frame.new);
  }

  void dispose() {
    if (_disposing) return;

    _disposing = true;

    for (final frame in _frames.values.toList().reversed) {
      frame.dispose();
    }

    _frames.clear();
    _disposed = true;
  }

  void commit() {
    if (_disposed) return;

    for (final id in _frames.keys.toList().reversed) {
      if (!_used.contains(id)) _frames.remove(id)?.dispose();
    }

    for (final frame in _frames.values.toList()) {
      if (frame.mounted) continue;

      frame.mounted = true;
      frame.mount?.call();
    }
  }

  List<SduiNode> render({
    Map<String, Object?> data = const {},
    Map<String, Object?> environment = const {},
    Map<String, SduiAction> actions = const {},
    Map<String, SduiAsyncAction> asyncActions = const {},
    Map<String, SduiFunction> functions = const {},
    bool deferCommit = false,
  }) {
    if (_disposed) throw StateError('Session disposed');

    _used.clear();
    _data = {...data, 'data': data, ...environment};
    _actions = actions;
    _asyncActions = asyncActions;
    _functions = functions;
    final output = <SduiNode>[];
    program._compiler.root(_Scope(this), output);

    if (!deferCommit) commit();

    return output;
  }
}

class _Scope {
  _Scope(this.view)
    : parent = null,
      locals = {},
      depth = 0,
      budget = _Budget(),
      path = '',
      frame = view._frame('');

  _Scope.child(
    _Scope outer, {
    Map<String, Object?>? bindings,
    String? component,
    String? iteration,
    _Budget? actionBudget,
  }) : parent = component == null ? outer : null,
       locals = bindings ?? {},
       frame = component == null ? outer.frame : outer.view._frame(component),
       path = component ?? '${outer.path}${iteration ?? ''}',
       view = outer.view,
       budget = actionBudget ?? outer.budget,
       depth = outer.depth + 1 {
    if (depth > 40) throw FormatException('Too many nested components');
  }

  final _Scope? parent;
  final SduiSession view;
  final _Frame frame;
  final String path;
  final Map<String, Object?> locals;
  final int depth;
  final _Budget budget;

  bool get active => frame.active && !view._disposed;

  static final _iteration = RegExp(r'/i[0-9]+$');

  String componentPath(int site, Object? key) {
    if (key == null) return '$path/c$site';

    final base = path.replaceFirst(_iteration, '');
    final type = key is int ? 'i' : 's';

    return '$base/c$site/$type:${Uri.encodeComponent(key.toString())}';
  }

  bool hasLocal(String key) =>
      locals.containsKey(key) || (parent?.hasLocal(key) ?? false);

  Object? read(String key) {
    if (locals.containsKey(key)) return locals[key];
    if (parent != null) return parent!.read(key);
    if (key == 'state') return Map<String, Object?>.unmodifiable(frame.values);
    if (frame.values.containsKey(key)) return frame.values[key];
    if (view._data.containsKey(key)) return view._data[key];

    throw FormatException('Unknown name "$key"');
  }

  void checkMutable(String key) {
    if (!frame.types.containsKey(key) || hasLocal(key)) {
      throw FormatException('Cannot assign to "$key"');
    }
  }

  void write(String key, Object? value) {
    if (!active || view._disposing) return;

    checkMutable(key);
    frame.values[key] = _typed(frame.types[key]!, value);
    view.onChanged?.call();
  }

  void invoke(_Step run, [Map<String, Object?>? bindings]) {
    if (!active) return;

    void report(Object error) {
      if (!active || view._disposing) return;
      if (view.onError == null) throw error;

      view.onError!(error);
    }

    try {
      final scope = _Scope.child(
        this,
        bindings: bindings,
        actionBudget: _Budget(),
      );
      final result = run(scope);

      if (result is Future<void>) unawaited(result.catchError(report));
    } on Object catch (error) {
      report(error);
    }
  }
}

class _Budget {
  int remaining = 10000;

  void spend([int cost = 1]) {
    remaining -= cost;

    if (remaining < 0) throw FormatException('Evaluation limit exceeded');
  }
}
