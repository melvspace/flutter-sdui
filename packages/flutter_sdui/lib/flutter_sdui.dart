library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:sdui_core/sdui_core.dart';
import 'package:visibility_detector/visibility_detector.dart';

export 'package:sdui_core/sdui_core.dart';

part 'src/widgets.dart';
part 'src/controls.dart';
part 'src/styles.dart';
part 'src/schema.dart';

typedef SduiBuilder = Widget Function(
  BuildContext context,
  SduiProps properties,
  List<Widget> children,
);

abstract final class SduiLoader {
  static Future<SduiProgram> asset(String path) async =>
      SduiProgram.compile(await rootBundle.loadString(path));

  static Future<SduiProgram> network(Uri url, {http.Client? client}) async {
    if (url.scheme != "https" || url.host.isEmpty) {
      throw ArgumentError("Expected an HTTPS URL");
    }

    final transport = client ?? http.Client();

    Future<SduiProgram> fetch() async {
      final request = http.Request("GET", url)..followRedirects = false;
      final response = await transport.send(request);
      final bytes = <int>[];

      await for (final chunk in response.stream) {
        if (response.statusCode != 200) break;
        if (bytes.length + chunk.length > 262144) {
          throw FormatException("Source exceeds 256 KiB");
        }

        bytes.addAll(chunk);
      }

      if (response.statusCode != 200) {
        throw http.ClientException("HTTP ${response.statusCode}", url);
      }

      return SduiProgram.compile(utf8.decode(bytes));
    }

    try {
      return await fetch().timeout(const Duration(seconds: 15));
    } finally {
      if (client == null) transport.close();
    }
  }
}

class SduiView extends StatefulWidget {
  const SduiView({
    super.key,
    required this.program,
    this.data = const {},
    this.actions = const {},
    this.asyncActions = const {},
    this.functions = const {},
    this.app = const {},
    this.colors = const {},
    this.textStyles = const {},
    this.icons = const {},
    this.imageHosts = const {},
    this.widgets = const {},
    this.errorBuilder,
  });

  final SduiProgram program;
  final Map<String, Object?> data;
  final Map<String, SduiAction> actions;
  final Map<String, SduiAsyncAction> asyncActions;
  final Map<String, SduiFunction> functions;
  final Map<String, Object?> app;
  final Map<String, Color> colors;
  final Map<String, TextStyle> textStyles;
  final Map<String, IconData> icons;
  final Set<String> imageHosts;
  final Map<String, SduiWidget> widgets;
  final Widget Function(Object error)? errorBuilder;

  @override
  State<SduiView> createState() => _ViewState();
}

class _ViewState extends State<SduiView> {
  late SduiSession session = createSession();
  Object? failure;

  SduiSession createSession() => SduiSession(
    widget.program,
    onChanged: () => setState(() {}),
    onError: (error) => setState(() => failure = error),
  );

  @override
  void didUpdateWidget(SduiView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.program != oldWidget.program) {
      session.dispose();
      session = createSession();
      failure = null;
    }
  }

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  Widget render(SduiNode node) {
    final schema = widget.widgets[node.name] ?? standardWidgets[node.name];

    if (schema == null) throw FormatException('Unknown widget "${node.name}"');

    final props = SduiProps._(schema.validate(node), render, widget);
    final child = schema.builder(
      context,
      props,
      node.children.map(render).toList(),
    );

    return node.key == null
        ? child
        : KeyedSubtree(key: ValueKey(node.key), child: child);
  }

  @override
  Widget build(BuildContext context) {
    Widget error(Object e) => widget.errorBuilder?.call(e) ?? Text('$e');

    if (failure case final Object e) return error(e);

    try {
      final theme = Theme.of(context);
      final size = MediaQuery.sizeOf(context);
      final padding = MediaQuery.paddingOf(context);
      final nodes = session.render(
        data: widget.data,
        actions: widget.actions,
        asyncActions: widget.asyncActions,
        functions: widget.functions,
        deferCommit: true,
        environment: {
          'media': {
            'width': size.width,
            'height': size.height,
            'orientation': size.width > size.height ? 'landscape' : 'portrait',
            'padding': {
              'top': padding.top,
              'bottom': padding.bottom,
              'left': padding.left,
              'right': padding.right,
            },
          },
          'theme': {
            'brightness': theme.brightness.name,
            'dark': theme.brightness == Brightness.dark,
          },
          'app': {
            'platform': theme.platform.name,
            'locale': Localizations.maybeLocaleOf(context)?.toLanguageTag(),
            ...widget.app,
          },
        },
      );
      final current = session;
      final output = _group(nodes.map(render).toList());

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && session == current) current.commit();
      });

      return KeyedSubtree(key: ObjectKey(current), child: output);
    } on Object catch (e) {
      return error(e);
    }
  }
}
