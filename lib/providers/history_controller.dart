import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/expense_query.dart';
import '../data/repositories/expense_repository.dart';
import '../models/expense.dart';

/// State of *one* History screen: search text, category filter, results
/// and (on tablets) which expense is selected.
///
/// Unlike the app-wide providers, this one is created *by the screen*
/// (scoped), so the History tab and a category's filtered History page each
/// have their own search and filter.
class HistoryController extends ChangeNotifier {
  /// Creates the controller, optionally pre-filtered to [categoryId].
  /// (`this._categoryId`: callers pass `categoryId:`.)
  HistoryController(this._repository, {this._categoryId});

  final ExpenseRepository _repository;

  String _search = '';
  int? _categoryId;
  List<Expense> _items = const <Expense>[];
  bool _loading = true;
  Object? _error;
  int? _selectedId;
  int _seenRevision = -1;
  Timer? _debounce;
  bool _disposed = false;

  /// The text in the search box.
  String get search => _search;

  /// The selected category filter, or null for all categories.
  int? get categoryId => _categoryId;

  /// Matching expenses, newest first.
  List<Expense> get items => _items;

  /// True while loading.
  bool get isLoading => _loading;

  /// Last error, or null.
  Object? get error => _error;

  /// The expense shown in the detail pane (tablets), or null.
  int? get selectedId => _selectedId;

  /// Called (through a proxy provider) whenever ExpenseProvider's
  /// `revision` changes – i.e. an expense was added, edited or deleted
  /// anywhere in the app – so the list is reloaded.
  void onDataChanged(int revision) {
    if (revision == _seenRevision) return;
    _seenRevision = revision;
    Future<void>.microtask(load); // not during build
  }

  /// Changes the search text. Waits 250 ms after the last key press before
  /// querying ("debounce"), so typing "groceries" runs one query, not nine.
  void setSearch(String text) {
    _search = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), load);
  }

  /// Shows only [categoryId] (or all categories when null).
  void setCategory(int? categoryId) {
    if (categoryId == _categoryId) return;
    _categoryId = categoryId;
    unawaited(load());
  }

  /// Selects the expense shown in the tablet detail pane.
  void select(int? expenseId) {
    _selectedId = expenseId;
    notifyListeners();
  }

  /// Runs the query.
  Future<void> load() async {
    _loading = _items.isEmpty;
    _error = null;
    _notify();
    try {
      _items = await _repository.list(
        ExpenseQuery(categoryId: _categoryId, search: _search, limit: 1000),
      );
      // Keep the selection only if it is still in the list.
      if (_items.every((Expense e) => e.id != _selectedId)) _selectedId = null;
    } on Object catch (e) {
      _error = e;
    } finally {
      _loading = false;
      _notify();
    }
  }

  // The screen may be closed while a query is still running.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
