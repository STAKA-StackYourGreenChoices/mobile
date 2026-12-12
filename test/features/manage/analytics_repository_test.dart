import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staka/core/error/result.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/sharing/share_target.dart';
import 'package:staka/features/manage/analytics/data/analytics_repository.dart';
import 'package:staka/features/manage/analytics/domain/analytics_report.dart';
import 'package:staka/features/manage/shared/manage_scope.dart';

import '../../helpers/fake_http_adapter.dart';

AnalyticsRepository _repository(FakeHttpAdapter adapter, ManageScope scope) {
  final container = ProviderContainer(
    overrides: [
      dioProvider.overrideWithValue(
        Dio(BaseOptions(baseUrl: 'http://api.test'))
          ..httpClientAdapter = adapter,
      ),
    ],
  );
  addTearDown(container.dispose);
  return container.read(analyticsRepositoryProvider(scope));
}

final _from = DateTime(2026, 10, 27);
final _to = DateTime(2026, 11, 25);

void main() {
  test('admin: reads groupBy counts, channels and top products', () async {
    final adapter = FakeHttpAdapter([
      json(200, [
        {
          'type': 'SCAN',
          '_count': {'_all': 100},
        },
        {
          'type': 'SHARED',
          '_count': {'_all': 10},
        },
        {
          'type': 'VIEW',
          '_count': {'_all': 40},
        },
      ]),
      json(200, [
        {
          'channel': 'whatsapp',
          '_count': {'_all': 9},
        },
        {
          'channel': 'direct',
          '_count': {'_all': 3},
        },
        {
          'channel': 'tiktok',
          '_count': {'_all': 2},
        },
      ]),
      json(200, [
        {'productId': 'p1', 'name': 'Organic Cotton Tee', 'events': 40},
        {'name': 'no id, skipped'},
      ]),
    ]);

    final report = (await _repository(adapter, const AdminScope()).fetchReport(
      from: _from,
      to: _to,
      brandId: 'b1',
    ) as Ok<AnalyticsReport>).value;

    expect(adapter.requests.map((r) => r.uri.path), [
      '/admin/analytics/funnel',
      '/admin/analytics/channels',
      '/admin/analytics/top-products',
    ]);
    expect(adapter.requests.first.uri.queryParameters, {
      'from': '2026-10-27',
      'to': '2026-11-25',
      'brandId': 'b1',
    });
    // Only the steps the API records.
    expect(report.funnel.keys, [
      FunnelStep.scans,
      FunnelStep.shared,
      FunnelStep.viewed,
    ]);
    expect(report.count(FunnelStep.scans), 100);
    expect(report.count(FunnelStep.viewed), 40);
    expect(report.sharesByChannel, isEmpty);
    expect(report.viewsByChannel, {
      ShareChannel.whatsapp: 9,
      ShareChannel.other: 5,
    });
    final top = report.topProducts.single;
    expect(top.name, 'Organic Cotton Tee');
    expect(top.scans, 40);
  });

  test('brand: its own paths; nothing yet is an empty report', () async {
    final adapter = FakeHttpAdapter([
      json(200, <Object>[]),
      json(200, <Object>[]),
      json(200, <Object>[]),
    ]);

    final report = (await _repository(
      adapter,
      const BrandScope('b 1'),
    ).fetchReport(from: _from, to: _to) as Ok<AnalyticsReport>).value;

    expect(adapter.requests.first.uri.path, '/brand/b%201/analytics/funnel');
    expect(
      adapter.requests.first.uri.queryParameters.containsKey('brandId'),
      isFalse,
    );
    expect(report.isEmpty, isTrue);
  });
}
