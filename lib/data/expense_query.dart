import 'package:meta/meta.dart';

/// Filters for listing expenses (used by History, Home and Categories).
///
/// All fields are optional; an empty query means "all expenses that are not
/// deleted, newest first".
@immutable
class ExpenseQuery {
  /// Creates a query.
  const ExpenseQuery({
    this.from,
    this.to,
    this.categoryId,
    this.search,
    this.includeDeleted = false,
    this.limit,
  });

  /// Only expenses at or after this moment.
  final DateTime? from;

  /// Only expenses *before* this moment (exclusive), e.g. midnight tomorrow.
  final DateTime? to;

  /// Only this category.
  final int? categoryId;

  /// Text that must appear in the description (case-insensitive).
  final String? search;

  /// Also return soft-deleted expenses (normally hidden).
  final bool includeDeleted;

  /// Maximum number of results.
  final int? limit;

  /// Returns a copy with some filters changed.
  ExpenseQuery copyWith({
    DateTime? from,
    DateTime? to,
    int? categoryId,
    String? search,
    bool? includeDeleted,
    int? limit,
  }) {
    return ExpenseQuery(
      from: from ?? this.from,
      to: to ?? this.to,
      categoryId: categoryId ?? this.categoryId,
      search: search ?? this.search,
      includeDeleted: includeDeleted ?? this.includeDeleted,
      limit: limit ?? this.limit,
    );
  }
}
