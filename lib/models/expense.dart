import 'package:meta/meta.dart';

import '../utils/date_utils.dart';
import 'money.dart';
import 'payment_method.dart';

/// One expense (table `expense`), e.g. "Rs 850 for lunch on 30 Nov".
///
/// Relations (foreign keys):
/// * [categoryId] → `category.id` (every expense has exactly one category);
/// * [paidByPersonId] → `person.id`, or **null when I paid**;
/// * splits live in `expense_split` (many-to-many expense ↔ person).
///
/// Deleting only sets [deleted] to true (a *soft delete*): that makes Undo
/// trivial and lets the sync service tell the server about the deletion.
@immutable
class Expense {
  /// Creates an expense. [id] is null until it is saved.
  const Expense({
    required this.uuid,
    required this.amount,
    required this.categoryId,
    required this.dateTime,
    required this.createdAt,
    required this.updatedAt,
    this.description = '',
    this.paidByPersonId,
    this.paymentMethod = PaymentMethod.cash,
    this.lat,
    this.lng,
    this.photoPath,
    this.isRecurring = false,
    this.remoteId,
    this.deleted = false,
    this.sharedFrom,
    this.id,
  });

  /// Rebuilds an expense from a database row.
  ///
  /// SQLite has no boolean type, so `0`/`1` integers become `false`/`true`,
  /// and dates come back from ISO-8601 text.
  factory Expense.fromMap(Map<String, Object?> map) {
    return Expense(
      id: map['id'] as int?,
      uuid: map['uuid'] as String,
      amount: Money(
        map['amount_minor'] as int,
        currency: map['currency'] as String,
      ),
      description: map['description'] as String? ?? '',
      categoryId: map['category_id'] as int,
      paidByPersonId: map['paid_by_person_id'] as int?,
      paymentMethod: PaymentMethod.fromName(map['payment_method'] as String?),
      dateTime: DbDate.parse(map['date_time'] as String),
      lat: (map['lat'] as num?)?.toDouble(),
      lng: (map['lng'] as num?)?.toDouble(),
      photoPath: map['photo_path'] as String?,
      isRecurring: map['is_recurring'] == 1,
      createdAt: DbDate.parse(map['created_at'] as String),
      updatedAt: DbDate.parse(map['updated_at'] as String),
      remoteId: map['remote_id'] as int?,
      deleted: map['deleted'] == 1,
      sharedFrom: map['shared_from'] as String?,
    );
  }

