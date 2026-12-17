import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../models/parsed_expense.dart';
import '../parser/expense_parser.dart';
import '../providers/category_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/voice_controller.dart';
import '../services/location_service.dart';
import '../services/speech_service.dart';
import '../utils/location_capture.dart';
import '../utils/money_format.dart';
import 'mic_button.dart';
import 'parsed_expense_dialog.dart';
import 'parsed_preview_list.dart';

/// Opens the capture sheet – by voice (default) or by typing – and, when
/// expenses were saved, shows "Saved … Undo".
///
/// Also used by shake-to-log (Phase 9) and the home-screen widget (Phase 12).
Future<void> showCaptureSheet(BuildContext context, {bool voice = true}) async {
  final ExpenseProvider provider = context.read<ExpenseProvider>();
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

  final List<Expense>? saved = await showModalBottomSheet<List<Expense>>(
    context: context,
    isScrollControlled: true, // lets the sheet grow above the keyboard
    showDragHandle: true,
    builder: (_) => CaptureSheet(startWithVoice: voice),
  );
  if (saved == null || saved.isEmpty) return;

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          saved.length == 1
              ? 'Saved ${MoneyFormat.format(saved.single.amount)}'
              : 'Saved ${saved.length} expenses',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            for (final Expense e in saved) {
              unawaited(provider.delete(e));
            }
          },
        ),
      ),
    );
}

/// Speak (or type) a sentence → see the parsed expenses → fix → save.
///
/// The sheet owns the list of parsed expenses (state lifted up from the
/// preview cards) and a [VoiceController] for the microphone.
class CaptureSheet extends StatefulWidget {
  /// Creates the sheet; [startWithVoice] opens the microphone straight away.
  const CaptureSheet({this.startWithVoice = true, super.key});

  /// Voice first (true) or keyboard first (false).
  final bool startWithVoice;

  @override
  State<CaptureSheet> createState() => _CaptureSheetState();
}

class _CaptureSheetState extends State<CaptureSheet> {
  late final VoiceController _voice;
  late final LocationCapture _location;
  final TextEditingController _text = TextEditingController();
  late bool _typing = !widget.startWithVoice;
  List<ParsedExpense> _items = const <ParsedExpense>[];
  bool _saving = false;
  VoicePhase _lastPhase = VoicePhase.idle;

