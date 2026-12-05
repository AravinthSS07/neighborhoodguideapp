import 'dart:convert';

class UserProfile {
  final String name;
  final String preferences;
  final List<String> tags;
  final String summary;
  final DateTime completedAt;
  final String? debugToken;

  const UserProfile({
    required this.name,
    required this.preferences,
    required this.tags,
    required this.summary,
    required this.completedAt,
    this.debugToken,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'preferences': preferences,
      'tags': tags,
      'summary': summary,
      'completedAt': completedAt.toIso8601String(),
      if (debugToken != null) 'debugToken': debugToken,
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
      debugToken: map['debugToken']?.toString(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory UserProfile.fromJson(String source) =>
      UserProfile.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
