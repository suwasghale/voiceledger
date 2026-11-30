import 'package:material_ui/material_ui.dart';

/// Settings screen, opened from the app bar with a named route.
///
/// Phase 5 adds the real settings (budget, currency, theme, keywords…)
/// stored with SharedPreferences.
class SettingsScreen extends StatelessWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About VoiceLedger'),
            subtitle: const Text('Version, licences'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'VoiceLedger',
              applicationVersion: '1.0.0',
              applicationIcon: Image.asset(
                'assets/images/logo.png',
                width: 48,
                excludeFromSemantics: true,
              ),
              applicationLegalese:
                  'Spoken expense and bill-split tracker.\n'
                  'Font: Poppins (SIL Open Font License).',
            ),
          ),
        ],
      ),
    );
  }
}