  @override
  void initState() {
    super.initState();
    final SettingsProvider settings = context.read<SettingsProvider>();
    _voice = VoiceController(
      context.read<SpeechService>(),
      localeTag: settings.speechLocale,
    )..addListener(_onVoiceChanged);
    // Start the GPS lookup now; it is usually ready by the time you save.
    _location = LocationCapture(
      context.read<LocationService>(),
      enabled: settings.saveLocation,
    );
    if (!_typing) {
      // Start after the first frame, when the sheet is on screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_voice.start());
      });
    }
  }

  @override
  void dispose() {
    _voice
      ..removeListener(_onVoiceChanged)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  void _onVoiceChanged() {
    final VoicePhase phase = _voice.phase;
    if (phase != _lastPhase) {
      // A light tap you can feel: "I'm listening".
      if (phase == VoicePhase.listening) {
        unawaited(HapticFeedback.lightImpact());
      }
      _lastPhase = phase;
    }
    // Parse the live text while talking, so cards appear as you speak.
    if (phase == VoicePhase.listening || phase == VoicePhase.done) {
      _items = _parse(_voice.text);
      _text.text = _voice.text; // ready if the user switches to typing
    }
    setState(() {});
  }

  List<ParsedExpense> _parse(String sentence) {
    final ExpenseProvider expenses = context.read<ExpenseProvider>();
    if (!context.read<CategoryProvider>().isLoaded) return const [];
    return ExpenseParser(
      categories: context.read<CategoryProvider>().categories,
      currency: expenses.currency,
      clock: expenses.clock,
    ).parse(sentence);
  }

  Future<void> _toggleMic() async {
    if (_voice.isActive) {
      await _voice.stop(); // final result follows as an event
    } else {
      setState(() => _typing = false);
      await _voice.start();
    }
  }

  Future<void> _switchToTyping() async {
    await _voice.cancel();
    setState(() => _typing = true);
  }

  void _remove(int index) =>
      setState(() => _items = <ParsedExpense>[..._items]..removeAt(index));

  Future<void> _edit(int index) async {
    final ParsedExpense? fixed = await showParsedExpenseDialog(
      context,
      item: _items[index],
      categories: context.read<CategoryProvider>().categories,
    );
    if (fixed == null) return;
    setState(() => _items = <ParsedExpense>[..._items]..[index] = fixed);
  }

  Future<void> _save() async {
    if (_items.isEmpty || _saving) return;
    setState(() => _saving = true);
    final ExpenseProvider provider = context.read<ExpenseProvider>();
    final NavigatorState navigator = Navigator.of(context);
    await _voice.cancel();
    final GeoPoint? at = await _location.result();
    final List<Expense> saved = await provider.addParsed(_items, at: at);
    // A firmer buzz: "saved". No permission needed for haptics.
    // Not awaited: a vibration must never delay closing the sheet.
    unawaited(HapticFeedback.mediumImpact());
    navigator.pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('What did you spend?', style: text.titleLarge),
            const SizedBox(height: 8),
            if (_typing) ..._typingInput() else ..._voiceInput(text, colors),
            const SizedBox(height: 8),
            ParsedPreviewList(items: _items, onRemove: _remove, onEdit: _edit),
            if (_items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Tap an expense to fix it.',
                  style: text.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _items.isEmpty || _saving
                  ? null
                  : () => unawaited(_save()),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(
                _items.length > 1 ? 'Save ${_items.length} expenses' : 'Save',
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _voiceInput(TextTheme text, ColorScheme colors) {
    final VoicePhase phase = _voice.phase;
    final String heard = _voice.text;
    final String status = switch (phase) {
      VoicePhase.idle => 'Tap the mic and say what you spent.',
      VoicePhase.starting => 'Opening the microphone…',
      VoicePhase.listening when heard.isEmpty =>
        'Listening… e.g. "Paid 850 for lunch, split with Aarav"',
      VoicePhase.listening => heard,
      VoicePhase.done => '"$heard"',
      VoicePhase.failed => _voice.errorMessage ?? 'Something went wrong.',
    };
    return <Widget>[
      Center(
        child: MicButton(
          listening: phase == VoicePhase.listening,
          level: _voice.level,
          onPressed: phase == VoicePhase.starting
              ? null
              : () => unawaited(_toggleMic()),
        ),
      ),
      // Live text: announced by screen readers as it changes.
      Semantics(
        liveRegion: true,
        child: Text(
          status,
          textAlign: TextAlign.center,
          style:
              (phase == VoicePhase.listening && heard.isNotEmpty) ||
                  phase == VoicePhase.done
              ? text.titleMedium?.copyWith(fontStyle: FontStyle.italic)
              : text.bodyMedium?.copyWith(
                  color: phase == VoicePhase.failed ? colors.error : null,
                ),
        ),
      ),
      if (_voice.permissionDenied)
        TextButton.icon(
          onPressed: () => unawaited(_voice.openAppSettings()),
          icon: const Icon(Icons.settings),
          label: const Text('Allow microphone in Settings'),
        ),
      TextButton.icon(
        onPressed: () => unawaited(_switchToTyping()),
        icon: const Icon(Icons.keyboard_outlined),
        label: const Text('Type instead'),
      ),
    ];
  }

  List<Widget> _typingInput() {
    final bool unclear = _text.text.trim().isNotEmpty && _items.isEmpty;
    return <Widget>[
      TextField(
        controller: _text,
        autofocus: true,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onChanged: (String v) => setState(() => _items = _parse(v)),
        onSubmitted: (_) => unawaited(_save()),
        decoration: InputDecoration(
          hintText: context.read<SettingsProvider>().speechLocale == 'ne-NP'
              ? 'चिया ५० अनि पेट्रोल ५००'
              : 'Paid 850 for lunch, split with Aarav',
          prefixIcon: const Icon(Icons.edit_note),
          errorText: unclear ? 'No amount found yet' : null,
          suffixIcon: IconButton(
            tooltip: 'Speak instead',
            icon: const Icon(Icons.mic_none),
            onPressed: () => unawaited(_toggleMic()),
          ),
        ),
      ),
      if (_text.text.isEmpty)
        Wrap(
          spacing: 8,
          children: [
            for (final example in [
              'Tea 50 and petrol 500',
              'चिया ५० अनि पेट्रोल ५००',
              'chiya pachas',
            ])
              ActionChip(
                label: Text(example),
                onPressed: () {
                  _text.text = example;
                  setState(() => _items = _parse(example));
                },
              ),
          ],
        ),
    ];
  }
}
