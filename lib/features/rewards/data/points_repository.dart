import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:staka/core/error/result.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/network/guard_api.dart';
import 'package:staka/core/rewards/points.dart';

part 'points_repository.g.dart';

/// The shopper's points (V2-6).
abstract interface class PointsRepository {
  /// [page] starts at 1; every page carries the balance too.
  Future<Result<PointsPage>> fetchPoints(int page);

  /// The ways to earn, for "How to earn".
  Future<Result<List<EarnRule>>> fetchEarnRules();
}

@riverpod
PointsRepository pointsRepository(Ref ref) =>
    ApiPointsRepository(ref.watch(dioProvider));

class ApiPointsRepository implements PointsRepository {
  const new(this._dio);

  final Dio _dio;

  static const pageSize = 20;

  @override
  Future<Result<PointsPage>> fetchPoints(int page) => guardApi(() async {
    // One page: the API sends the latest 100 entries, no paging. Entries
    // name no product, so names come from the shopper's tags (best effort).
    final (points, cards) = await (
      _dio.get<Map<String, dynamic>>('/me/points'),
      _dio
          .get<List<dynamic>>('/digital-cards/mine')
          .then<List<dynamic>?>((r) => r.data, onError: (Object _) => null),
    ).wait;
    final names = <String, String>{
      for (final card in cards ?? const <dynamic>[])
        if (card case {
          'id': final String id,
          'product': {'name': final String name},
        })
          id: name,
    };
    return pointsPageFromJson(points.data!, names: names);
  });

  /// The API keeps its rules for admins (`/admin/reward-rules`), so
  /// shoppers see the ways to earn without numbers, like the website.
  @override
  Future<Result<List<EarnRule>>> fetchEarnRules() async => const Ok([
    EarnRule(reason: PointsReason.pieceVerified),
    EarnRule(reason: PointsReason.firstShare),
    EarnRule(reason: PointsReason.wardrobeShared),
    EarnRule(reason: PointsReason.phoneVerified),
  ]);
}
