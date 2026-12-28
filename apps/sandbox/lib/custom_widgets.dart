import 'package:flutter/material.dart';
import 'package:flutter_sdui/flutter_sdui.dart';

final customWidgets = {
  'Lesson': SduiWidget(
    positional: const ['title'],
    required: {'title': SduiType.string, 'minutes': SduiType.integer},
    optional: {'onTap': SduiType.action},
    builder: (context, props, children) => ListTile(
      leading: const Icon(Icons.play_circle_outline),
      title: Text(props.string("title")),
      trailing: Text('${props.integer('minutes')} min'),
      onTap: props.action("onTap"),
    ),
  ),
};
