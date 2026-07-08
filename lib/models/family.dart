class Family {
  final String id; // Firestore document ID
  final String code; // 6-digit numeric code
  final List<String> memberIds; // UIDs of all members
  final List<String> childrenIds; // References to Child documents
  final String babyName; // DEPRECATED: kept for backward compatibility
  final DateTime? babyDOB; // DEPRECATED: kept for backward compatibility
  final DateTime createdAt;
  final String createdBy; // UID of who created the family

  Family({
    required this.id,
    required this.code,
    required this.memberIds,
    required this.childrenIds,
    required this.babyName,
    this.babyDOB,
    required this.createdAt,
    required this.createdBy,
  });

  Map<String, dynamic> toJson() => {
    'code': code,
    'memberIds': memberIds,
    'childrenIds': childrenIds,
    'babyName': babyName,
    'babyDOB': babyDOB?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'createdBy': createdBy,
  };

  factory Family.fromJson(String id, Map<String, dynamic> json) => Family(
    id: id,
    code: json['code'] as String,
    memberIds: List<String>.from(json['memberIds'] as List? ?? []),
    childrenIds: List<String>.from(json['childrenIds'] as List? ?? []),
    babyName: json['babyName'] as String? ?? 'Baby',
    babyDOB: json['babyDOB'] != null ? DateTime.parse(json['babyDOB'] as String) : null,
    createdAt: DateTime.parse(json['createdAt'] as String),
    createdBy: json['createdBy'] as String,
  );

  Family copyWith({
    String? id,
    String? code,
    List<String>? memberIds,
    List<String>? childrenIds,
    String? babyName,
    DateTime? babyDOB,
    DateTime? createdAt,
    String? createdBy,
  }) => Family(
    id: id ?? this.id,
    code: code ?? this.code,
    memberIds: memberIds ?? this.memberIds,
    childrenIds: childrenIds ?? this.childrenIds,
    babyName: babyName ?? this.babyName,
    babyDOB: babyDOB ?? this.babyDOB,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );
}
