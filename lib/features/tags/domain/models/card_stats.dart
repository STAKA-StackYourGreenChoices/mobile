import 'package:flutter/foundation.dart';

import 'package:staka/core/sharing/share_target.dart';

/// How a shared tag's link is doing, `GET /me/cards/:id/stats` (V2-5).
@immutable
class CardStats {
  const new({
    required this.views,
    required this.viewsByChannel,
    required this.clicks,
  });

  /// `{views, viewsByChannel: {channel: n}, clicks}`; a channel the app
  /// doesn't know (or none) counts as [ShareChannel.other].
  factory fromJson(Map<String, dynamic> json) {
    final byChannel = <ShareChannel, int>{};
    final raw = json['viewsByChannel'] as Map<String, dynamic>? ?? const {};
    for (final MapEntry(:key, :value) in raw.entries) {
      final channel =
          ShareChannel.values.where((c) => c.apiName == key).firstOrNull ??
          ShareChannel.other;
      byChannel[channel] =
          (byChannel[channel] ?? 0) + ((value as num?)?.toInt() ?? 0);
    }
    return CardStats(
      views: (json['views'] as num?)?.toInt() ?? 0,
      viewsByChannel: byChannel,
      clicks: (json['clicks'] as num?)?.toInt() ?? 0,
    );
  }

  /// The API's counts: `[{type, channel, _count: {_all}}]`. Views are
  /// the `VIEW` rows; a view without a channel (`direct`) or with one the
  /// app doesn't know counts as [ShareChannel.other]. The API counts no
  /// visits to the brand yet, so [clicks] is 0.
  factory fromRows(List<dynamic> rows) {
    final byChannel = <ShareChannel, int>{};
    var views = 0;
    for (final row in rows) {
      if (row case {
        'type': 'VIEW',
        'channel': final String? key,
        '_count': {'_all': final num count},
      }) {
        final channel =
            ShareChannel.values.where((c) => c.apiName == key).firstOrNull ??
            ShareChannel.other;
        byChannel[channel] = (byChannel[channel] ?? 0) + count.toInt();
        views += count.toInt();
      }
    }
    return CardStats(views: views, viewsByChannel: byChannel, clicks: 0);
  }

  final int views;
  final Map<ShareChannel, int> viewsByChannel;

  /// Taps from the public page through to the brand's shop.
  final int clicks;

  /// Channels with views, most first.
  List<(ShareChannel, int)> get channelsByViews => [
    for (final MapEntry(:key, :value) in viewsByChannel.entries)
      if (value > 0) (key, value),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
}
