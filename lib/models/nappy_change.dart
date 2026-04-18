class NappyChange {
  final String id;
  final DateTime timestamp;
  final List<String> types; // e.g. ['wet'], ['bowel'], ['wet', 'bowel']
  final String? notes;
  final DateTime createdAt;
  final String? loggedBy; // UID of who logged this entry

  static const List<String> availableTypes = ['wet', 'bowel', 'other'];

  NappyChange({
    required this.id,
    required this.timestamp,
    required this.types,
    this.notes,
    required this.createdAt,
    this.loggedBy,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'types': types,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
    'loggedBy': loggedBy,
  };

  factory NappyChange.fromJson(Map<String, dynamic> json) => NappyChange(
    id: json['id'] as String,
    timestamp: DateTime.parse(json['timestamp'] as String),
    types: List<String>.from(json['types'] as List),
    notes: json['notes'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    loggedBy: json['loggedBy'] as String?,
  );

  NappyChange copyWith({
    String? id,
    DateTime? timestamp,
    List<String>? types,
    String? notes,
    DateTime? createdAt,
    String? loggedBy,
  }) => NappyChange(
    id: id ?? this.id,
    timestamp: timestamp ?? this.timestamp,
    types: types ?? this.types,
    notes: notes ?? this.notes,
    createdAt: createdAt ?? this.createdAt,
    loggedBy: loggedBy ?? this.loggedBy,
  );
}
