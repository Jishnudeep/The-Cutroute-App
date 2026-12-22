enum ReviewType {
  dailyWorkout('daily_workout'),
  dailyMeal('daily_meal'),
  weekly('weekly');

  final String wire;
  const ReviewType(this.wire);

  static ReviewType fromWire(String raw) {
    return ReviewType.values.firstWhere(
      (e) => e.wire == raw,
      orElse: () => ReviewType.dailyWorkout,
    );
  }
}

class Review {
  final String id;
  final ReviewType reviewType;
  final String date;
  final String reviewText;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Review({
    required this.id,
    required this.reviewType,
    required this.date,
    required this.reviewText,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Review.fromJson(Map<String, dynamic> json) {
    return Review(
      id: json['id'] as String,
      reviewType: ReviewType.fromWire(json['review_type'] as String),
      date: json['date'] as String,
      reviewText: json['review_text'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class ReviewQuota {
  final int dailyLimit;
  final int remaining;

  const ReviewQuota({required this.dailyLimit, required this.remaining});

  factory ReviewQuota.fromJson(Map<String, dynamic> json) {
    return ReviewQuota(
      dailyLimit: (json['daily_limit'] as num).toInt(),
      remaining: (json['remaining'] as num).toInt(),
    );
  }
}
