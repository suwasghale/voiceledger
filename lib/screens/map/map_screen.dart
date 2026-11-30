import 'dart:async';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/app_repositories.dart';
import '../../data/expense_query.dart';
import '../../models/expense.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../routes.dart';
import '../../services/map_service.dart';
import '../../utils/breakpoints.dart';
import '../../utils/category_style.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_format.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/expense_tile.dart';
import '../../widgets/offline_map.dart';
import '../expense_detail/expense_detail_screen.dart';

/// Which expenses the map shows.
enum MapPeriod {
  /// This calendar month.
  month('This month'),

  /// Everything.
  all('All time');

  const MapPeriod(this.label);

  /// Text on the toggle.
  final String label;
}

/// What the map needs, loaded together.
typedef _MapData = ({bool googleMaps, List<Expense> expenses});

/// Map tab: where you spent money, one pin per expense saved with a
/// location.
///
/// * With a Google Maps key (in `android/local.properties`) it shows a
///   real [GoogleMap] with coloured markers.
/// * Without one it shows VoiceLedger's own [OfflineMap], plus an
///   "Open in Maps app" button that hands the place to any installed maps
///   app through our platform channel.
class MapScreen extends StatefulWidget {
  /// Creates the map tab.
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapPeriod _period = MapPeriod.month;
  int? _selectedId;

  late final Future<bool> _hasKey;
  Future<_MapData>? _future;
  int _loadedRevision = -1;
  MapPeriod? _loadedPeriod;

  @override
  void initState() {
    super.initState();
    // Asked once: the key cannot change while the app runs.
    _hasKey = context.read<MapService>().hasGoogleMapsKey();
  }

  Future<_MapData> _load() async {
    final AppRepositories repos = context.read<AppRepositories>();
    final DateTime now = context.read<ExpenseProvider>().clock();
    final bool month = _period == MapPeriod.month;
    final List<Expense> all = await repos.expenses.list(
      ExpenseQuery(
        from: month ? CalendarUtils.startOfMonth(now) : null,
        to: month ? CalendarUtils.endOfMonth(now) : null,
      ),
    );
    return (
      googleMaps: await _hasKey,
      expenses: <Expense>[
        for (final Expense e in all)
          if (e.hasLocation) e,
      ],
    );
  }

  void _select(int id) => setState(() => _selectedId = id);

  @override
  Widget build(BuildContext context) {
    // Reload when an expense changes or the period toggle moves.
    final int revision = context.watch<ExpenseProvider>().revision;
    if (revision != _loadedRevision || _period != _loadedPeriod) {
      _loadedRevision = revision;
      _loadedPeriod = _period;
      _future = _load();
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SegmentedButton<MapPeriod>(
            segments: <ButtonSegment<MapPeriod>>[
              for (final MapPeriod p in MapPeriod.values)
                ButtonSegment<MapPeriod>(value: p, label: Text(p.label)),
            ],
            selected: <MapPeriod>{_period},
            onSelectionChanged: (Set<MapPeriod> s) => setState(() {
              _period = s.first;
              _selectedId = null;
            }),
          ),
        ),
        Expanded(
          child: FutureBuilder<_MapData>(
            future: _future,
            builder: (BuildContext context, AsyncSnapshot<_MapData> snap) {
              if (snap.hasError) {
                return const Center(child: Text('Could not load the map.'));
              }
              final _MapData? data = snap.data;
              if (data == null) {
                return const Center(
                  child: CircularProgressIndicator(semanticsLabel: 'Loading'),
                );
              }
              if (data.expenses.isEmpty) {
                return EmptyState(
                  icon: Icons.location_off_outlined,
                  title: _period == MapPeriod.month
                      ? 'No places this month'
                      : 'No places yet',
                  message:
                      'Turn on "Save location with expenses" in Settings '
                      'and new expenses will appear here as coloured dots.',
                );
              }
              return _MapBody(
                data: data,
                selectedId: _selectedId,
                onSelect: _select,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MapBody extends StatelessWidget {
  const _MapBody({
    required this.data,
    required this.selectedId,
    required this.onSelect,
  });

  final _MapData data;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final CategoryProvider categories = context.watch<CategoryProvider>();
    final List<Expense> expenses = data.expenses;
    Color colorOf(Expense e) =>
        CategoryStyle.color(categories.byId(e.categoryId));

    final Widget map = data.googleMaps
        ? GoogleSpendingMap(
            expenses: expenses,
            colorOf: colorOf,
            onSelect: onSelect,
          )
        : OfflineMap(
            dots: <MapDot>[
              for (final Expense e in expenses)
                (
                  id: e.id!,
                  lat: e.lat!,
                  lng: e.lng!,
                  weight: e.amount.minor.toDouble(),
                  color: colorOf(e),
                ),
            ],
            selectedId: selectedId,
            onSelect: onSelect,
          );

    Expense? selected;
    for (final Expense e in expenses) {
      if (e.id == selectedId) selected = e;
    }

    final Widget list = Column(
      children: <Widget>[
        if (!data.googleMaps) const _OfflineNote(),
        if (selected != null) _SelectedBar(expense: selected),
        Expanded(
          child: ListView.builder(
            itemCount: expenses.length,
            itemBuilder: (BuildContext context, int i) {
              final Expense e = expenses[i];
              return ExpenseTile(
                expense: e,
                category: categories.byId(e.categoryId),
                showDate: true,
                selected: e.id == selectedId,
                onTap: () => onSelect(e.id!),
              );
            },
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Tablet / landscape: map on the left, list on the right.
        if (constraints.maxWidth >= Breakpoints.medium) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(child: map),
              const VerticalDivider(width: 1),
              SizedBox(width: 360, child: list),
            ],
          );
        }
        return Column(
          children: <Widget>[
            Expanded(flex: 3, child: map),
            const Divider(height: 1),
            Expanded(flex: 2, child: list),
          ],
        );
      },
    );
  }
}

/// Explains why there are no streets.
class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: colors.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        'Offline map (no Google Maps key). Tap a dot or a row, then '
        '"Open in Maps" to see the streets.',
        style: TextStyle(color: colors.onSecondaryContainer, fontSize: 13),
      ),
    );
  }
}

