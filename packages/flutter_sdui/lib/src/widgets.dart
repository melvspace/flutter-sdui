part of '../flutter_sdui.dart';

Widget _group(List<Widget> children) => switch (children.length) {
  0 => const SizedBox.shrink(),
  1 => children.single,
  _ => Column(mainAxisSize: MainAxisSize.min, children: children),
};

final _edgesType = SduiType._(
  'dimension or list',
  (v) => v is num || v is List,
);
final _common = {
  'padding': _edgesType,
  'margin': _edgesType,
  'radius': _edgesType,
  'background': SduiType.string,
  'gradient': SduiType.map,
  'shadow': SduiType.map,
  'border': SduiType.map,
  'width': SduiType.number,
  'height': SduiType.number,
  'aspectRatio': SduiType.number,
  'opacity': SduiType.number,
  'onTap': SduiType.action,
  'onVisible': SduiType.action,
  'onHidden': SduiType.action,
};

SduiWidget _standard(
  String name, {
  bool children = false,
  bool value = false,
  Map<String, SduiType> required = const {},
  Map<String, SduiType> optional = const {},
}) => SduiWidget(
  builder: (context, props, nested) =>
      _build(name, _Style(Theme.of(context), props), nested),
  children: children,
  positional: value || name == 'Button' ? const ['value'] : const [],
  required: {if (value) 'value': SduiType.string, ...required},
  optional: {
    if (!const {'Expanded', 'Spacer', 'Positioned', 'Timer'}.contains(name))
      ..._common,
    ...optional,
  },
);

final standardWidgets = Map<String, SduiWidget>.unmodifiable({
  for (final name in ['Center', 'SafeArea', 'Card'])
    name: _standard(name, children: true),
  for (final name in ['Progress', 'Divider']) name: _standard(name),
  for (final name in ['Column', 'Row'])
    name: _standard(
      name,
      children: true,
      optional: {
        'spacing': SduiType.number,
        'align': SduiType.oneOf({'start', 'center', 'end', 'stretch'}),
        'main': SduiType.string,
        'size': SduiType.oneOf({'min', 'max'}),
      },
    ),
  for (final name in ['Expanded', 'Spacer'])
    name: _standard(
      name,
      children: name == 'Expanded',
      optional: {'flex': SduiType.integer},
    ),
  'Stack': _standard(
    'Stack',
    children: true,
    optional: {'align': SduiType.string, 'clip': SduiType.boolean},
  ),
  'Positioned': _standard(
    'Positioned',
    children: true,
    optional: {
      for (final side in ['top', 'right', 'bottom', 'left'])
        side: SduiType.number,
    },
  ),
  'Scroll': _standard(
    'Scroll',
    children: true,
    optional: {
      'direction': SduiType.oneOf({'horizontal', 'vertical'}),
    },
  ),
  'Wrap': _standard(
    'Wrap',
    children: true,
    optional: {'spacing': SduiType.number, 'runSpacing': SduiType.number},
  ),
  'Box': _standard(
    'Box',
    children: true,
    optional: {
      'align': SduiType.string,
      for (final name in ['minWidth', 'maxWidth', 'minHeight', 'maxHeight'])
        name: SduiType.number,
    },
  ),
  for (final name in ['Text', 'RichText'])
    name: _standard(
      name,
      value: name == 'Text',
      children: name == 'RichText',
      optional: {
        'style': SduiType.string,
        'color': SduiType.string,
        'size': SduiType.number,
        'weight': SduiType._('weight', (v) => v is int || v is String),
        'letterSpacing': SduiType.number,
        'lineHeight': SduiType.number,
        'align': SduiType.string,
        'maxLines': SduiType.integer,
        'overflow': SduiType.string,
      },
    ),
  'Image': _standard(
    'Image',
    value: true,
    optional: {
      'fit': SduiType.string,
      'label': SduiType.string,
      'placeholder': SduiType.widget,
      'fallback': SduiType.widget,
    },
  ),
  'Icon': _standard(
    'Icon',
    value: true,
    optional: {'size': SduiType.number, 'color': SduiType.string},
  ),
  'Radio': _standard('Radio', required: {'selected': SduiType.boolean}),
  'Button': _standard(
    'Button',
    children: true,
    optional: {
      'value': SduiType.string,
      'loading': SduiType.boolean,
      'enabled': SduiType.boolean,
      'variant': SduiType.oneOf({'filled', 'tonal', 'outlined', 'text'}),
    },
  ),
  for (final name in ['Switch', 'Checkbox', 'Input'])
    name: _standard(
      name,
      required: {'value': name == 'Input' ? SduiType.string : SduiType.boolean},
      optional: {
        'onChanged': SduiType.changed,
        'enabled': SduiType.boolean,
        if (name == 'Input') ...{
          'placeholder': SduiType.string,
          'label': SduiType.string,
          'error': SduiType._(
            'string or null',
            (v) => v == null || v is String,
          ),
          'maxLines': SduiType.integer,
          'onSubmitted': SduiType.changed,
        },
      },
    ),
  'Timer': _standard(
    'Timer',
    required: {
      'milliseconds': SduiType._(
        'milliseconds from 16 to 86400000',
        (v) => v is int && v >= 16 && v <= 86400000,
      ),
      'onTick': SduiType.action,
    },
    optional: {'repeat': SduiType.boolean, 'enabled': SduiType.boolean},
  ),
});

