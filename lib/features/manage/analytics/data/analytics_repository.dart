import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:staka/core/error/result.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/network/guard_api.dart';
import 'package:staka/core/sharing/share_target.dart';
import 'package:staka/features/manage/analytics/domain/analytics_report.dart';
import 'package:staka/features/manage/shared/manage_scope.dart';

part 'analytics_repository.g.dart';

/// Funnel, channels and top products (V2-5): every brand's for admins
/// (`/admin/analytics/*`), a brand's own for its team
/// (`/brand/:brandId/analytics/*`).
abstract interface class AnalyticsRepository {
  /// [from] and [to] are whole days, both included. [brandId] narrows an
  /// admin's figures to one brand.
  Future<Result<AnalyticsReport>> fetchReport({
    required DateTime from,
    required DateTime to,
    String? brandId,
  });
}

@riverpod
AnalyticsRepository analyticsRepository(Ref ref, ManageScope scope) =>
    ApiAnalyticsRepository(ref.watch(dioProvider), scope);

class ApiAnalyticsRepository implements AnalyticsRepository {
  const new(this._dio, this._scope);

  final Dio _dio;
  final ManageScope _scope;

  static const topProductCount = 5;
  static final _day = DateFormat('yyyy-MM-dd');

  String _path(String name) => switch (_scope) {
    AdminScope() => '/admin/analytics/$name',
    BrandScope(:final brandId) =>
      '/brand/${Uri.encodeComponent(brandId)}/analytics/$name',
  };

  @override
  Future<Result<AnalyticsReport>> fetchReport({
    required DateTime from,
    required DateTime to,
    String? brandId,
  }) => guardApi(() async {
    final query = {
      'from': _day.format(from),
      'to': _day.format(to),
      'brandId': ?brandId,
    };
    // The API counts all time for now (it ignores the dates) and answers
    // with Prisma groupBy rows: `[{type | channel, _count: {_all}}]`.
    final (funnel, channels, top) = await (
      _dio.get<List<dynamic>>(_path('funnel'), queryParameters: query),
      _dio.get<List<dynamic>>(_path('channels'), queryParameters: query),
      _dio.get<Object>(_path('top-products'), queryParameters: query),
    ).wait;
    final byType = _counts(funnel.data, 'type');
    return AnalyticsReport(
      // Only the steps the API records; a scan is counted when the piece
      // is added (the app sends it then).
      funnel: {
        FunnelStep.scans: byType['SCAN'] ?? 0,
        FunnelStep.shared: byType['SHARED'] ?? 0,
        FunnelStep.viewed: byType['VIEW'] ?? 0,
      },
      // Channels aren't split into shares and views by the API.
      sharesByChannel: const {},
      viewsByChannel: _byChannel(_counts(channels.data, 'channel')),
      topProducts: [
        for (final item in switch (top.data) {
          final List<dynamic> list => list,
          {'items': final List<dynamic> list} => list,
          _ => const <dynamic>[],
        }.take(topProductCount))
          ?_topProduct(item),
      ],
    );
  });

  static int _int(Object? value) => (value as num?)?.toInt() ?? 0;

  /// `[{<key>: name, _count: {_all: n}}]` as `{name: n}`.
  static Map<String, int> _counts(List<dynamic>? rows, String key) => {
    for (final row in rows ?? const <dynamic>[])
      if (row case {'_count': {'_all': final num count}})
        '${(row as Map<String, dynamic>)[key]}': count.toInt(),
  };

  /// `{whatsapp: 12, ...}`; names the app doesn't know (and `direct`, no
  /// channel) count as "other".
  static Map<ShareChannel, int> _byChannel(Map<String, int> json) {
    final counts = <ShareChannel, int>{};
    for (final MapEntry(:key, :value) in json.entries) {
      final channel =
          ShareChannel.values.where((c) => c.apiName == key).firstOrNull ??
          ShareChannel.other;
      counts[channel] = (counts[channel] ?? 0) + _int(value);
    }
    return counts;
  }

  /// The API's `{productId, name, events}` (all events on its tags);
  /// `{product: {id, name, brand: {name}}, scans, verified, shared}` too.
  static TopProduct? _topProduct(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final product = json['product'] as Map<String, dynamic>? ?? json;
    final id = product['id'] as String? ?? json['productId'] as String?;
    if (id == null) return null;
    final brand = product['brand'] as Map<String, dynamic>?;
    return TopProduct(
      id: id,
      name: product['name'] as String? ?? '',
      brandName: brand?['name'] as String? ?? json['brandName'] as String?,
      scans: _int(json['scans'] ?? json['events']),
      verified: _int(json['verified']),
      shared: _int(json['shared']),
    );
  }
}
