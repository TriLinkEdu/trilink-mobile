class StudentProgressModel {
  final int currentStreak;
  final int longestStreak;
  final int totalXp;
  final int level;
  final String levelTitle;

  const StudentProgressModel({
    required this.currentStreak,
    required this.longestStreak,
    required this.totalXp,
    required this.level,
    required this.levelTitle,
  });

  factory StudentProgressModel.fromJson(Map<String, dynamic> json) {
    int readInt(dynamic value, int fallback) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? fallback;
    }

    return StudentProgressModel(
      currentStreak: readInt(json['currentStreak'], 0),
      longestStreak: readInt(json['longestStreak'], 0),
      totalXp: readInt(json['totalXp'], 0),
      level: readInt(json['level'], 1),
      levelTitle: (json['levelTitle'] ?? 'Starter').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'currentStreak': currentStreak,
        'longestStreak': longestStreak,
        'totalXp': totalXp,
        'level': level,
        'levelTitle': levelTitle,
      };
}