Widget _build(String name, _Style style, List<Widget> children) {
  final p = style.props;
  final child = _group(children);
  final changed = p['enabled'] == false ? null : p.changed('onChanged');

  double? offset(String side) => (p[side] as num?)?.toDouble();

  final result = switch (name) {
    'Column' || 'Row' => Flex(
      direction: name == 'Row' ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.values.byName(
        p['size'] as String? ?? (name == 'Row' ? 'max' : 'min'),
      ),
      mainAxisAlignment: MainAxisAlignment.values.byName(
        p['main'] as String? ?? 'start',
      ),
      crossAxisAlignment: CrossAxisAlignment.values.byName(
        p['align'] as String? ?? (name == 'Row' ? 'center' : 'start'),
      ),
      spacing: _dimension(p['spacing']),
      children: children,
    ),
    'Wrap' => Wrap(
      spacing: _dimension(p['spacing']),
      runSpacing: _dimension(p['runSpacing']),
      children: children,
    ),
    'Stack' => Stack(
      alignment: _alignment(p['align'] ?? 'topLeft'),
      clipBehavior: p['clip'] == false ? Clip.none : Clip.hardEdge,
      children: children,
    ),
    'Positioned' => Positioned(
      top: offset('top'),
      right: offset('right'),
      bottom: offset('bottom'),
      left: offset('left'),
      child: child,
    ),
    'Scroll' => SingleChildScrollView(
      scrollDirection: p['direction'] == 'horizontal'
          ? Axis.horizontal
          : Axis.vertical,
      child: child,
    ),
    'Center' => Center(child: child),
    'SafeArea' => SafeArea(child: child),
    'Expanded' => Expanded(flex: _positive(p['flex']), child: child),
    'Spacer' => Spacer(flex: _positive(p['flex'])),
    'Box' => Container(
      alignment: p['align'] == null ? null : _alignment(p['align']),
      constraints: BoxConstraints(
        minWidth: _dimension(p['minWidth']),
        minHeight: _dimension(p['minHeight']),
        maxWidth: p['maxWidth'] == null
            ? double.infinity
            : _dimension(p['maxWidth']),
        maxHeight: p['maxHeight'] == null
            ? double.infinity
            : _dimension(p['maxHeight']),
      ),
      child: child,
    ),
    'Card' => child,
    'RichText' => Text.rich(
      TextSpan(
        children: [
          for (final child in children)
            if (child is Text)
              TextSpan(
                text: child.data,
                style: child.style,
                children: [if (child.textSpan != null) child.textSpan!],
              )
            else
              WidgetSpan(child: child),
        ],
      ),
      style: style.text(),
      textAlign: TextAlign.values.byName(p['align'] as String? ?? 'start'),
      maxLines: p['maxLines'] == null ? null : _positive(p['maxLines']),
      overflow: p['overflow'] == null
          ? null
          : TextOverflow.values.byName(p.string('overflow')),
    ),
    'Text' => Text(
      p.string('value'),
      style: style.text(),
      textAlign: TextAlign.values.byName(p['align'] as String? ?? 'start'),
      maxLines: p['maxLines'] == null ? null : _positive(p['maxLines']),
      overflow: p['overflow'] == null
          ? null
          : TextOverflow.values.byName(p.string('overflow')),
    ),
    'Icon' => Icon(
      p.host.icons[p['value']] ??
          switch (p['value']) {
            'check' => Icons.check,
            'star' => Icons.star,
            'heart' => Icons.favorite,
            'chevronRight' => Icons.chevron_right,
            _ => throw const FormatException('Unknown icon'),
          },
      size: _dimension(p['size'], 24),
      color: p['color'] == null ? null : style.color(p['color']),
    ),
    'Radio' => Icon(
      p.boolean('selected')
          ? Icons.radio_button_checked
          : Icons.radio_button_unchecked,
      color: style.theme.colorScheme.primary,
    ),
    'Button' => _button(p, children),
    'Input' => _Input(p),
    'Switch' => Switch(value: p.boolean('value'), onChanged: changed),
    'Checkbox' => Checkbox(value: p.boolean('value'), onChanged: changed),
    'Image' => _image(p),
    'Timer' => _TimerWidget(p),
    'Progress' => const CircularProgressIndicator(),
    'Divider' => const Divider(),
    _ => throw FormatException('Unknown widget "$name"'),
  };

  return style.wrap(name, result);
}
