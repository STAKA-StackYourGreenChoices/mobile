import 'dart:async';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:staka/core/logging/app_logger.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/sharing/share_target.dart';

part 'event_tracker.g.dart';

/// Event types the app sends itself (`POST /events`, V2-5); the API
/// records the rest where they happen. It takes only these two, always
/// for one of the shopper's own tags.
abstract final class AnalyticsEvents {
  static const scan = 'SCAN';
  static const shared = 'SHARED';
}

/// The channels `POST /events` accepts; any other becomes `other`.
const _apiChannels = {'whatsapp', 'instagram', 'facebook'};

/// Tells the API what the shopper did that it can't see. Fire and forget:
/// never awaited, never shown, never breaks a screen.
abstract interface class EventTracker {
  /// A code scanned or typed on the Scan tab: [known] when a partner
  /// brand has the product. Not sent: the API counts a scan only once it
  /// is a tag ([addedFromScan]).
  void scanned(String gtin, {required bool known});

  /// A scanned piece was added to the wardrobe as [cardId].
  void addedFromScan(String cardId);

  void shareClicked(ShareChannel channel, {String? cardId});
}

@riverpod
EventTracker eventTracker(Ref ref) => ApiEventTracker(ref.watch(dioProvider));

class ApiEventTracker implements EventTracker {
  const new(this._dio);

  final Dio _dio;

  @override
  void scanned(String gtin, {required bool known}) {}

  @override
  void addedFromScan(String cardId) => _send({
    'type': AnalyticsEvents.scan,
    'cardId': cardId,
    'channel': 'direct',
  });

  /// Only a tag's share counts (the API needs the card); a wardrobe share
  /// isn't sent.
  @override
  void shareClicked(ShareChannel channel, {String? cardId}) {
    if (cardId == null) return;
    _send({
      'type': AnalyticsEvents.shared,
      'cardId': cardId,
      'channel': _apiChannels.contains(channel.apiName)
          ? channel.apiName
          : 'other',
    });
  }

  void _send(Map<String, Object> body) => unawaited(
    _dio
        .post<void>('/events', data: body)
        .then<void>(
          (_) {},
          onError: (Object error) =>
              AppLogger.debug('Event ${body['type']} not sent: $error'),
        ),
  );
}
