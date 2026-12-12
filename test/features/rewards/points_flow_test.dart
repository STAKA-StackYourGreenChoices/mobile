import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staka/core/auth/auth_tokens.dart';
import 'package:staka/core/error/failure.dart';
import 'package:staka/core/error/result.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/rewards/points.dart';
import 'package:staka/features/rewards/data/points_repository.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/brand_portal_fakes.dart';
import '../../helpers/fake_http_adapter.dart';
import '../../helpers/points_fakes.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_full_app.dart';

const _tokens = AuthTokens(accessToken: 'a', refreshToken: 'r');

Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

Future<void> _openRewards(
  WidgetTester tester,
  FakePointsRepository points, {
  double height = 2400,
}) async {
  usePhoneScreen(tester, height: height);
  await pumpApp(
    tester,
    tokens: _tokens,
    replies: [json(200, userJson())],
    points: points,
  );
  await tester.tap(_tab('Rewards'));
  await tester.pumpAndSettle();
}

PointsRepository _api(FakeHttpAdapter adapter) {
  final container = ProviderContainer(
    overrides: [
      dioProvider.overrideWithValue(
        Dio(BaseOptions(baseUrl: 'http://api.test'))
          ..httpClientAdapter = adapter,
      ),
    ],
  );
  addTearDown(container.dispose);
  return container.read(pointsRepositoryProvider);
}

