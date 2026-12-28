<img src="assets/icon.svg" width="64" height="64" alt="">

# Flutter SDUI

Build interactive Flutter interfaces with Dart-inspired markup. Ship a `.sdui` file with your app or serve it over HTTPS from S3, a CDN, or any static host. The app compiles the file on the device and renders Flutter widgets.

```dart
widget Counter {
  state int count = 0
  final total = count * 5

  Column(padding: 24, spacing: 16) {
    Text('Tickets: ${count}', style: .headline)
    Text('Total: €${total}')

    Row(spacing: 8) {
      Button('Add') { count++ }

      if (count > 0) {
        Button('Remove') { count-- }
      }
    }
  }
}
```

Tapping **Add** updates the total and reveals **Remove**. Both interactions run locally. The server only needs to deliver the file.

## Try it in the sandbox

The workspace uses Flutter 3.47 or newer with Dart 3.13 or newer. From the repository root, run the [Sandboxed](https://sboxed.com/) app in Chrome.

```sh
flutter pub get
cd apps/sandbox
flutter run -d chrome
```

Open **Widgets → Counter** and change the ticket price in the editor. The preview updates as you type. Use **Reset program** to restore the original source.

| Example | What to try |
| --- | --- |
| [Plans](apps/sandbox/assets/plans.sdui) | Select a plan and toggle the benefits list. |
| [Bindings and widget arguments](apps/sandbox/assets/bindings.sdui) | Edit a name with `Input.bind(name)` and pass a `Row` as a section heading. |
| [Styling and layout](apps/sandbox/assets/styles.sdui) | Change the gradient, corner radii, and responsive text size. |
| [Custom widget](apps/sandbox/assets/lessons.sdui) | Tap a `Lesson` and inspect its [Flutter implementation](apps/sandbox/lib/custom_widgets.dart). |

## Embed a widget in your app

The packages are developed together in this workspace. For a separate Flutter app, clone this repository next to the app directory. Merge the following entries into the app's `pubspec.yaml` so both packages resolve from the same checkout.

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_sdui:
    path: ../flutter-sdui/packages/flutter_sdui

dependency_overrides:
  sdui_core:
    path: ../flutter-sdui/packages/sdui_core

flutter:
  uses-material-design: true
  assets:
    - assets/counter.sdui
```

Copy [counter.sdui](apps/sandbox/assets/counter.sdui) to `assets/counter.sdui` in your app, run `flutter pub get`, and use this entry point in `lib/main.dart`.

```dart
import 'package:flutter/material.dart';
import 'package:flutter_sdui/flutter_sdui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final program = await SduiLoader.asset('assets/counter.sdui');

  runApp(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(child: SduiView(program: program)),
      ),
    ),
  );
}
```

Keep the compiled program outside `build()`. Each `SduiView` owns its state. Reusing the program preserves state across rebuilds, and replacing it starts a fresh session.

### Load from a static host

Upload the same UTF-8 file and replace the asset load with a direct HTTPS URL.

```dart
final program = await SduiLoader.network(
  Uri.parse('https://example.com/widgets/counter.sdui'),
);
```

The loader expects HTTP 200, disables redirects, limits downloads to 256 KiB, and times out after 15 seconds. Handle loading and compilation failures in the app, for example by falling back to the bundled asset. If you already have the source string, use `SduiProgram.compile(source)`.

## Connect markup to Flutter

A file declares one root `widget` and can define reusable `component`s before it. Use `Widget` for one widget argument and `Widgets` for a block of children.

```dart
component Section(Widget heading, Widgets children) {
  Column(spacing: 12) {
    heading
    children
  }
}

widget Profile {
  state String name = data.name

  Section(heading: Text('Profile', style: .title)) {
    Input.bind(name, label: 'Display name')

    Button('Save', enabled: name.trim().isNotEmpty) {
      saveName(name.trim())
    }
  }
}
```

Flutter supplies the initial data and registers the actions the program can call. For the profile above, pass a `saveName` callback from your app.

```dart
Widget profile(SduiProgram program, ValueChanged<String> saveName) {
  return SduiView(
    program: program,
    data: const {'name': 'Ada'},
    actions: {
      'saveName': (args) => saveName(args.single as String),
    },
  );
}
```

The language supports a limited set of expressions and actions. It cannot execute arbitrary Dart. The host controls the following extensions through `SduiView`.

| Parameter | Purpose |
| --- | --- |
| `widgets` | Register Flutter builders with typed properties, defaults, and callbacks. |
| `actions`, `asyncActions` | Expose app operations such as navigation or saving a form. Use `await` for async actions. |
| `functions` | Provide pure functions for expressions, such as currency formatting. |
| `colors`, `textStyles`, `icons` | Resolve design tokens using the app's design system. |
| `imageHosts` | Allow specific HTTPS hosts for network images. The default set is empty. |

## Development

- [sdui_core](packages/sdui_core) contains the pure Dart parser, compiler, and runtime.
- [flutter_sdui](packages/flutter_sdui) provides the loaders, renderer, and widget schemas.
- [sandbox](apps/sandbox) contains the editable stories and integration tests.

Run the checks from the repository root.

```sh
flutter analyze
(cd packages/sdui_core && dart test)
(cd packages/flutter_sdui && flutter test)
(cd apps/sandbox && flutter test)
```

## License

MIT
