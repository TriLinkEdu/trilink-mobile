enum UserRole { admin, student, teacher, parent }

class UserModel {
  final String id;
  final String email;
  final UserRole role;

  // Legacy fields
  final String? avatarUrl;
  final String? school;

  // New fields
  final String firstName;
  final String lastName;
  final String? phone;
  final String? grade;
  final String? section;
  final String? subject;
  final String? department;
  final String? childName;
  final String? relationship;
  final bool mustChangePassword;
  final String? createdAt;
  final String? updatedAt;
  final String? legacyName;

  // Profile fields
  final String? profileImageFileId;
  final String? profileImagePath;
  final String? country;
  final String? cityState;
  final String? postalCode;
  // Teacher-specific fields
  final String? experience;
  final String? homeroomClass;
  final String? officeRoom;

  const UserModel({
    required this.id,
    required this.email,
    required this.role,
    this.avatarUrl,
    this.school,
    this.firstName = '',
    this.lastName = '',
    this.phone,
    this.grade,
    this.section,
    this.subject,
    this.department,
    this.childName,
    this.relationship,
    this.mustChangePassword = false,
    this.createdAt,
    this.updatedAt,
    this.profileImageFileId,
    this.profileImagePath,
    this.country,
    this.cityState,
    this.postalCode,
    this.experience,
    this.homeroomClass,
    this.officeRoom,
    String? name,
  }) : legacyName = name;

  String get fullName {
    final v = '$firstName $lastName'.trim();
    if (v.isNotEmpty) return v;
    if (legacyName != null && legacyName!.trim().isNotEmpty) {
      return legacyName!.trim();
    }
    return email.isNotEmpty ? email : 'User';
  }

  // Backward compatibility
  String get name => fullName;

  UserModel copyWith({
    String? id,
    String? email,
    UserRole? role,
    String? avatarUrl,
    String? school,
    String? firstName,
    String? lastName,
    String? phone,
    String? grade,
    String? section,
    String? subject,
    String? department,
    String? childName,
    String? relationship,
    bool? mustChangePassword,
    String? createdAt,
    String? updatedAt,
    String? profileImageFileId,
    String? profileImagePath,
    String? country,
    String? cityState,
    String? postalCode,
    String? experience,
    String? homeroomClass,
    String? officeRoom,
    String? name,
  }) {
    var nextFirst = firstName ?? this.firstName;
    var nextLast = lastName ?? this.lastName;

    // Keep legacy `name` in sync with first/last so student UI updates work.
    if (name != null && firstName == null && lastName == null) {
      final trimmed = name.trim();
      if (trimmed.isNotEmpty) {
        final parts = trimmed.split(RegExp(r'\s+'));
        nextFirst = parts.first;
        nextLast = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      }
    }

    return UserModel(
      id: id ?? this.id,
      email: email ?? this.email,
      role: role ?? this.role,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      school: school ?? this.school,
      firstName: nextFirst,
      lastName: nextLast,
      phone: phone ?? this.phone,
      grade: grade ?? this.grade,
      section: section ?? this.section,
      subject: subject ?? this.subject,
      department: department ?? this.department,
      childName: childName ?? this.childName,
      relationship: relationship ?? this.relationship,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      profileImageFileId: profileImageFileId ?? this.profileImageFileId,
      profileImagePath: profileImagePath ?? this.profileImagePath,
      country: country ?? this.country,
      cityState: cityState ?? this.cityState,
      postalCode: postalCode ?? this.postalCode,
      experience: experience ?? this.experience,
      homeroomClass: homeroomClass ?? this.homeroomClass,
      officeRoom: officeRoom ?? this.officeRoom,
      name: name ?? legacyName,
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final legacyName = (json['name'] as String?)?.trim() ?? '';
    var first = (json['firstName'] as String?)?.trim() ?? '';
    var last = (json['lastName'] as String?)?.trim() ?? '';

    if (first.isEmpty && legacyName.isNotEmpty) {
      final parts = legacyName.split(' ');
      first = parts.first;
      last = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    }

    return UserModel(
      id: json['id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: _parseRole(json['role']),
      avatarUrl: _parseNullableString(json['avatarUrl']),
      school: _parseNullableString(json['school']),
      firstName: first,
      lastName: last,
      phone: _parseNullableString(json['phone']),
      grade: _parseNullableString(json['grade']),
      section: _parseNullableString(json['section']),
      subject: _parseNullableString(json['subject']),
      department: _parseNullableString(json['department']),
      childName: _parseNullableString(json['childName']),
      relationship: _parseNullableString(json['relationship']),
      mustChangePassword: json['mustChangePassword'] as bool? ?? false,
      createdAt: _parseNullableString(json['createdAt']),
      updatedAt: _parseNullableString(json['updatedAt']),
      profileImageFileId: _parseNullableString(json['profileImageFileId']),
      profileImagePath: _buildProfileImagePath(json),
      country: _parseNullableString(json['country']),
      cityState: _parseNullableString(json['cityState']),
      postalCode: _parseNullableString(json['postalCode']),
      experience: _parseNullableString(json['experience']),
      homeroomClass: _parseNullableString(json['homeroomClass']),
      officeRoom: _parseNullableString(json['officeRoom']),
      name: legacyName,
    );
  }

  /// Build profileImagePath from either explicit path or from profileImageFileId
  static String? _buildProfileImagePath(Map<String, dynamic> json) {
    // First check if profileImagePath is explicitly provided
    final explicitPath = _parseNullableString(json['profileImagePath']);
    if (explicitPath != null && explicitPath.isNotEmpty) {
      if (explicitPath.startsWith('/files/')) {
        return '/api$explicitPath';
      }
      return explicitPath;
    }

    // Otherwise, construct download endpoint path from profileImageFileId
    final fileId = _parseNullableString(json['profileImageFileId']);
    if (fileId != null && fileId.isNotEmpty) {
      return '/api/files/$fileId/download';
    }

    return null;
  }

  static String? _parseNullableString(dynamic value) {
    if (value == null || value == 'null') return null;
    final str = value as String?;
    return str?.trim().isEmpty == true ? null : str?.trim();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'role': role.name,
    'name': fullName, // backward compatibility
    'firstName': firstName,
    'lastName': lastName,
    'avatarUrl': avatarUrl,
    'school': school,
    'phone': phone,
    'grade': grade,
    'section': section,
    'subject': subject,
    'department': department,
    'childName': childName,
    'relationship': relationship,
    'mustChangePassword': mustChangePassword,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'profileImageFileId': profileImageFileId,
    'profileImagePath': profileImagePath,
    'country': country,
    'cityState': cityState,
    'postalCode': postalCode,
    'experience': experience,
    'homeroomClass': homeroomClass,
    'officeRoom': officeRoom,
  };

  static UserRole _parseRole(dynamic role) {
    if (role is String) {
      return UserRole.values.firstWhere(
        (r) => r.name == role,
        orElse: () => UserRole.student,
      );
    }
    return UserRole.student;
  }
}
