part of '../flutter_sdui.dart';

double _dimension(Object? value, [double fallback = 0]) {
  final n = (value as num?)?.toDouble() ?? fallback;

  if (!n.isFinite || n < 0 || n > 10000) {
    throw FormatException('Invalid dimension $n');
  }

  return n;
}

int _positive(Object? value, [int fallback = 1]) {
  final n = value as int? ?? fallback;

  if (n < 1 || n > 10000) throw FormatException('Invalid count $n');

  return n;
}

List<double> _edges(Object? value) {
  if (value is! List) return List.filled(4, _dimension(value));

  final edges = value.map(_dimension).toList();

  return switch (edges) {
    [final vertical, final horizontal] => [
      vertical,
      horizontal,
      vertical,
      horizontal,
    ],
    [_, _, _, _] => edges,
    _ => throw const FormatException('Expected two or four dimensions'),
  };
}

EdgeInsets _insets(Object? value) {
  final e = _edges(value);

  return EdgeInsets.fromLTRB(e[3], e[0], e[1], e[2]);
}

BorderRadius _radius(Object? value) {
  final e = _edges(value);

  return BorderRadius.only(
    topLeft: Radius.circular(e[0]),
    topRight: Radius.circular(e[1]),
    bottomRight: Radius.circular(e[2]),
    bottomLeft: Radius.circular(e[3]),
  );
}

Alignment _alignment(Object? name) => switch (name) {
  'topLeft' => Alignment.topLeft,
  'topCenter' => Alignment.topCenter,
  'topRight' => Alignment.topRight,
  'centerLeft' => Alignment.centerLeft,
  'centerRight' => Alignment.centerRight,
  'bottomLeft' => Alignment.bottomLeft,
  'bottomCenter' => Alignment.bottomCenter,
  'bottomRight' => Alignment.bottomRight,
  'center' || null => Alignment.center,
  _ => throw FormatException('Invalid alignment "$name"'),
};

class _Style {
  _Style(this.theme, this.props);

  final ThemeData theme;
  final SduiProps props;

  Color color(Object? token) {
    if (token is! String) throw const FormatException('Expected a color');

    final custom = props.host.colors[token];

    if (custom != null) return custom;
    if (RegExp(r'^#(?:[\da-fA-F]{6}|[\da-fA-F]{8})$').hasMatch(token)) {
      final hex = token.substring(1);

      return Color(int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16));
    }

    final palette = theme.colorScheme;

    return switch (token) {
      'primary' => palette.primary,
      'secondary' => palette.secondary,
      'primaryContainer' => palette.primaryContainer,
      'surface' => palette.surface,
      'onSurface' => palette.onSurface,
      'onPrimary' => palette.onPrimary,
      'outline' => palette.outline,
      'muted' => palette.onSurfaceVariant,
      'success' => Colors.green,
      'error' => palette.error,
      'transparent' => Colors.transparent,
      _ => throw FormatException('Unknown color "$token"'),
    };
  }

  TextStyle text() {
    final token = props['style'];
    final base =
        props.host.textStyles[token] ??
        switch (token) {
          'headline' => theme.textTheme.headlineMedium,
          'title' => theme.textTheme.titleLarge,
          'label' => theme.textTheme.labelLarge,
          'caption' => theme.textTheme.bodySmall,
          null || 'body' => theme.textTheme.bodyMedium,
          _ => throw FormatException('Unknown text style "$token"'),
        };

    return (base ?? const TextStyle()).copyWith(
      color: props['color'] == null ? null : color(props['color']),
      fontSize: props['size'] == null ? null : _dimension(props['size']),
      fontWeight: switch (props['weight']) {
        null => null,
        'normal' => FontWeight.normal,
        'medium' => FontWeight.w500,
        'semibold' => FontWeight.w600,
        'bold' => FontWeight.bold,
        final int n when n >= 100 && n <= 900 && n % 100 == 0 =>
          FontWeight.values[n ~/ 100 - 1],
        _ => throw const FormatException('Invalid font weight'),
      },
      letterSpacing: (props['letterSpacing'] as num?)?.toDouble(),
      height: props['lineHeight'] == null
          ? null
          : _dimension(props['lineHeight']),
    );
  }

  BoxDecoration decoration(bool card) {
    final border = props['border'] as Map?;
    final shadow = props['shadow'] as Map?;
    final gradient = props['gradient'] as Map?;
    final colors = (gradient?['colors'] as List?)?.map(color).toList();

    if (gradient != null && (colors == null || colors.length < 2)) {
      throw const FormatException('Expected at least two gradient colors');
    }

    return BoxDecoration(
      color: props['background'] != null
          ? color(props['background'])
          : card
          ? theme.colorScheme.surfaceContainerLow
          : null,
      borderRadius: _radius(props['radius'] ?? (card ? 16 : 0)),
      border: border == null
          ? null
          : Border.all(
              color: color(border['color'] ?? 'outline'),
              width: _dimension(border['width'], 1),
            ),
      gradient: colors == null
          ? null
          : LinearGradient(
              colors: colors,
              begin: _alignment(gradient?['begin'] ?? 'topLeft'),
              end: _alignment(gradient?['end'] ?? 'bottomRight'),
            ),
      boxShadow: shadow == null
          ? null
          : [
              BoxShadow(
                color: color(shadow['color'] ?? '#22000000'),
                blurRadius: _dimension(shadow['blur'], 8),
                offset: Offset(
                  (shadow['x'] as num?)?.toDouble() ?? 0,
                  (shadow['y'] as num?)?.toDouble() ?? 2,
                ),
              ),
            ],
    );
  }

  Widget wrap(String name, Widget child) {
    final card = name == 'Card';
    final tap = props.action('onTap');
    final decorate =
        card ||
        const [
          'background',
          'border',
          'radius',
          'gradient',
          'shadow',
        ].any(props.containsKey);

    if (props['padding'] != null) {
      child = Padding(padding: _insets(props['padding']), child: child);
    }

    if (decorate) {
      final box = decoration(card);
      child = Container(
        decoration: box,
        clipBehavior: card || props['radius'] != null
            ? Clip.antiAlias
            : Clip.none,
        child: child,
      );
    }

    if (props['width'] != null || props['height'] != null) {
      child = SizedBox(
        width: props['width'] == null ? null : _dimension(props['width']),
        height: props['height'] == null ? null : _dimension(props['height']),
        child: child,
      );
    }

    if (props['aspectRatio'] != null) {
      final ratio = _dimension(props['aspectRatio']);

      if (ratio == 0)
        throw const FormatException('Expected positive aspect ratio');

      child = AspectRatio(aspectRatio: ratio, child: child);
    }

    if (tap != null && name != 'Button') {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: child,
      );
    }

    if (props['opacity'] != null) {
      final opacity = _dimension(props['opacity']);

      if (opacity > 1) throw const FormatException('Opacity exceeds one');

      child = Opacity(opacity: opacity, child: child);
    }

    if (props['margin'] != null) {
      child = Padding(padding: _insets(props['margin']), child: child);
    }

    if (props['onVisible'] != null || props['onHidden'] != null) {
      child = _Visibility(
        onVisible: props.action('onVisible'),
        onHidden: props.action('onHidden'),
        child: child,
      );
    }

    return child;
  }
}
