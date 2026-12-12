import 'package:flutter/foundation.dart';

/// Why points came or went (V2-6). The API's names are fixed: keep
/// [apiName] as is; anything else is [other].
enum PointsReason {
  pieceVerified('PIECE_VERIFIED'),
  firstShare('FIRST_SHARE'),
  wardrobeShared('WARDROBE_SHARED'),
  views('TEN_VIEWS'),
  phoneVerified('PHONE_VERIFIED'),
  redeemed('REDEEMED'),
  reversed('REVERSED'),
  expired('EXPIRED'),
  adjusted('ADJUSTMENT'),
  other('');

  new(this.apiName);

  final String apiName;

  static PointsReason fromApi(String? name) =>
      values.firstWhere((r) => r.apiName == name, orElse: () => other);
}

/// One line of the points history.
@immutable
class PointsEntry {
  const new({
    required this.delta,
    required this.reason,
    required this.at,
    this.expiresAt,
    this.productName,
    this.rewardTitle,
    this.note,
  });

  /// Positive when earned, negative when used, taken back or expired.
  final int delta;
  final PointsReason reason;
  final DateTime at;
  final DateTime? expiresAt;

  /// The piece it was for, if any.
  final String? productName;

  /// The reward it paid for, if any.
  final String? rewardTitle;

  /// An admin's note on an adjustment.
  final String? note;
}

/// `GET /me/points`: the balance, what expires next, and a page of entries.
@immutable
class PointsPage {
  const new({
    required this.balance,
    required this.entries,
    required this.total,
    this.expiringPoints = 0,
    this.expiringOn,
  });

  final int balance;
  final List<PointsEntry> entries;
  final int total;

  /// Points that expire next, on [expiringOn]; 0 when none soon.
  final int expiringPoints;
  final DateTime? expiringOn;
}

/// One way to earn points ("How to earn"), from the active rules.
@immutable
class EarnRule {
  const new({required this.reason, this.points, this.dailyCap});

  final PointsReason reason;

  /// Null where the API doesn't tell shoppers (it has no public rules).
  final int? points;

  /// At most this many a day, e.g. for views.
  final int? dailyCap;
}

int _int(Object? value) => (value as num?)?.toInt() ?? 0;

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value) : null;

/// `GET /me/points`: `{balance, entries: [entry]}`, the latest 100 entries.
/// What expires next is worked out here: the unspent credits with the
/// earliest expiry day.
/// [names] maps a tag's id to its product's name, for the sentences.
PointsPage pointsPageFromJson(
  Map<String, dynamic> body, {
  Map<String, String> names = const {},
}) {
  final raw = [
    for (final entry in body['entries'] as List<dynamic>? ?? const [])
      entry as Map<String, dynamic>,
  ];
  DateTime? soonest;
  var expiring = 0;
  for (final entry in raw) {
    final expires = _date(entry['expiresAt']);
    final left = _int(entry['remaining']);
    if (expires == null || left <= 0 || entry['reversedAt'] != null) continue;
    final day = DateTime(expires.year, expires.month, expires.day);
    if (soonest == null || day.isBefore(soonest)) {
      soonest = day;
      expiring = left;
    } else if (day == soonest) {
      expiring += left;
    }
  }
  final entries = [
    for (final entry in raw) pointsEntryFromJson(entry, names: names),
  ];
  return PointsPage(
    balance: _int(body['balance']),
    expiringPoints: expiring,
    expiringOn: soonest,
    entries: entries,
    total: entries.length,
  );
}

/// One ledger row: `{amount, remaining, ruleKey?, actionKey, reason?,
/// expiresAt?, reversedAt?, createdAt}`. Earned points carry their rule's
/// key; the rest are told apart by `actionKey` (`spend:…:redeem:…`,
/// `reverse:…`, `expire:…`, `adjust:…`). `reason` is free text: the
/// admin's note on an adjustment, or why points were taken back.
/// An earn's `actionKey` ends with the tag it was for
/// (`earn:<user>:PIECE_VERIFIED:<cardId>`), named from [names].
PointsEntry pointsEntryFromJson(
  Map<String, dynamic> json, {
  Map<String, String> names = const {},
}) {
  final reason = _reasonOf(json);
  final action = json['actionKey'] as String? ?? '';
  final text = json['reason'] as String?;
  return PointsEntry(
    delta: _int(json['amount']),
    reason: reason,
    at: DateTime.parse(json['createdAt'] as String),
    expiresAt: _date(json['expiresAt']),
    productName: names[action.split(':').last],
    note: switch (reason) {
      PointsReason.adjusted ||
      PointsReason.reversed ||
      PointsReason.other => text,
      _ => null,
    },
  );
}

PointsReason _reasonOf(Map<String, dynamic> json) {
  if (json['ruleKey'] case final String rule) return PointsReason.fromApi(rule);
  final action = json['actionKey'] as String? ?? '';
  return switch (action) {
    _ when action.startsWith('expire:') => PointsReason.expired,
    _ when action.startsWith('reverse:') => PointsReason.reversed,
    _ when action.startsWith('adjust:') => PointsReason.adjusted,
    _ when action.contains(':redeem:') => PointsReason.redeemed,
    _ => PointsReason.other,
  };
}
