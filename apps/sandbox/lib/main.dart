import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sdui/flutter_sdui.dart';
import 'package:sandboxed/sandboxed.dart' as sb;

import 'custom_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final plans = await rootBundle.loadString('assets/plans.sdui');
  final sources = {
    'Plans': plans,
    'Bindings and widget arguments': await rootBundle.loadString(
      'assets/bindings.sdui',
    ),
    'Styling and layout': await rootBundle.loadString('assets/styles.sdui'),
    'Counter': await rootBundle.loadString('assets/counter.sdui'),
    'Custom widget': await rootBundle.loadString('assets/lessons.sdui'),
    'Playground': plans,
  };

  runApp(
    sb.Sandboxed(
      title: const Text('Flutter SDUI'),
      brandColor: Colors.blue,
      components: [stories('Widgets', sources)],
    ),
  );
}

sb.Component stories(String name, Map<String, String> sources) => sb.Component(
  meta: sb.Meta<SduiView>(name: name),
  stories: [
    for (final entry in sources.entries)
      sb.Story(
        name: entry.key,
        builder: (_, _) =>
            Playground(entry.value, key: ValueKey((name, entry.key))),
      ),
  ],
);

class Playground extends StatefulWidget {
  const Playground(this.source, {super.key});

  final String source;

  @override
  State<Playground> createState() => _PlaygroundState();
}

class _PlaygroundState extends State<Playground> {
  late final editor = TextEditingController(text: widget.source);
  late SduiProgram program = SduiProgram.compile(widget.source);
  String? error;

  @override
  void dispose() {
    editor.dispose();
    super.dispose();
  }

  void reset() {
    editor.text = widget.source;
    update(widget.source);
  }

  void update(String source) {
    setState(() {
      try {
        program = SduiProgram.compile(source);
        error = null;
      } on FormatException catch (e) {
        error = e.toString();
      }
    });
  }

  @override
  Widget build(BuildContext context) => Material(
    child: LayoutBuilder(
      builder: (context, size) => Flex(
        direction: size.maxWidth > 700 ? Axis.horizontal : Axis.vertical,
        children: [
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    const SizedBox(width: 12),
                    Text(
                      'Program',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Reset program',
                      icon: const Icon(Icons.restore),
                      onPressed: reset,
                    ),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: editor,
                    expands: true,
                    maxLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    autocorrect: false,
                    enableSuggestions: false,
                    smartQuotesType: SmartQuotesType.disabled,
                    smartDashesType: SmartDashesType.disabled,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                    ),
                    onChanged: update,
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.all(16),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: error != null
                ? SingleChildScrollView(child: SelectableText(error!))
                : SduiView(program: program, widgets: customWidgets),
          ),
        ],
      ),
    ),
  );
}
