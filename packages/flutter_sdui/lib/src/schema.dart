part of '../flutter_sdui.dart';

class SduiType {
  const SduiType._(this.name, this.accepts);

  final String name;
  final bool Function(Object?) accepts;

  static const string = SduiType._('string', _string);

  static bool _string(Object? v) => v is String;

  static const number = SduiType._('number', _number);

  static bool _number(Object? v) => v is num && v.isFinite;

  static const integer = SduiType._('integer', _integer);

  static bool _integer(Object? v) => v is int;

  static const boolean = SduiType._('boolean', _boolean);

  static bool _boolean(Object? v) => v is bool;

  static const action = SduiType._('action', _action);

  static bool _action(Object? v) => v is VoidCallback;

  static const changed = SduiType._('value callback', _changed);

  static bool _changed(Object? v) => v is SduiChanged;

  static const list = SduiType._('list', _list);

  static bool _list(Object? v) => v is List;

  static const map = SduiType._('map', _map);

  static bool _map(Object? v) => v is Map;

  static const widget = SduiType._('widget', _widget);

  static bool _widget(Object? v) => v is SduiWidgetValue;

  factory SduiType.oneOf(Set<String> options) =>
      SduiType._(options.join(' or '), options.contains);

  factory SduiType.object(Map<String, SduiType> fields) => SduiType._(
    'object (${fields.keys.join(', ')})',
    (v) =>
        v is Map &&
        v.length == fields.length &&
        fields.entries.every(
          (e) => v.containsKey(e.key) && e.value.accepts(v[e.key]),
        ),
  );
}

class SduiProps extends UnmodifiableMapView<String, Object?> {
  SduiProps._(super.values, this._render, this.host);

  final Widget Function(SduiNode) _render;
  final SduiView host;

  String string(String key) => this[key] as String;

  double number(String key) => (this[key] as num).toDouble();

  int integer(String key) => this[key] as int;

  bool boolean(String key) => this[key] as bool;

  VoidCallback? action(String key) => this[key] as VoidCallback?;

  SduiChanged? changed(String key) => this[key] as SduiChanged?;

  Map<String, Object?> object(String key) =>
      (this[key] as Map).cast<String, Object?>();

  List<T> list<T>(String key) => (this[key] as List).cast<T>();

  Widget widget(String key) => _render((this[key] as SduiWidgetValue).build());
}

class SduiWidget {
  const SduiWidget({
    required this.builder,
    this.required = const {},
    this.optional = const {},
    this.defaults = const {},
    this.positional = const [],
    this.children = false,
  });

  final SduiBuilder builder;
  final Map<String, SduiType> required;
  final Map<String, SduiType> optional;
  final Map<String, Object?> defaults;
  final List<String> positional;
  final bool children;

  Map<String, Object?> validate(SduiNode node) {
    final values = <String, Object?>{};

    if (!children && node.children.isNotEmpty) {
      throw FormatException('${node.name} cannot have children');
    }

    void add(String key, Object? value) {
      final type = required[key] ?? optional[key];

      if (type == null) {
        throw FormatException('Unknown ${node.name} argument "$key"');
      }

      if (values.containsKey(key)) {
        throw FormatException('Duplicate ${node.name} argument "$key"');
      }

      if (!type.accepts(value)) {
        throw FormatException('${node.name}.$key expects ${type.name}');
      }

      values[key] = value;
    }

    for (final entry in node.properties.entries) {
      final index = int.tryParse(entry.key);
      final key = index == null ? entry.key : positional.elementAtOrNull(index);

      if (key == null)
        throw FormatException('Unknown ${node.name} argument "${entry.key}"');

      add(key, entry.value);
    }

    for (final entry in defaults.entries) {
      if (!values.containsKey(entry.key)) add(entry.key, entry.value);
    }

    for (final key in required.keys) {
      if (!values.containsKey(key)) {
        throw FormatException('Missing ${node.name}.$key');
      }
    }

    return values;
  }
}
