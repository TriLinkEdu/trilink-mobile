enum LeaderboardScope { classScope, school, national }

enum LeaderboardPeriod { weekly, monthly, term }

enum AchievementCategory {
  consistency,
  mastery,
  social,
  exploration,
  milestone,
}

class LeaderboardEntry {
  final String studentId;
  final String studentName;
  final int rank;
  final int points;
  final String? avatarUrl;
  final LeaderboardScope scope;
  final LeaderboardPeriod period;
  final DateTime? calculatedAt;

  const LeaderboardEntry({
    required this.studentId,
    required this.studentName,
    required this.rank,
    required this.points,
    this.avatarUrl,
    this.scope = LeaderboardScope.school,
    this.period = LeaderboardPeriod.weekly,
    this.calculatedAt,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      studentId: (json['studentId'] ?? '').toString(),
      studentName: (json['studentName'] ?? '').toString(),
      rank: json['rank'] is num ? (json['rank'] as num).toInt() : (int.tryParse(json['rank']?.toString() ?? '') ?? 0),
      points: json['points'] is num ? (json['points'] as num).toInt() : (int.tryParse(json['points']?.toString() ?? '') ?? 0),
      avatarUrl: json['avatarUrl'] as String?,
      scope: LeaderboardScope.values.firstWhere(
        (s) => s.name == json['scope'],
        orElse: () => LeaderboardScope.school,
      ),
      period: LeaderboardPeriod.values.firstWhere(
        (p) => p.name == json['period'],
        orElse: () => LeaderboardPeriod.weekly,
      ),
      calculatedAt: json['calculatedAt'] != null
          ? DateTime.tryParse(json['calculatedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'studentName': studentName,
    'rank': rank,
    'points': points,
    'avatarUrl': avatarUrl,
    'scope': scope.name,
    'period': period.name,
    'calculatedAt': calculatedAt?.toIso8601String(),
  };
}

class BadgeModel {
  final String id;
  final String? key;
  final String name;
  final String description;
  final String iconUrl;
  final String? iconKey;
  final int xpValue;

  const BadgeModel({
    required this.id,
    this.key,
    required this.name,
    required this.description,
    required this.iconUrl,
    this.iconKey,
    required this.xpValue,
  });

  factory BadgeModel.fromJson(Map<String, dynamic> json) {
    final iconValue = (json['iconUrl'] ?? json['iconKey'] ?? '').toString();
    return BadgeModel(
      id: (json['id'] ?? '').toString(),
      key: json['key'] as String?,
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      iconUrl: iconValue,
      iconKey: json['iconKey'] as String?,
      xpValue: json['xpValue'] is num ? (json['xpValue'] as num).toInt() : (int.tryParse(json['xpValue']?.toString() ?? '') ?? 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'key': key,
    'name': name,
    'description': description,
    'iconUrl': iconUrl,
    'iconKey': iconKey,
    'xpValue': xpValue,
  };
}

class StudentBadgeModel {
  final String studentId;
  final BadgeModel badge;
  final DateTime awardedAt;

  const StudentBadgeModel({
    required this.studentId,
    required this.badge,
    required this.awardedAt,
  });

  factory StudentBadgeModel.fromJson(Map<String, dynamic> json) {
    return StudentBadgeModel(
      studentId: (json['studentId'] ?? '').toString(),
      badge: BadgeModel.fromJson((json['badge'] as Map<String, dynamic>?) ?? const {}),
      awardedAt: DateTime.tryParse((json['awardedAt'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'badge': badge.toJson(),
    'awardedAt': awardedAt.toIso8601String(),
  };
}

class AchievementModel {
  final String id;
  final String title;
  final String description;
  final String iconUrl;
  final int xpValue;
  final bool isUnlocked;
  final DateTime? unlockedAt;
  final AchievementCategory category;
  final int progressCurrent;
  final int progressTarget;

  const AchievementModel({
    required this.id,
    required this.title,
    required this.description,
    required this.iconUrl,
    this.xpValue = 0,
    required this.isUnlocked,
    this.unlockedAt,
    this.category = AchievementCategory.milestone,
    this.progressCurrent = 0,
    this.progressTarget = 1,
  });

  AchievementModel copyWith({
    String? id,
    String? title,
    String? description,
    String? iconUrl,
    int? xpValue,
    bool? isUnlocked,
    DateTime? unlockedAt,
    AchievementCategory? category,
    int? progressCurrent,
    int? progressTarget,
  }) {
    return AchievementModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      iconUrl: iconUrl ?? this.iconUrl,
      xpValue: xpValue ?? this.xpValue,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      category: category ?? this.category,
      progressCurrent: progressCurrent ?? this.progressCurrent,
      progressTarget: progressTarget ?? this.progressTarget,
    );
  }

  double get completionRatio {
    if (isUnlocked) return 1;
    if (progressTarget <= 0) return 0;
    return (progressCurrent / progressTarget).clamp(0, 1).toDouble();
  }

  factory AchievementModel.fromJson(Map<String, dynamic> json) {
    return AchievementModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      iconUrl: (json['iconUrl'] ?? '').toString(),
      xpValue: json['xpValue'] is num ? (json['xpValue'] as num).toInt() : (int.tryParse(json['xpValue']?.toString() ?? '') ?? 0),
      isUnlocked: json['isUnlocked'] == true,
      unlockedAt: json['unlockedAt'] != null
          ? DateTime.tryParse(json['unlockedAt'] as String)
          : null,
      category: AchievementCategory.values.firstWhere(
        (c) => c.name == json['category'],
        orElse: () => AchievementCategory.milestone,
      ),
      progressCurrent: json['progressCurrent'] is num ? (json['progressCurrent'] as num).toInt() : (int.tryParse(json['progressCurrent']?.toString() ?? '') ?? 0),
      progressTarget: json['progressTarget'] is num ? (json['progressTarget'] as num).toInt() : (int.tryParse(json['progressTarget']?.toString() ?? '') ?? 1),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'iconUrl': iconUrl,
    'xpValue': xpValue,
    'isUnlocked': isUnlocked,
    'unlockedAt': unlockedAt?.toIso8601String(),
    'category': category.name,
    'progressCurrent': progressCurrent,
    'progressTarget': progressTarget,
  };
}

class DailyMissionModel {
  final String id;
  final String title;
  final String description;
  final int xpReward;
  final bool isCompleted;
  final int progressCurrent;
  final int progressTarget;

  const DailyMissionModel({
    required this.id,
    required this.title,
    required this.description,
    required this.xpReward,
    required this.isCompleted,
    required this.progressCurrent,
    required this.progressTarget,
  });

  DailyMissionModel copyWith({
    String? id,
    String? title,
    String? description,
    int? xpReward,
    bool? isCompleted,
    int? progressCurrent,
    int? progressTarget,
  }) {
    return DailyMissionModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      xpReward: xpReward ?? this.xpReward,
      isCompleted: isCompleted ?? this.isCompleted,
      progressCurrent: progressCurrent ?? this.progressCurrent,
      progressTarget: progressTarget ?? this.progressTarget,
    );
  }

  double get completionRatio {
    if (isCompleted) return 1;
    if (progressTarget <= 0) return 0;
    return (progressCurrent / progressTarget).clamp(0, 1).toDouble();
  }

  factory DailyMissionModel.fromJson(Map<String, dynamic> json) {
    return DailyMissionModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      xpReward: json['xpReward'] is num ? (json['xpReward'] as num).toInt() : (int.tryParse(json['xpReward']?.toString() ?? '') ?? 0),
      isCompleted: json['isCompleted'] == true,
      progressCurrent: json['progressCurrent'] is num ? (json['progressCurrent'] as num).toInt() : (int.tryParse(json['progressCurrent']?.toString() ?? '') ?? 0),
      progressTarget: json['progressTarget'] is num ? (json['progressTarget'] as num).toInt() : (int.tryParse(json['progressTarget']?.toString() ?? '') ?? 1),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'xpReward': xpReward,
    'isCompleted': isCompleted,
    'progressCurrent': progressCurrent,
    'progressTarget': progressTarget,
  };
}

class TeamChallengeModel {
  final String id;
  final String title;
  final String objective;
  final int progressCurrent;
  final int progressTarget;
  final int contributorCount;
  final DateTime endsAt;

  const TeamChallengeModel({
    required this.id,
    required this.title,
    required this.objective,
    required this.progressCurrent,
    required this.progressTarget,
    required this.contributorCount,
    required this.endsAt,
  });

  double get completionRatio {
    if (progressTarget <= 0) return 0;
    return (progressCurrent / progressTarget).clamp(0, 1).toDouble();
  }

  factory TeamChallengeModel.fromJson(Map<String, dynamic> json) {
    return TeamChallengeModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      objective: (json['objective'] ?? '').toString(),
      progressCurrent: json['progressCurrent'] is num ? (json['progressCurrent'] as num).toInt() : (int.tryParse(json['progressCurrent']?.toString() ?? '') ?? 0),
      progressTarget: json['progressTarget'] is num ? (json['progressTarget'] as num).toInt() : (int.tryParse(json['progressTarget']?.toString() ?? '') ?? 1),
      contributorCount: json['contributorCount'] is num ? (json['contributorCount'] as num).toInt() : (int.tryParse(json['contributorCount']?.toString() ?? '') ?? 0),
      endsAt: DateTime.tryParse((json['endsAt'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'objective': objective,
    'progressCurrent': progressCurrent,
    'progressTarget': progressTarget,
    'contributorCount': contributorCount,
    'endsAt': endsAt.toIso8601String(),
  };
}

class XpProgressModel {
  final int level;
  final int totalXp;
  final int xpIntoCurrentLevel;
  final int xpNeededForNextLevel;
  final int weeklyXpTarget;
  final int weeklyXpEarned;

  const XpProgressModel({
    required this.level,
    required this.totalXp,
    required this.xpIntoCurrentLevel,
    required this.xpNeededForNextLevel,
    required this.weeklyXpTarget,
    required this.weeklyXpEarned,
  });

  double get levelProgressRatio {
    if (xpNeededForNextLevel <= 0) return 0;
    return (xpIntoCurrentLevel / xpNeededForNextLevel).clamp(0, 1).toDouble();
  }

  double get weeklyProgressRatio {
    if (weeklyXpTarget <= 0) return 0;
    return (weeklyXpEarned / weeklyXpTarget).clamp(0, 1).toDouble();
  }

  factory XpProgressModel.fromJson(Map<String, dynamic> json) {
    return XpProgressModel(
      level: json['level'] is num ? (json['level'] as num).toInt() : (int.tryParse(json['level']?.toString() ?? '') ?? 1),
      totalXp: json['totalXp'] is num ? (json['totalXp'] as num).toInt() : (int.tryParse(json['totalXp']?.toString() ?? '') ?? 0),
      xpIntoCurrentLevel: json['xpIntoCurrentLevel'] is num ? (json['xpIntoCurrentLevel'] as num).toInt() : (int.tryParse(json['xpIntoCurrentLevel']?.toString() ?? '') ?? 0),
      xpNeededForNextLevel: json['xpNeededForNextLevel'] is num ? (json['xpNeededForNextLevel'] as num).toInt() : (int.tryParse(json['xpNeededForNextLevel']?.toString() ?? '') ?? 100),
      weeklyXpTarget: json['weeklyXpTarget'] is num ? (json['weeklyXpTarget'] as num).toInt() : (int.tryParse(json['weeklyXpTarget']?.toString() ?? '') ?? 300),
      weeklyXpEarned: json['weeklyXpEarned'] is num ? (json['weeklyXpEarned'] as num).toInt() : (int.tryParse(json['weeklyXpEarned']?.toString() ?? '') ?? 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'level': level,
    'totalXp': totalXp,
    'xpIntoCurrentLevel': xpIntoCurrentLevel,
    'xpNeededForNextLevel': xpNeededForNextLevel,
    'weeklyXpTarget': weeklyXpTarget,
    'weeklyXpEarned': weeklyXpEarned,
  };
}

class NextBadgeProgressModel {
  final String badgeName;
  final String description;
  final int progressCurrent;
  final int progressTarget;
  final int xpReward;

  const NextBadgeProgressModel({
    required this.badgeName,
    required this.description,
    required this.progressCurrent,
    required this.progressTarget,
    required this.xpReward,
  });

  double get completionRatio {
    if (progressTarget <= 0) return 0;
    return (progressCurrent / progressTarget).clamp(0, 1).toDouble();
  }

  factory NextBadgeProgressModel.fromJson(Map<String, dynamic> json) {
    return NextBadgeProgressModel(
      badgeName: (json['badgeName'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      progressCurrent: json['progressCurrent'] is num ? (json['progressCurrent'] as num).toInt() : (int.tryParse(json['progressCurrent']?.toString() ?? '') ?? 0),
      progressTarget: json['progressTarget'] is num ? (json['progressTarget'] as num).toInt() : (int.tryParse(json['progressTarget']?.toString() ?? '') ?? 1),
      xpReward: json['xpReward'] is num ? (json['xpReward'] as num).toInt() : (int.tryParse(json['xpReward']?.toString() ?? '') ?? 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'badgeName': badgeName,
    'description': description,
    'progressCurrent': progressCurrent,
    'progressTarget': progressTarget,
    'xpReward': xpReward,
  };
}

class GamificationMutationResult {
  final int xpDelta;
  final int newTotalXp;
  final bool leveledUp;
  final int newLevel;
  final List<String> newAchievementIds;
  final List<String> newBadgeIds;
  final int? leaderboardBeforeRank;
  final int? leaderboardAfterRank;

  const GamificationMutationResult({
    required this.xpDelta,
    required this.newTotalXp,
    required this.leveledUp,
    required this.newLevel,
    this.newAchievementIds = const [],
    this.newBadgeIds = const [],
    this.leaderboardBeforeRank,
    this.leaderboardAfterRank,
  });

  static const empty = GamificationMutationResult(
    xpDelta: 0,
    newTotalXp: 0,
    leveledUp: false,
    newLevel: 0,
  );
}

class StreakModel {
  final int currentStreak;
  final int longestStreak;
  final List<DateTime> recentDays;

  const StreakModel({
    required this.currentStreak,
    required this.longestStreak,
    required this.recentDays,
  });

  factory StreakModel.fromJson(Map<String, dynamic> json) {
    return StreakModel(
      currentStreak: json['currentStreak'] is num ? (json['currentStreak'] as num).toInt() : (int.tryParse(json['currentStreak']?.toString() ?? '') ?? 0),
      longestStreak: json['longestStreak'] is num ? (json['longestStreak'] as num).toInt() : (int.tryParse(json['longestStreak']?.toString() ?? '') ?? 0),
      recentDays: (json['recentDays'] as List?)
          ?.map((d) => DateTime.tryParse(d?.toString() ?? ''))
          .whereType<DateTime>()
          .toList() ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'currentStreak': currentStreak,
    'longestStreak': longestStreak,
    'recentDays': recentDays.map((d) => d.toIso8601String()).toList(),
  };
}

class QuizModel {
  final String id;
  final String title;
  final String subjectId;
  final String subjectName;
  final String? chapterId;
  final int questionCount;
  final int xpReward;
  final String difficulty;

  const QuizModel({
    required this.id,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    this.chapterId,
    required this.questionCount,
    required this.xpReward,
    required this.difficulty,
  });

  factory QuizModel.fromJson(Map<String, dynamic> json) {
    return QuizModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      subjectId: (json['subjectId'] ?? '').toString(),
      subjectName: (json['subjectName'] ?? '').toString(),
      chapterId: json['chapterId'] as String?,
      questionCount: json['questionCount'] is num ? (json['questionCount'] as num).toInt() : (int.tryParse(json['questionCount']?.toString() ?? '') ?? 0),
      xpReward: json['xpReward'] is num ? (json['xpReward'] as num).toInt() : (int.tryParse(json['xpReward']?.toString() ?? '') ?? 0),
      difficulty: (json['difficulty'] ?? 'medium').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subjectId': subjectId,
    'subjectName': subjectName,
    'chapterId': chapterId,
    'questionCount': questionCount,
    'xpReward': xpReward,
    'difficulty': difficulty,
  };
}
