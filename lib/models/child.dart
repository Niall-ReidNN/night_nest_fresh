class Child {
  final String id;
  final String familyId;
  final String name;
  final DateTime dateOfBirth;
  final String? gender; // 'male', 'female', 'other', or null if not specified
  final String? photoUrl; // URL to child's photo in Firebase Storage
  final DateTime createdAt;
  final bool isActive; // For soft-deletes

  Child({
    required this.id,
    required this.familyId,
    required this.name,
    required this.dateOfBirth,
    this.gender,
    this.photoUrl,
    required this.createdAt,
    this.isActive = true,
  });

  /// Get age in months (useful for milestone tracking)
  int get ageInMonths {
    final now = DateTime.now();
    return (now.year - dateOfBirth.year) * 12 +
        (now.month - dateOfBirth.month);
  }

  /// Get age in days (useful for early weeks tracking)
  int get ageInDays {
    return DateTime.now().difference(dateOfBirth).inDays;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'familyId': familyId,
    'name': name,
    'dateOfBirth': dateOfBirth.toIso8601String(),
    'gender': gender,
    'photoUrl': photoUrl,
    'createdAt': createdAt.toIso8601String(),
    'isActive': isActive,
  };

  factory Child.fromJson(Map<String, dynamic> json) => Child(
    id: json['id'] as String,
    familyId: json['familyId'] as String,
    name: json['name'] as String,
    dateOfBirth: DateTime.parse(json['dateOfBirth'] as String),
    gender: json['gender'] as String?,
    photoUrl: json['photoUrl'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    isActive: json['isActive'] as bool? ?? true,
  );

  Child copyWith({
    String? id,
    String? familyId,
    String? name,
    DateTime? dateOfBirth,
    String? gender,
    String? photoUrl,
    DateTime? createdAt,
    bool? isActive,
  }) => Child(
    id: id ?? this.id,
    familyId: familyId ?? this.familyId,
    name: name ?? this.name,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
    gender: gender ?? this.gender,
    photoUrl: photoUrl ?? this.photoUrl,
    createdAt: createdAt ?? this.createdAt,
    isActive: isActive ?? this.isActive,
  );
}
