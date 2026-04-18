class FeedEntry {
  final String id;
  final DateTime timestamp;
  final String type; // 'breast', 'bottle', 'expressed', 'formula', 'tube'
  final String? amount; // e.g. '60ml', '15 min', 'both sides'
  final String? notes;
  final String? loggedBy; // Parent name or ID
  final String? deviceId; // Optional device tracking
  final DateTime createdAt;

  static const List<String> availableTypes = [
    'breast',
    'bottle',
    'expressed',
    'formula',
    'tube'
  ];

  static const Map<String, String> typeLabels = {
    'breast': 'Breastfeeding',
    'bottle': 'Bottle',
    'expressed': 'Expressed Milk',
    'formula': 'Formula',
    'tube': 'Tube Feed'
  };

  FeedEntry({
    required this.id,
    required this.timestamp,
    required this.type,
    this.amount,
    this.notes,
    this.loggedBy,
    this.deviceId,
    required this.createdAt,
  });

  String get displayType => typeLabels[type] ?? type;

  String get displayTime {
    final hour = timestamp.hour.toString().padLeft(2, '0');
    final minute = timestamp.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  String get displayAmount {
    if (amount == null || amount!.isEmpty) return '';
    return amount!;
  }

  String get summary {
    final typeStr = displayType;
    final amountStr = displayAmount.isNotEmpty ? ' • ${displayAmount}' : '';
    return '$typeStr$amountStr';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'type': type,
    'amount': amount,
    'notes': notes,
    'loggedBy': loggedBy,
    'deviceId': deviceId,
    'createdAt': createdAt.toIso8601String(),
  };

  factory FeedEntry.fromJson(Map<String, dynamic> json) => FeedEntry(
    id: json['id'] as String,
    timestamp: DateTime.parse(json['timestamp'] as String),
    type: json['type'] as String,
    amount: json['amount'] as String?,
    notes: json['notes'] as String?,
    loggedBy: json['loggedBy'] as String?,
    deviceId: json['deviceId'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  FeedEntry copyWith({
    String? id,
    DateTime? timestamp,
    String? type,
    String? amount,
    String? notes,
    String? loggedBy,
    String? deviceId,
    DateTime? createdAt,
  }) =>
      FeedEntry(
        id: id ?? this.id,
        timestamp: timestamp ?? this.timestamp,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        notes: notes ?? this.notes,
        loggedBy: loggedBy ?? this.loggedBy,
        deviceId: deviceId ?? this.deviceId,
        createdAt: createdAt ?? this.createdAt,
      );
}
