import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staka/core/error/result.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/sharing/share_target.dart';
import 'package:staka/features/tags/data/repositories/tag_repository_impl.dart';
import 'package:staka/features/tags/domain/models/card_stats.dart';
import 'package:staka/features/wardrobe/data/repositories/impact_repository_impl.dart';
import 'package:staka/features/wardrobe/domain/models/impact.dart';

import '../../helpers/fake_http_adapter.dart';

ProviderContainer _container(FakeHttpAdapter adapter) {
  final container = ProviderContainer(
    overrides: [
      dioProvider.overrideWithValue(
        Dio(BaseOptions(baseUrl: 'http://api.test'))
          ..httpClientAdapter = adapter,
      ),
      webDioProvider.overrideWithValue(
        Dio()..httpClientAdapter = FakeHttpAdapter([]),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('reads the impact summary; carbon and points are not sent', () async {
    final adapter = FakeHttpAdapter([
      json(200, {'cards': 4, 'verified': 3, 'shares': 2, 'views': 128}),
    ]);
    final repository = _container(adapter).read(impactRepositoryProvider);

    final impact = (await repository.fetchImpact() as Ok<Impact>).value;

    expect(adapter.requests.single.uri.path, '/me/impact');
    expect(impact.pieces, 4);
    expect(impact.verifiedPieces, 3);
    expect(impact.sharedPieces, 2);
    expect(impact.totalViews, 128);
    expect(impact.carbonGramsOwned, isNull);
    expect(impact.points, isNull);
  });

  test('reads the raw events, naming pieces from the shopper tags', () async {
    final adapter = FakeHttpAdapter([
      json(200, [
        {
          'id': 'e1',
          'type': 'SHARED',
          'channel': 'whatsapp',
          'cardId': 'c1',
          'createdAt': '2026-11-20T10:00:00.000Z',
        },
        {
          'id': 'e2',
          'type': 'VIEW',
          'channel': 'direct',
          'cardId': 'c2',
          'createdAt': '2026-11-21T10:00:00.000Z',
        },
        {
          'id': 'e3',
          'type': 'SOMETHING_NEW',
          'channel': 'tiktok',
          'cardId': null,
          'createdAt': '2026-11-22T10:00:00.000Z',
        },
      ]),
      json(200, [
        {
          'id': 'c1',
          'product': {'name': 'Organic Cotton Tee'},
        },
      ]),
    ]);
    final repository = _container(adapter).read(impactRepositoryProvider);

    final page = (await repository.fetchActivity(1) as Ok<ActivityPage>).value;

    expect(adapter.requests.map((r) => r.uri.path), [
      '/me/activity',
      '/digital-cards/mine',
    ]);
    expect(page.total, 3);
    expect(page.items.map((i) => i.type), [
      ActivityType.shareClicked,
      ActivityType.tagViewed,
      ActivityType.other,
    ]);
    expect(page.items[0].productName, 'Organic Cotton Tee');
    expect(page.items[0].channel, ShareChannel.whatsapp);
    expect(page.items[1].cardId, 'c2');
    expect(page.items[1].productName, isNull);
    expect(page.items[1].channel, isNull);
    expect(page.items[2].channel, ShareChannel.other);
    expect(page.items[2].at, DateTime.utc(2026, 11, 22, 10));
  });

  test("reads a tag's view counts; unknown channels count as other", () async {
    final adapter = FakeHttpAdapter([
      json(200, [
        {
          'type': 'VIEW',
          'channel': 'whatsapp',
          '_count': {'_all': 12},
        },
        {
          'type': 'VIEW',
          'channel': 'tiktok',
          '_count': {'_all': 4},
        },
        {
          'type': 'VIEW',
          'channel': 'direct',
          '_count': {'_all': 1},
        },
        {
          'type': 'SHARED',
          'channel': 'facebook',
          '_count': {'_all': 3},
        },
      ]),
    ]);
    final repository = _container(adapter).read(tagRepositoryProvider);

    final stats = (await repository.fetchStats('c1') as Ok<CardStats>).value;

    expect(adapter.requests.single.uri.path, '/me/cards/c1/stats');
    expect(stats.views, 17);
    expect(stats.clicks, 0);
    expect(stats.channelsByViews, [
      (ShareChannel.whatsapp, 12),
      (ShareChannel.other, 5),
    ]);
  });
}
