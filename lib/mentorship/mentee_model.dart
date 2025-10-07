class Mentee {
  final String id;
  final String email;
  final String nickName;
  final String? avatarUrl;
  final String? lastSeen;
  final String? currentProject;
  final String? skillLevel;
  final String? role;

  Mentee({
    required this.id,
    required this.email,
    required this.nickName,
    this.avatarUrl,
    this.lastSeen,
    this.currentProject,
    this.skillLevel,
    this.role, required String nickname, required String avatar, required String lastActive,
  });

  // Helper method to get display name
  String get name => nickName;

  // Helper method to get avatar emoji
  String get avatar {
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      return avatarUrl!;
    }
    // Default avatar based on first letter of name
    final firstLetter = nickName[0].toLowerCase();
    if (firstLetter == 'a') return '👩‍💻';
    if (firstLetter == 'b') return '👨‍💻';
    if (firstLetter == 'c') return '👩‍🎓';
    if (firstLetter == 'd') return '👨‍🎓';
    return '👤';
  }

  // Factory method to create from JSON
  factory Mentee.fromJson(Map<String, dynamic> json) {
    return Mentee(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      nickName: json['nick_name']?.toString() ?? 'Unknown User',
      avatarUrl: json['avatar_url']?.toString(),
      lastSeen: json['last_seen']?.toString(),
      currentProject: json['current_project']?.toString(),
      skillLevel: json['skill_level']?.toString(),
      role: json['role']?.toString(), nickname: '', avatar: '', lastActive: '',
    );
  }
}