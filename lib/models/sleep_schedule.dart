class SleepEntry {
  final String id;
  final DateTime startTime;
  final DateTime? endTime;
  final String type; // 'sleep' or 'feed'
  final String? notes;
  final int? durationMinutes; // For completed entries
  final DateTime createdAt;
  final String? loggedBy; // UID of who logged this entry

  SleepEntry({
    required this.id,
    required this.startTime,
    this.endTime,
    required this.type,
    this.notes,
    this.durationMinutes,
    required this.createdAt,
    this.loggedBy,
  });

  bool get isCompleted => endTime != null;

  int get calculatedDuration {
    if (durationMinutes != null) return durationMinutes!;
    if (endTime == null) return 0;
    return endTime!.difference(startTime).inMinutes;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime?.toIso8601String(),
    'type': type,
    'notes': notes,
    'durationMinutes': durationMinutes,
    'createdAt': createdAt.toIso8601String(),
    'loggedBy': loggedBy,
  };

  factory SleepEntry.fromJson(Map<String, dynamic> json) => SleepEntry(
    id: json['id'] as String,
    startTime: DateTime.parse(json['startTime'] as String),
    endTime: json['endTime'] != null ? DateTime.parse(json['endTime'] as String) : null,
    type: json['type'] as String,
    notes: json['notes'] as String?,
    durationMinutes: json['durationMinutes'] as int?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    loggedBy: json['loggedBy'] as String?,
  );

  SleepEntry copyWith({
    String? id,
    DateTime? startTime,
    DateTime? endTime,
    String? type,
    String? notes,
    int? durationMinutes,
    DateTime? createdAt,
    String? loggedBy,
  }) => SleepEntry(
    id: id ?? this.id,
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
    type: type ?? this.type,
    notes: notes ?? this.notes,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    createdAt: createdAt ?? this.createdAt,
    loggedBy: loggedBy ?? this.loggedBy,
  );
}