void main() {
  group('Rewards tab', () {
    testWidgets('balance, what expires next and how to earn', (tester) async {
      await _openRewards(
        tester,
        FakePointsRepository(
          pages: {1: Ok(samplePoints())},
          rules: const Ok(sampleRules),
        ),
      );

      expect(find.text('1,240 points', findRichText: true), findsOneWidget);
      expect(find.text('120 points expire on 12 Jan 2027'), findsOneWidget);
      expect(find.text('How to earn'), findsOneWidget);
      expect(find.text('Prove a piece is yours'), findsOneWidget);
      expect(find.text('Up to 50 points a day'), findsOneWidget);
    });

    testWidgets('no "How to earn" when the rules cannot load', (tester) async {
      await _openRewards(
        tester,
        FakePointsRepository(pages: {1: Ok(samplePoints())}),
      );

      expect(find.text('1,240 points', findRichText: true), findsOneWidget);
      expect(find.text('How to earn'), findsNothing);
    });

    testWidgets('a failed balance can be retried', (tester) async {
      final points = FakePointsRepository(
        pages: {1: const Err(NetworkFailure())},
      );
      await _openRewards(tester, points);

      expect(find.text('Try again'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(points.fetchedPages, [1, 1]);
    });
  });

  group('history', () {
    testWidgets('each entry says what happened', (tester) async {
      await _openRewards(
        tester,
        FakePointsRepository(pages: {1: Ok(samplePoints())}),
      );
      await tester.tap(find.text('See your points history'));
      await tester.pumpAndSettle();

      expect(find.text('Organic Cotton Tee was verified'), findsOneWidget);
      expect(find.text('+50 points'), findsOneWidget);
      expect(find.text('20 Nov 2026 · expires 20 Nov 2027'), findsOneWidget);
      expect(find.text('Used for ₹200 off at Terra Threads'), findsOneWidget);
      expect(find.text('−500 points'), findsOneWidget);
      expect(find.text('Sorry for the late check.'), findsOneWidget);
      expect(find.text('Points expired'), findsOneWidget);
    });

    testWidgets('loads more as you scroll', (tester) async {
      final first = [
        for (var n = 1; n <= 20; n++)
          PointsEntry(
            delta: 5,
            reason: PointsReason.views,
            at: DateTime.utc(2026, 11, 20),
            productName: 'Piece $n',
          ),
      ];
      final points = FakePointsRepository(
        pages: {
          1: Ok(samplePoints(entries: first, total: 21)),
          2: Ok(
            samplePoints(
              entries: [
                PointsEntry(
                  delta: 10,
                  reason: PointsReason.phoneVerified,
                  at: DateTime.utc(2026, 11, 2),
                ),
              ],
              total: 21,
            ),
          ),
        },
      );
      await _openRewards(tester, points, height: 800);
      await tester.tap(find.text('See your points history'));
      await tester.pumpAndSettle();

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -4000),
        3000,
      );
      await tester.pumpAndSettle();

      expect(points.fetchedPages.last, 2);
      expect(find.text('You verified your phone number'), findsOneWidget);
    });

    testWidgets('no points yet', (tester) async {
      await _openRewards(tester, FakePointsRepository());
      await tester.tap(find.text('See your points history'));
      await tester.pumpAndSettle();

      expect(find.text('No points yet'), findsOneWidget);
    });
  });

  testWidgets('an admin in a brand opens it from the Admin hub', (
    tester,
  ) async {
    usePhoneScreen(tester, height: 2400);
    await pumpApp(
      tester,
      tokens: _tokens,
      replies: [
        json(200, {
          ...memberUserJson([membershipJson()]),
          'role': 'ADMIN',
        }),
      ],
    );

    expect(_tab('Brand'), findsNothing);
    await tester.tap(_tab('Admin'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Your brand'));
    await tester.tap(find.text('Your brand'));
    await tester.pumpAndSettle();

    expect(find.text('Terra Threads'), findsWidgets);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    // Admin stays lit: Wardrobe, Scan, Rewards, Admin, Account.
    expect(bar.selectedIndex, 3);
  });

  group('PointsRepository', () {
    test('reads the balance, the latest entries and what expires', () async {
      final adapter = FakeHttpAdapter([
        json(200, {
          'balance': 1240,
          'entries': [
            {
              'id': 'p1',
              'amount': 50,
              'remaining': 50,
              'ruleKey': 'PIECE_VERIFIED',
              'actionKey': 'earn:u1:PIECE_VERIFIED:c1',
              'reason': null,
              'createdAt': '2026-11-20T10:00:00.000Z',
              'expiresAt': '2027-01-12T10:00:00.000Z',
              'reversedAt': null,
            },
            {
              'id': 'p2',
              'amount': 70,
              'remaining': 70,
              'ruleKey': 'FIRST_SHARE',
              'actionKey': 'earn:u1:FIRST_SHARE',
              'createdAt': '2026-11-19T10:00:00.000Z',
              'expiresAt': '2027-01-12T18:00:00.000Z',
            },
            {
              'id': 'p3',
              'amount': -500,
              'remaining': 0,
              'ruleKey': null,
              'actionKey': 'spend:u1:redeem:r1',
              'createdAt': '2026-11-12T10:00:00.000Z',
            },
            {
              'id': 'p4',
              'amount': 3,
              'remaining': 3,
              'actionKey': 'mystery:1',
              'reason': 'Something new',
              'createdAt': '2026-11-11T10:00:00.000Z',
              'expiresAt': '2027-06-01T10:00:00.000Z',
            },
          ],
        }),
        json(200, [
          {
            'id': 'c1',
            'product': {'name': 'Organic Cotton Tee'},
          },
        ]),
      ]);

      final page = (await _api(adapter).fetchPoints(1) as Ok<PointsPage>).value;

      expect(adapter.requests.map((r) => r.uri.path), [
        '/me/points',
        '/digital-cards/mine',
      ]);
      expect(adapter.requests.first.uri.queryParameters, isEmpty);
      expect(page.balance, 1240);
      // Both credits that run out on the soonest day.
      expect(page.expiringPoints, 120);
      expect(page.expiringOn, DateTime(2027, 1, 12));
      expect(page.total, 4);
      final [verified, shared, redeemed, other] = page.entries;
      expect(verified.reason, PointsReason.pieceVerified);
      expect(verified.delta, 50);
      expect(verified.productName, 'Organic Cotton Tee');
      expect(shared.reason, PointsReason.firstShare);
      expect(redeemed.reason, PointsReason.redeemed);
      expect(redeemed.delta, -500);
      expect(other.reason, PointsReason.other);
      expect(other.note, 'Something new');
    });

    test('nothing expiring; fixed earn rules, no numbers', () async {
      final adapter = FakeHttpAdapter([
        json(200, {'balance': 0, 'entries': <Object>[]}),
        json(500, null),
      ]);
      final api = _api(adapter);

      final page = (await api.fetchPoints(1) as Ok<PointsPage>).value;
      final rules = (await api.fetchEarnRules() as Ok<List<EarnRule>>).value;

      expect(page.expiringOn, isNull);
      // The tags failing doesn't fail the history.
      expect(adapter.requests, hasLength(2));
      expect(rules.map((r) => r.reason), [
        PointsReason.pieceVerified,
        PointsReason.firstShare,
        PointsReason.wardrobeShared,
        PointsReason.phoneVerified,
      ]);
      expect(rules.every((r) => r.points == null), isTrue);
    });
  });
}