  /// Rebuilds an expense from the API's JSON.
  ///
  /// The server knows categories by *name* (ids differ on every phone), so
  /// the caller looks up the local [categoryId] first. Photos and the payer
  /// are phone-only and are not part of the JSON.
  factory Expense.fromJson(
    Map<String, Object?> json, {
    required int categoryId,
  }) {
    return Expense(
      remoteId: json['id'] as int?,
      uuid: json['client_uuid'] as String,
      amount: Money(
        json['amount_minor'] as int,
        currency: json['currency'] as String? ?? Money.defaultCurrency,
      ),
      description: json['description'] as String? ?? '',
      categoryId: categoryId,
      paymentMethod: PaymentMethod.fromName(json['payment_method'] as String?),
      dateTime: DateTime.parse(json['date_time'] as String).toLocal(),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      isRecurring: json['is_recurring'] as bool? ?? false,
      deleted: json['deleted'] as bool? ?? false,
      createdAt: DateTime.parse(json['updated_at'] as String).toLocal(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
    );
  }

  /// Local primary key, or null for an unsaved expense.
  final int? id;

  /// Random id created on this phone (used by the server to avoid duplicates).
  final String uuid;

  /// How much was spent. Always positive.
  final Money amount;

  /// Free text, e.g. "lunch and coffee".
  final String description;

  /// Foreign key to the category.
  final int categoryId;

  /// Foreign key to the person who paid; null means *I* paid.
  final int? paidByPersonId;

  /// Cash, card, wallet or bank.
  final PaymentMethod paymentMethod;

  /// When the money was spent.
  final DateTime dateTime;

  /// Latitude where the expense was saved (null if location was off).
  final double? lat;

  /// Longitude where the expense was saved (null if location was off).
  final double? lng;

  /// Path of the receipt photo in the app's documents folder, if any.
  final String? photoPath;

  /// True for "every month" expenses such as rent.
  final bool isRecurring;

  /// When this row was first created.
  final DateTime createdAt;

  /// When this row last changed (used by sync: last write wins).
  final DateTime updatedAt;

  /// The server's id for this expense, once synced.
  final int? remoteId;

  /// Soft-delete flag.
  final bool deleted;

  /// Username of the person who shared this expense with me through the
  /// API (schema v2), or null for my own expenses. Shared expenses are
  /// read-only: [amount] is *my share*, [remoteId] is the server's split id.
  final String? sharedFrom;

  /// True for an expense another user shared with me.
  bool get isShared => sharedFrom != null;

  /// True when I paid (no other payer).
  bool get paidByMe => paidByPersonId == null;

  /// True when the expense has a location.
  bool get hasLocation => lat != null && lng != null;

  /// Converts to a database row.
  Map<String, Object?> toMap() => <String, Object?>{
    if (id != null) 'id': id,
    'uuid': uuid,
    'amount_minor': amount.minor,
    'currency': amount.currency,
    'description': description,
    'category_id': categoryId,
    'paid_by_person_id': paidByPersonId,
    'payment_method': paymentMethod.name,
    'date_time': DbDate.format(dateTime),
    'lat': lat,
    'lng': lng,
    'photo_path': photoPath,
    'is_recurring': isRecurring ? 1 : 0,
    'created_at': DbDate.format(createdAt),
    'updated_at': DbDate.format(updatedAt),
    'remote_id': remoteId,
    'deleted': deleted ? 1 : 0,
    'shared_from': sharedFrom,
  };

  /// Converts to the JSON body the API expects. [categoryName] replaces the
  /// local category id (see [Expense.fromJson]).
  Map<String, Object?> toJson({required String categoryName}) =>
      <String, Object?>{
        'client_uuid': uuid,
        'amount_minor': amount.minor,
        'currency': amount.currency,
        'description': description,
        'category': categoryName,
        'payment_method': paymentMethod.name,
        'date_time': DbDate.format(dateTime),
        'lat': lat,
        'lng': lng,
        'is_recurring': isRecurring,
        'deleted': deleted,
        'updated_at': DbDate.format(updatedAt),
      };

  /// Returns a copy with some fields changed.
  ///
  /// Nullable fields that may need to be *cleared* (payer, location, photo)
  /// use the `clear…` flags, because passing `null` means "keep".
  Expense copyWith({
    int? id,
    Money? amount,
    String? description,
    int? categoryId,
    int? paidByPersonId,
    bool clearPaidBy = false,
    PaymentMethod? paymentMethod,
    DateTime? dateTime,
    double? lat,
    double? lng,
    bool clearLocation = false,
    String? photoPath,
    bool clearPhoto = false,
    bool? isRecurring,
    DateTime? updatedAt,
    int? remoteId,
    bool? deleted,
  }) {
    return Expense(
      id: id ?? this.id,
      uuid: uuid,
      amount: amount ?? this.amount,
      description: description ?? this.description,
      categoryId: categoryId ?? this.categoryId,
      paidByPersonId: clearPaidBy
          ? null
          : (paidByPersonId ?? this.paidByPersonId),
      paymentMethod: paymentMethod ?? this.paymentMethod,
      dateTime: dateTime ?? this.dateTime,
      lat: clearLocation ? null : (lat ?? this.lat),
      lng: clearLocation ? null : (lng ?? this.lng),
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      isRecurring: isRecurring ?? this.isRecurring,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      remoteId: remoteId ?? this.remoteId,
      deleted: deleted ?? this.deleted,
      sharedFrom: sharedFrom,
    );
  }

  /// Two expenses are equal when every *stored* value is equal (dates are
  /// compared at the millisecond precision the database keeps).
  @override
  bool operator ==(Object other) =>
      other is Expense &&
      other.id == id &&
      other.uuid == uuid &&
      other.amount == amount &&
      other.description == description &&
      other.categoryId == categoryId &&
      other.paidByPersonId == paidByPersonId &&
      other.paymentMethod == paymentMethod &&
      _sameMs(other.dateTime, dateTime) &&
      other.lat == lat &&
      other.lng == lng &&
      other.photoPath == photoPath &&
      other.isRecurring == isRecurring &&
      _sameMs(other.createdAt, createdAt) &&
      _sameMs(other.updatedAt, updatedAt) &&
      other.remoteId == remoteId &&
      other.deleted == deleted &&
      other.sharedFrom == sharedFrom;

  @override
  int get hashCode => Object.hash(
    id,
    uuid,
    amount,
    description,
    categoryId,
    paidByPersonId,
    dateTime.millisecondsSinceEpoch,
    deleted,
  );

  @override
  String toString() =>
      'Expense($id, $amount, "$description", category $categoryId)';
}

bool _sameMs(DateTime a, DateTime b) =>
    a.millisecondsSinceEpoch == b.millisecondsSinceEpoch;
