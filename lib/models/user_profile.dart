import 'dart:convert';

class UserProfile {
  final String name;
  final String preferences;
  final List<String> tags;
  final String summary;
  final DateTime completedAt;

  const UserProfile({
    required this.name,
    required this.preferences,
    required this.tags,
    required this.summary,
    required this.completedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'preferences': preferences,
      'tags': tags,
      'summary': summary,
      'completedAt': completedAt.toIso8601String(),
    };
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      name: (map['name'] ?? 'Traveler').toString(),
      preferences: (map['preferences'] ?? '').toString(),
      tags: List<String>.from(map['tags'] ?? const []),
      summary: (map['summary'] ?? '').toString(),
      completedAt: DateTime.tryParse(map['completedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory UserProfile.fromJson(String source) =>
      UserProfile.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