/// The selected expense with "Details" and "Open in Maps".
class _SelectedBar extends StatelessWidget {
  const _SelectedBar({required this.expense});

  final Expense expense;

  String get _label {
    final String what = expense.description.trim();
    final String amount = MoneyFormat.format(expense.amount);
    return what.isEmpty ? amount : '$amount – $what';
  }

  Future<void> _openInMaps(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<MapService>().openInMapsApp(
        lat: expense.lat!,
        lng: expense.lng!,
        label: _label,
      );
    } on MapsAppMissingException {
      messenger.showSnackBar(
        const SnackBar(content: Text('No maps app is installed.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              _label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          TextButton(
            onPressed: () => unawaited(
              Navigator.pushNamed(
                context,
                Routes.expenseDetail,
                arguments: ExpenseDetailArgs(expenseId: expense.id!),
              ),
            ),
            child: const Text('Details'),
          ),
          FilledButton.tonalIcon(
            onPressed: () => unawaited(_openInMaps(context)),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Open in Maps'),
          ),
        ],
      ),
    );
  }
}

/// The real Google map, used only when a Maps API key is configured.
class GoogleSpendingMap extends StatelessWidget {
  /// Creates the map.
  const GoogleSpendingMap({
    required this.expenses,
    required this.colorOf,
    required this.onSelect,
    super.key,
  });

  /// Expenses with a location (at least one).
  final List<Expense> expenses;

  /// Category colour of an expense (marker colour).
  final Color Function(Expense) colorOf;

  /// Called when a marker is tapped.
  final ValueChanged<int> onSelect;

  LatLngBounds get _bounds {
    double south = expenses.first.lat!, north = south;
    double west = expenses.first.lng!, east = west;
    for (final Expense e in expenses) {
      if (e.lat! < south) south = e.lat!;
      if (e.lat! > north) north = e.lat!;
      if (e.lng! < west) west = e.lng!;
      if (e.lng! > east) east = e.lng!;
    }
    return LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LatLngBounds b = _bounds;
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: LatLng(
          (b.southwest.latitude + b.northeast.latitude) / 2,
          (b.southwest.longitude + b.northeast.longitude) / 2,
        ),
        zoom: 13,
      ),
      // Zoom out so every marker fits (only needed with 2+ places).
      onMapCreated: (GoogleMapController c) {
        if (expenses.length > 1) {
          unawaited(c.animateCamera(CameraUpdate.newLatLngBounds(b, 48)));
        }
      },
      myLocationButtonEnabled: false,
      markers: <Marker>{
        for (final Expense e in expenses)
          Marker(
            markerId: MarkerId('${e.id}'),
            position: LatLng(e.lat!, e.lng!),
            // Marker colour = category colour (as a hue 0–360).
            icon: BitmapDescriptor.defaultMarkerWithHue(
              HSVColor.fromColor(colorOf(e)).hue,
            ),
            infoWindow: InfoWindow(
              title: MoneyFormat.format(e.amount),
              snippet: e.description,
            ),
            onTap: () => onSelect(e.id!),
          ),
      },
    );
  }
}
