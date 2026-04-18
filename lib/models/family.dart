class Family {
  final String code; // 6-digit numeric code
  final List<String> memberIds; // UIDs of all members
  final String babyName;
  final DateTime? babyDOB;
  final DateTime createdAt;
  final String createdBy; // UID of who created the family

  Family({
    required this.code,
    required this.memberIds,
    required this.babyName,
    this.babyDOB,
    required this.createdAt,
    required this.createdBy,
  });

  Map<String, dynamic> toJson() => {
    'code': code,
    'memberIds': memberIds,
    'babyName': babyName,
    'babyDOB': babyDOB?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'createdBy': createdBy,
  };

  factory Family.fromJson(Map<String, dynamic> json) => Family(
    code: json['code'] as String,
    memberIds: List<String>.from(json['memberIds'] as List),
    babyName: json['babyName'] as String,
    babyDOB: json['babyDOB'] != null ? DateTime.parse(json['babyDOB'] as String) : null,
    createdAt: DateTime.parse(json['createdAt'] as String),
    createdBy: json['createdBy'] as String,
  );

  Family copyWith({
    String? code,
    List<String>? memberIds,
    String? babyName,
    DateTime? babyDOB,
    DateTime? createdAt,
    String? createdBy,
  }) => Family(
    code: code ?? this.code,
    memberIds: memberIds ?? this.memberIds,
    babyName: babyName ?? this.babyName,
    babyDOB: babyDOB ?? this.babyDOB,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
}
