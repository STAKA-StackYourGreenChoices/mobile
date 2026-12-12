import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:staka/core/error/result.dart';
import 'package:staka/core/network/dio_client.dart';
import 'package:staka/core/network/guard_api.dart';

part 'device_repository.g.dart';

/// This phone's push token on the account (V2-9).
abstract interface class DeviceRepository {
  /// Upserts: sending the same token again is fine.
  Future<Result<void>> register(String token);
  Future<Result<void>> unregister(String token);
}

@riverpod
DeviceRepository deviceRepository(Ref ref) =>
    ApiDeviceRepository(ref.watch(dioProvider));

class ApiDeviceRepository implements DeviceRepository {
  const new(this._dio);

  final Dio _dio;

  /// Each token's device id from registering: the API lists devices
  /// without their tokens and removes them by id. Kept for the app's life;
  /// the app registers again on every start and sign-in.
  static final _ids = <String, String>{};

  @override
  Future<Result<void>> register(String token) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/me/devices',
      data: {'token': token, 'platform': 'android'},
    );
    if (response.data?['id'] case final String id) _ids[token] = id;
  });

  @override
  Future<Result<void>> unregister(String token) => guardApi(() async {
    final id = _ids.remove(token);
    if (id == null) return;
    await _dio.delete<void>('/me/devices/${Uri.encodeComponent(id)}');
  });
}
