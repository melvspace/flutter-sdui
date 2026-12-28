part of '../flutter_sdui.dart';

class _Input extends StatefulWidget {
  const _Input(this.props);

  final SduiProps props;

  @override
  State<_Input> createState() => _InputState();
}

class _InputState extends State<_Input> {
  late final controller = TextEditingController(
    text: widget.props.string('value'),
  );

  @override
  void didUpdateWidget(_Input oldWidget) {
    super.didUpdateWidget(oldWidget);
    final text = widget.props.string('value');

    if (text != controller.text) {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final props = widget.props;

    return TextField(
      controller: controller,
      onChanged: props.changed('onChanged'),
      onSubmitted: props.changed('onSubmitted'),
      enabled: props['enabled'] != false,
      readOnly: props['onChanged'] == null,
      maxLines: _positive(props['maxLines']),
      decoration: InputDecoration(
        labelText: props['label'] as String?,
        hintText: props['placeholder'] as String?,
        errorText: props['error'] as String?,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

Widget _button(SduiProps props, List<Widget> children) {
  final loading = props['loading'] == true;
  final tap = loading || props['enabled'] == false
      ? null
      : props.action('onTap');
  final label = props['value'] as String?;

  if ((label == null) == children.isEmpty) {
    throw const FormatException('Button expects a label or children');
  }

  final child = loading
      ? const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : label == null
      ? _group(children)
      : Text(label);

  return switch (props['variant']) {
    'outlined' => OutlinedButton(onPressed: tap, child: child),
    'text' => TextButton(onPressed: tap, child: child),
    'tonal' => FilledButton.tonal(onPressed: tap, child: child),
    _ => FilledButton(onPressed: tap, child: child),
  };
}

Widget _image(SduiProps props) {
  final src = props.string('value');
  final uri = Uri.parse(src);
  final ImageProvider provider;

  if (uri.hasScheme) {
    if (uri.scheme != 'https' || !props.host.imageHosts.contains(uri.host)) {
      throw FormatException('Image host is not enabled: ${uri.host}');
    }

    provider = NetworkImage(src);
  } else {
    provider = AssetImage(src);
  }

  final placeholder = props['placeholder'] == null
      ? const SizedBox.shrink()
      : props.widget('placeholder');
  final fallback = props['fallback'] == null
      ? const Icon(Icons.broken_image_outlined)
      : props.widget('fallback');

  return Image(
    image: provider,
    semanticLabel: props['label'] as String?,
    fit: BoxFit.values.byName(props['fit'] as String? ?? 'contain'),
    frameBuilder: (_, child, frame, sync) =>
        sync || frame != null ? child : placeholder,
    errorBuilder: (_, _, _) => fallback,
  );
}

class _Visibility extends StatefulWidget {
  const _Visibility({required this.child, this.onVisible, this.onHidden});

  final Widget child;
  final VoidCallback? onVisible;
  final VoidCallback? onHidden;

  @override
  State<_Visibility> createState() => _VisibilityState();
}

class _VisibilityState extends State<_Visibility> {
  final detector = UniqueKey();
  bool visible = false;

  @override
  Widget build(BuildContext context) => VisibilityDetector(
    key: detector,
    onVisibilityChanged: (info) {
      final next = info.visibleFraction > 0;

      if (!mounted || visible == next) return;

      visible = next;
      (visible ? widget.onVisible : widget.onHidden)?.call();
    },
    child: widget.child,
  );
}

class _TimerWidget extends StatefulWidget {
  const _TimerWidget(this.props);

  final SduiProps props;

  @override
  State<_TimerWidget> createState() => _TimerState();
}

class _TimerState extends State<_TimerWidget> {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  void didUpdateWidget(_TimerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (const [
      'milliseconds',
      'repeat',
      'enabled',
    ].any((key) => widget.props[key] != oldWidget.props[key])) {
      start();
    }
  }

  void start() {
    timer?.cancel();

    if (widget.props['enabled'] == false) return;

    final duration = Duration(
      milliseconds: widget.props.integer('milliseconds'),
    );

    void tick() => widget.props.action('onTick')?.call();

    timer = widget.props['repeat'] == true
        ? Timer.periodic(duration, (_) => tick())
        : Timer(duration, tick);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
