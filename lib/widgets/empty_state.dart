import 'package:material_ui/material_ui.dart';

/// A friendly "nothing here yet" message with an illustration.
///
/// Reused by every list screen. It shows how a small [StatelessWidget]
/// combines [Column], [Image], [Text], [Padding] and [Center].
class EmptyState extends StatelessWidget {
  /// Creates an empty-state message.
  ///
  /// Shows the receipt illustration from `assets/images/` unless an [icon]
  /// is given.
  const EmptyState({
    required this.title,
    required this.message,
    this.icon,
    super.key,
  });

  /// Short bold headline, e.g. "No expenses yet".
  final String title;

  /// One or two sentences that explain what to do next.
  final String message;

  /// Optional icon used instead of the illustration.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Center(
      // SingleChildScrollView avoids overflow on short landscape screens.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon == null)
              // Flutter loads 1x, 2.0x or 3.0x of this file automatically.
              Image.asset(
                'assets/images/empty_receipt.png',
                width: 180,
                semanticLabel: 'Empty receipt illustration',
              )
            else
              Icon(icon, size: 72, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              title,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
