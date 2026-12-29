class AiChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final List<String>? sources;

  const AiChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.sources,
  });

  factory AiChatMessage.fromBackendResponse(Map<String, dynamic> json) {
    return AiChatMessage(
      text: (json['answer'] ?? '').toString(),
      isUser: false,
      timestamp: DateTime.now(),
      sources: parseSources(json['sources']),
    );
  }

  /// The engine returns `sources` as a list of objects
  /// (`{title, topic_id, score}`), so a blind `.cast<String>()` throws. Pull
  /// out the human-readable titles, tolerating either objects or plain strings.
  static List<String>? parseSources(dynamic raw) {
    if (raw is! List || raw.isEmpty) return null;
    final titles = <String>[];
    for (final s in raw) {
      if (s is Map && s['title'] != null) {
        final t = s['title'].toString().trim();
        if (t.isNotEmpty) titles.add(t);
      } else if (s is String && s.trim().isNotEmpty) {
        titles.add(s.trim());
      }
    }
    return titles.isEmpty ? null : titles;
  }
}

class LearningPathItemModel {
  final String topicId;
  final String topicName;
  final double currentMastery;
  final double targetMastery;
  final int sequenceOrder;
  final bool isCompleted;
  final String? explanation;
  final bool isBookmarked;

  const LearningPathItemModel({
    required this.topicId,
    required this.topicName,
    required this.currentMastery,
    required this.targetMastery,
    required this.sequenceOrder,
    required this.isCompleted,
    this.explanation,
    this.isBookmarked = false,
  });

  // Legacy getters for backward compatibility
  int get step => sequenceOrder;
  String get title => topicName;
  String get subject => '';
  String get duration => '';
  double get progress => currentMastery;
  bool get isActive => !isCompleted;

  LearningPathItemModel copyWith({
    String? topicId,
    String? topicName,
    double? currentMastery,
    double? targetMastery,
    int? sequenceOrder,
    bool? isCompleted,
    String? explanation,
    bool? isBookmarked,
  }) {
    return LearningPathItemModel(
      topicId: topicId ?? this.topicId,
      topicName: topicName ?? this.topicName,
      currentMastery: currentMastery ?? this.currentMastery,
      targetMastery: targetMastery ?? this.targetMastery,
      sequenceOrder: sequenceOrder ?? this.sequenceOrder,
      isCompleted: isCompleted ?? this.isCompleted,
      explanation: explanation ?? this.explanation,
      isBookmarked: isBookmarked ?? this.isBookmarked,
    );
  }

  factory LearningPathItemModel.fromJson(Map<String, dynamic> json) {
    return LearningPathItemModel(
      topicId: json['topic_id'] as String,
      topicName: json['topic_name'] as String,
      currentMastery: (json['current_mastery'] as num).toDouble(),
      targetMastery: (json['target_mastery'] as num).toDouble(),
      sequenceOrder: json['sequence_order'] as int,
      isCompleted: json['is_completed'] as bool,
      explanation: json['explanation'] as String?,
      isBookmarked: json['is_bookmarked'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'topic_id': topicId,
    'topic_name': topicName,
    'current_mastery': currentMastery,
    'target_mastery': targetMastery,
    'sequence_order': sequenceOrder,
    'is_completed': isCompleted,
    'explanation': explanation,
    'is_bookmarked': isBookmarked,
  };
}

class ResourceRecommendationModel {
  final String type;
  final String title;
  final String? url;
  final String difficulty;
  final String? description;
  final String? resourceId;

  const ResourceRecommendationModel({
    required this.type,
    required this.title,
    this.url,
    required this.difficulty,
    this.description,
    this.resourceId,
  });

  // Legacy getters for backward compatibility
  String get id => resourceId ?? url ?? title;
  String get estimatedTime => '15 min';
  String get level => difficulty;

  factory ResourceRecommendationModel.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['url']?.toString().trim();
    final rawId =
        (json['id'] ?? json['resource_id'])?.toString().trim();
    return ResourceRecommendationModel(
      type: json['type'] as String,
      title: json['title'] as String,
      url: (rawUrl == null || rawUrl.isEmpty) ? null : rawUrl,
      difficulty: json['difficulty'] as String,
      description: json['description'] as String?,
      resourceId: (rawId == null || rawId.isEmpty) ? null : rawId,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'title': title,
    'url': url,
    'difficulty': difficulty,
    'description': description,
    'id': resourceId,
  };
}

class EvaluateInsightModel {
  final String title;
  final String summary;
  final String recommendation;

  const EvaluateInsightModel({
    required this.title,
    required this.summary,
    required this.recommendation,
  });

  factory EvaluateInsightModel.fromJson(Map<String, dynamic> json) {
    return EvaluateInsightModel(
      title: json['title'] as String,
      summary: json['summary'] as String,
      recommendation: json['recommendation'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'summary': summary,
    'recommendation': recommendation,
  };
}

class AiAssistantData {
  final List<LearningPathItemModel> learningPath;
  final List<ResourceRecommendationModel> resources;
  final List<EvaluateInsightModel> insights;

  const AiAssistantData({
    required this.learningPath,
    required this.resources,
    required this.insights,
  });

  factory AiAssistantData.fromJson(Map<String, dynamic> json) {
    return AiAssistantData(
      learningPath: (json['learningPath'] as List)
          .map((e) => LearningPathItemModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      resources: (json['resources'] as List)
          .map(
            (e) =>
                ResourceRecommendationModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      insights: (json['insights'] as List)
          .map((e) => EvaluateInsightModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'learningPath': learningPath.map((e) => e.toJson()).toList(),
    'resources': resources.map((e) => e.toJson()).toList(),
    'insights': insights.map((e) => e.toJson()).toList(),
  };
}
