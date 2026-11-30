import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';

/// Material vs Cupertino: the same small "split a bill" form built twice,
/// once with Material widgets (Android look) and once with Cupertino
/// widgets (iOS look). The choice is saved in Settings.
///
/// | Purpose      | Material              | Cupertino                    |
/// |--------------|-----------------------|------------------------------|
/// | text input   | `TextField`           | `CupertinoTextField`         |
/// | on/off       | `Switch`              | `CupertinoSwitch`            |
/// | range        | `Slider`              | `CupertinoSlider`            |
/// | button       | `FilledButton`        | `CupertinoButton.filled`     |
/// | dialog       | `AlertDialog`         | `CupertinoAlertDialog`       |
/// | spinner      | `CircularProgressIndicator` | `CupertinoActivityIndicator` |
class StyleDemoScreen extends StatelessWidget {
  /// Creates the demo screen.
  const StyleDemoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsProvider settings = context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Material vs Cupertino')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<UiStyle>(
              segments: const <ButtonSegment<UiStyle>>[
                ButtonSegment<UiStyle>(
                  value: UiStyle.material,
                  label: Text('Material'),
                  icon: Icon(Icons.android),
                ),
                ButtonSegment<UiStyle>(
                  value: UiStyle.cupertino,
                  label: Text('Cupertino'),
                  icon: Icon(Icons.phone_iphone),
                ),
              ],
              selected: <UiStyle>{settings.uiStyle},
              onSelectionChanged: (Set<UiStyle> v) =>
                  unawaited(settings.setUiStyle(v.first)),
            ),
          ),
          Expanded(
            // Implicit animation: cross-fade when the style changes.
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: settings.uiStyle == UiStyle.material
                  ? const _MaterialDemo(key: ValueKey<String>('material'))
                  : const _CupertinoDemo(key: ValueKey<String>('cupertino')),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared state of both demos: the values of the little form.
mixin _DemoState<T extends StatefulWidget> on State<T> {
  final TextEditingController amount = TextEditingController(text: '850');
  bool split = true;
  double tipPercent = 10;

  /// "Rs 850 + 10% tip = Rs 935, your half Rs 467.50"
  String get summary {
    final double base = double.tryParse(amount.text) ?? 0;
    final double total = base * (1 + tipPercent / 100);
    final double mine = split ? total / 2 : total;
    return 'Total Rs ${total.toStringAsFixed(2)} · '
        'you pay Rs ${mine.toStringAsFixed(2)}';
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }
}

class _MaterialDemo extends StatefulWidget {
  const _MaterialDemo({super.key});

  @override
  State<_MaterialDemo> createState() => _MaterialDemoState();
}

class _MaterialDemoState extends State<_MaterialDemo>
    with _DemoState<_MaterialDemo> {
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Bill amount',
            prefixText: 'Rs ',
          ),
          onChanged: (_) => setState(() {}),
        ),
        SwitchListTile(
          title: const Text('Split with a friend'),
          value: split,
          onChanged: (bool v) => setState(() => split = v),
        ),
        Text('Tip: ${tipPercent.round()}%'),
        Slider(
          value: tipPercent,
          max: 25,
          divisions: 5,
          label: '${tipPercent.round()}%',
          onChanged: (double v) => setState(() => tipPercent = v),
        ),
        const SizedBox(height: 8),
        Text(summary, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => unawaited(
            showDialog<void>(
              context: context,
              builder: (BuildContext context) => AlertDialog(
                title: const Text('Material dialog'),
                content: Text(summary),
                actions: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('OK'),
                  ),
                ],
              ),
            ),
          ),
          child: const Text('Show dialog'),
        ),
        const SizedBox(height: 24),
        const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}

class _CupertinoDemo extends StatefulWidget {
  const _CupertinoDemo({super.key});

  @override
  State<_CupertinoDemo> createState() => _CupertinoDemoState();
}

class _CupertinoDemoState extends State<_CupertinoDemo>
    with _DemoState<_CupertinoDemo> {
  @override
  Widget build(BuildContext context) {
    // CupertinoTheme gives the iOS widgets their colours and fonts.
    return CupertinoTheme(
      data: CupertinoThemeData(
        brightness: Theme.of(context).brightness,
        primaryColor: CupertinoColors.activeGreen,
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          CupertinoTextField(
            controller: amount,
            keyboardType: TextInputType.number,
            prefix: const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Text('Rs'),
            ),
            placeholder: 'Bill amount',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              const Expanded(child: Text('Split with a friend')),
              CupertinoSwitch(
                value: split,
                onChanged: (bool v) => setState(() => split = v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Tip: ${tipPercent.round()}%'),
          CupertinoSlider(
            value: tipPercent,
            max: 25,
            divisions: 5,
            onChanged: (double v) => setState(() => tipPercent = v),
          ),
          const SizedBox(height: 8),
          Text(summary, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          CupertinoButton.filled(
            onPressed: () => unawaited(
              showCupertinoDialog<void>(
                context: context,
                builder: (BuildContext context) => CupertinoAlertDialog(
                  title: const Text('Cupertino dialog'),
                  content: Text(summary),
                  actions: <Widget>[
                    CupertinoDialogAction(
                      isDefaultAction: true,
                      onPressed: () => Navigator.pop(context),
                      child: const Text('OK'),
                    ),
                  ],
                ),
              ),
            ),
            child: const Text('Show dialog'),
          ),
          const SizedBox(height: 24),
          const CupertinoActivityIndicator(radius: 14),
        ],
      ),
    );
  }
}
