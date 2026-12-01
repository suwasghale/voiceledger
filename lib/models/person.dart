import 'package:meta/meta.dart';

/// Someone you share expenses with (table `person`).
///
/// "Me" is *not* stored as a person: an expense with no payer was paid by
/// me. A person can be linked to another VoiceLedger user through [email]
/// so that shared splits appear in their app too (Phase 11).
@immutable
class Person {
  /// Creates a person. [id] is null until saved.
  const Person({
    required this.uuid,
    required this.name,
    this.phone,
    this.email,
    this.remoteId,
    this.id,
  });

  /// Rebuilds a person from a database row.
  factory Person.fromMap(Map<String, Object?> map) {
    return Person(
      id: map['id'] as int?,
      uuid: map['uuid'] as String,
      name: map['name'] as String,
      phone: map['phone'] as String?,
      email: map['email'] as String?,
      remoteId: map['remote_id'] as int?,
    );
  }

  /// Rebuilds a person from the API's JSON (see backend `/api/people`).
  factory Person.fromJson(Map<String, Object?> json) {
    return Person(
      uuid: json['client_uuid'] as String,
      name: json['name'] as String,
      // The API sends "" for "no phone"; the database uses NULL.
      phone: _blankToNull(json['phone'] as String?),
      email: _blankToNull(json['email'] as String?),
      remoteId: json['id'] as int?,
    );
  }

  /// Local primary key, or null for an unsaved person.
  final int? id;

  /// Random id created on this phone; stays the same on the server.
  final String uuid;

  /// Display name, e.g. `Aarav`.
  final String name;

  /// Optional phone number.
  final String? phone;

  /// Optional e-mail, used to link the person to another app user.
  final String? email;

  /// The server's id for this person, once synced.
  final int? remoteId;

  /// Converts to a database row (snake_case column names).
  Map<String, Object?> toMap() => <String, Object?>{
    if (id != null) 'id': id,
    'uuid': uuid,
    'name': name,
    'phone': phone,
    'email': email,
    'remote_id': remoteId,
  };

  /// Converts to the JSON body the API expects ("" = no phone / e-mail,
  /// because the server's text fields do not accept null).
  Map<String, Object?> toJson() => <String, Object?>{
    'client_uuid': uuid,
    'name': name,
    'phone': phone ?? '',
    'email': email ?? '',
  };

  /// Returns a copy with some fields changed.
  Person copyWith({
    int? id,
    String? name,
    String? phone,
    String? email,
    int? remoteId,
  }) {
    return Person(
      id: id ?? this.id,
      uuid: uuid,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      remoteId: remoteId ?? this.remoteId,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Person &&
      other.id == id &&
      other.uuid == uuid &&
      other.name == name &&
      other.phone == phone &&
      other.email == email &&
      other.remoteId == remoteId;

  @override
  int get hashCode => Object.hash(id, uuid, name, phone, email, remoteId);

  @override
  String toString() => 'Person($id, $name)';

  static String? _blankToNull(String? value) =>
      (value == null || value.trim().isEmpty) ? null : value;
}
