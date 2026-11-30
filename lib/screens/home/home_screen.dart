import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';

/// Home dashboard tab.
///
/// Phase 1 shows the layout only. Phase 4 replaces the banner number with
/// the animated "Safe to spend" ring and fills "Today" with real expenses.
class HomeScreen extends StatelessWidget {
  /// Creates the home tab.
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const SafeToSpendBanner(),
        const SizedBox(height: 24),
        Text('Today', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const EmptyState(
          title: 'No expenses yet',
          message: 'Soon you can tap the mic and say\n'
              '"Paid 850 for lunch, split with Aarav".',
        ),
      ],
    );
  }
}

/// The coloured card at the top of the dashboard.
///
/// Demonstrates [Container] decoration (gradient + rounded corners),
/// [Stack] with [Positioned] for overlapping layers, and [Row]/[Column]
/// with alignment.
class SafeToSpendBanner extends StatelessWidget {
  /// Creates the banner.
  const SafeToSpendBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    return Semantics(
      label: 'Safe to spend today: not set yet',
      child: Container(
        // A *minimum* height, not a fixed one: with large system font sizes
        // the text needs more room, and a fixed height would overflow.
        constraints: const BoxConstraints(minHeight: 140),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          gradient: const LinearGradient(
            colors: <Color>[AppTheme.brandGreen, Color(0xFF0E5A6E)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        // Stack paints its children on top of each other, first = bottom.
        child: Stack(
          children: <Widget>[
            // Decorative circle, partly outside the card (clipped).
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Safe to spend today',
                          style: text.titleSmall?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Rs —',
                          style: text.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Set a monthly budget to start',
                          style: text.bodySmall?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Image.asset(
                    'assets/images/logo.png',
                    width: 64,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
