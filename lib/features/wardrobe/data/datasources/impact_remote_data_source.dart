import 'package:dio/dio.dart';

import 'package:staka/core/sharing/share_target.dart';
import 'package:staka/features/wardrobe/domain/models/impact.dart';

/// `GET /me/impact` and `GET /me/activity` (V2-5). Parsed by hand and
/// leniently: a missing number counts as 0, an unknown type as "other".
class ImpactRemoteDataSource {
  const new(this._dio);

  final Dio _dio;

  static const pageSize = 20;

  /// `{cards, verified, shares, views}`.
  Future<Impact> fetchImpact() async {
    final response = await _dio.get<Map<String, dynamic>>('/me/impact');
    final json = response.data!;
    int count(String key) => (json[key] as num?)?.toInt() ?? 0;
    return Impact(
      pieces: count('cards'),
      verifiedPieces: count('verified'),
      sharedPieces: count('shares'),
      totalViews: count('views'),
    );
  }

  /// The latest 100 events as one list (no paging). Rows carry only the
  /// tag's id, so names come from the shopper's own tags.
  Future<ActivityPage> fetchActivity(int page) async {
    final responses = await Future.wait([
      _dio.get<List<dynamic>>('/me/activity'),
      _dio.get<List<dynamic>>('/digital-cards/mine'),
    ]);
    final names = <String, String>{
      for (final card in responses[1].data ?? const <dynamic>[])
        if (card case {
          'id': final String id,
          'product': {'name': final String name},
        })
          id: name,
    };
    final items = [
      for (final item in responses[0].data ?? const <dynamic>[])
        activityItemFromJson(item as Map<String, dynamic>, names: names),
    ];
    return ActivityPage(items: items, total: items.length);
  }
}

/// `{id, type, channel, cardId?, createdAt}`; [names] maps a tag's id to
/// its product's name.
ActivityItem activityItemFromJson(
  Map<String, dynamic> json, {
  Map<String, String> names = const {},
}) {
  final cardId = json['cardId'] as String?;
  final channel = json['channel'] as String?;
  return ActivityItem(
    type: ActivityType.fromApi(json['type'] as String?),
    at: DateTime.parse((json['createdAt'] ?? json['at']) as String),
    cardId: cardId,
    productName: names[cardId],
    channel: switch (channel) {
      // Opened without a channel: nothing to say.
      null || 'direct' => null,
      _ =>
        ShareChannel.values.where((c) => c.apiName == channel).firstOrNull ??
            ShareChannel.other,
    },
  );
}
