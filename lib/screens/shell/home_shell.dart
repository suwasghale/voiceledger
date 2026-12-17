import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/app_repositories.dart';
import '../../routes.dart';
import '../../utils/breakpoints.dart';
import '../../widgets/app_triggers.dart';
import '../../widgets/capture_sheet.dart';
import '../categories/categories_screen.dart';
import '../expense_form/open_expense_form.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../map/map_screen.dart';
import '../people/people_screen.dart' show PeopleScreen, addPersonWithDialog;
import '../reports_screen.dart';

/// One tab of the [HomeShell]: its label, icons and page.
class ShellDestination {
  /// Creates a tab description.
  const ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
  });

  /// Text under the icon and in the app bar.
  final String label;

  /// Icon when the tab is not selected (outlined style).
  final IconData icon;

  /// Icon when the tab is selected (filled style).
  final IconData selectedIcon;

  /// The screen shown for this tab.
  final Widget page;
}

/// The main screen: an app bar, the current tab, and tab navigation.
///
/// It is a [StatefulWidget] because it remembers *which tab is selected*
/// (`_selectedIndex`). Changing that number with [State.setState] tells
/// Flutter to rebuild the screen.
///
/// The layout adapts to the available width (see [Breakpoints]):
/// * phone portrait → [NavigationBar] at the bottom;
/// * phone landscape / tablet → [NavigationRail] on the left, which leaves
///   more vertical space for content.
class HomeShell extends StatefulWidget {
  /// Creates the main screen.
  const HomeShell({super.key});

  /// The five tabs, in order.
  static const List<ShellDestination> destinations = <ShellDestination>[
    ShellDestination(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
      page: HomeScreen(),
    ),
    ShellDestination(
      label: 'History',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
      page: HistoryScreen(),
    ),
    ShellDestination(
      label: 'Categories',
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
      page: CategoriesScreen(),
    ),
    ShellDestination(
      label: 'People',
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      page: PeopleScreen(),
    ),
    ShellDestination(
      label: 'Map',
      icon: Icons.map_outlined,
      selectedIcon: Icons.map,
      page: MapScreen(),
    ),
  ];

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// Index of the selected tab in [HomeShell.destinations].
  int _selectedIndex = 0;

  void _onDestinationSelected(int index) {
    // setState = "this value changed, please rebuild me".
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    const List<ShellDestination> tabs = HomeShell.destinations;

    // IndexedStack keeps every tab alive and only *shows* the selected one,
    // so a tab keeps its scroll position when you switch away and back.
    final Widget pages = IndexedStack(
      index: _selectedIndex,
      children: <Widget>[for (final ShellDestination tab in tabs) tab.page],
    );

    // AppTriggers: shake-to-log, notification taps, reminder sync.
    // LayoutBuilder tells us how much space we have, so we can choose a
    // phone or tablet layout.
    return AppTriggers(
      child: LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final ScreenSize size = Breakpoints.fromWidth(constraints.maxWidth);
        final bool useRail = size != ScreenSize.compact;

        return Scaffold(
          appBar: AppBar(
            title: Text(tabs[_selectedIndex].label),
            actions: <Widget>[
              if (_selectedIndex == 0 && context.read<AppRepositories>().database != null)
                IconButton(
                  tooltip: 'Reports & trips',
                  icon: const Icon(Icons.bar_chart),
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => const ReportsScreen()),
                  ),
                ),
              if (_selectedIndex == 0)
                IconButton(
                  tooltip: 'Quick add',
                  icon: const Icon(Icons.keyboard_outlined),
                  onPressed: () => unawaited(showCaptureSheet(context, voice: false)),
                ),
              if (_selectedIndex == 0)
                IconButton(
                  tooltip: 'Add expense with the form',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => unawaited(openAddExpense(context)),
                ),
              if (_selectedIndex == 3)
                IconButton(
                  tooltip: 'Add person',
                  icon: const Icon(Icons.person_add_alt),
                  onPressed: () => unawaited(addPersonWithDialog(context)),
                ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.pushNamed(context, Routes.settings),
              ),
            ],
          ),
          body: useRail
              ? Row(
                  children: <Widget>[
                    _ScrollableRail(
                      selectedIndex: _selectedIndex,
                      onSelected: _onDestinationSelected,
                      extended: size == ScreenSize.expanded,
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: pages),
                  ],
                )
              : pages,
          // The add button only makes sense on the Home tab.
          floatingActionButton: _selectedIndex == 0
              ? FloatingActionButton.extended(
                  onPressed: () => unawaited(showCaptureSheet(context)),
                  tooltip: 'Log an expense by voice',
                  icon: const Icon(Icons.mic),
                  label: const Text('Speak'),
                )
              : null,
          bottomNavigationBar: useRail
              ? null
              : NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _onDestinationSelected,
                  destinations: <Widget>[
                    for (final ShellDestination tab in tabs)
                      NavigationDestination(
                        icon: Icon(tab.icon),
                        selectedIcon: Icon(tab.selectedIcon),
                        label: tab.label,
                      ),
                  ],
                ),
        );
      },
      ),
    );
  }
}

/// A [NavigationRail] that can scroll when the screen is short.
///
/// A phone in landscape is only ~360 dp tall; five rail items plus the app
/// bar would not fit and Flutter would show an "overflow" stripe. Wrapping
/// the rail in a scroll view fixes that, and the [IntrinsicHeight] +
/// minimum height keep it full-height on tall screens.
class _ScrollableRail extends StatelessWidget {
  const _ScrollableRail({
    required this.selectedIndex,
    required this.onSelected,
    required this.extended,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Extended rails show the label next to the icon (wide tablets).
  final bool extended;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool short = constraints.maxHeight < Breakpoints.shortHeight;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: NavigationRail(
                selectedIndex: selectedIndex,
                onDestinationSelected: onSelected,
                extended: extended,
                // Labels under icons need extra height, so hide them when
                // the screen is short (they still exist for screen readers).
                labelType: extended || short
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                destinations: <NavigationRailDestination>[
                  for (final ShellDestination tab in HomeShell.destinations)
                    NavigationRailDestination(
                      icon: Icon(tab.icon),
                      selectedIcon: Icon(tab.selectedIcon),
                      label: Text(tab.label),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
