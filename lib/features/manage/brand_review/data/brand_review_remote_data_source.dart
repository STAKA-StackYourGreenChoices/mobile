import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:staka/features/brand_apply/data/dtos/brand_application_dto.dart';
import 'package:staka/features/brand_apply/domain/models/brand_application.dart';
import 'package:staka/features/manage/brand_review/domain/models/review_brand.dart';

/// `/admin/brand-applications` (read) and `/admin/brands/:id/*` (decide).
class BrandReviewRemoteDataSource {
  const new(this._dio);

  final Dio _dio;

  static String apiStatus(BrandApplicationStatus status) => switch (status) {
    BrandApplicationStatus.pending => 'PENDING',
    BrandApplicationStatus.approved => 'ACTIVE',
    BrandApplicationStatus.rejected => 'REJECTED',
    BrandApplicationStatus.suspended => 'SUSPENDED',
  };

  /// The API sends every brand (up to 100) and has no status filter, so
  /// the tab's status is picked here.
  Future<List<ReviewBrand>> list(BrandApplicationStatus status) async {
    final response = await _dio.get<Object>('/admin/brand-applications');
    final items = switch (response.data) {
      final List<dynamic> list => list,
      {'items': final List<dynamic> list} => list,
      _ => const <dynamic>[],
    };
    final wanted = apiStatus(status);
    return [
      for (final item in items)
        if (item case {'status': final String s} when s == wanted)
          reviewBrandFromJson(item as Map<String, dynamic>),
    ];
  }

  Future<ReviewBrand> detail(String id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/admin/brand-applications/${Uri.encodeComponent(id)}',
    );
    return reviewBrandFromJson(response.data!);
  }

  /// The API answers with a short-lived link (`{url, expiresAt}`); the
  /// file itself comes from there.
  Future<BrandDocument> document(String id) async {
    final link = await _dio.get<Map<String, dynamic>>(
      '/admin/brand-applications/${Uri.encodeComponent(id)}/document',
    );
    final response = await _dio.get<List<int>>(
      link.data!['url'] as String,
      options: Options(responseType: ResponseType.bytes),
    );
    return BrandDocument(
      bytes: Uint8List.fromList(response.data!),
      mimeType:
          response.headers.value(Headers.contentTypeHeader)?.split(';').first ??
          '',
    );
  }

  /// `POST /admin/brands/:id/review` with `{action, reason}`: `approve`,
  /// `reject`, `suspend` or `reinstate`. The API wants a reason (3-500
  /// characters) for every action; approve and reinstate send a fixed one.
  Future<void> decide(String id, String action, {String? reason}) =>
      _dio.post<void>(
        '/admin/brands/${Uri.encodeComponent(id)}/review',
        data: {
          'action': action,
          'reason':
              reason ??
              switch (action) {
                'approve' => 'Approved by STAKA.',
                _ => 'Made active again by STAKA.',
              },
        },
      );
}

/// Lenient: the application fields the shopper side already reads, plus
/// the member count (`memberCount`, or Prisma's `_count.members`) and
/// whether a document was sent.
ReviewBrand reviewBrandFromJson(Map<String, dynamic> json) => ReviewBrand(
  application: BrandApplicationDto.fromJson(json).toDomain(),
  memberCount: switch (json) {
    {'memberCount': final int count} => count,
    {'_count': {'members': final int count}} => count,
    _ => null,
  },
  hasDocument: switch (json) {
    {'hasDocument': final bool has} => has,
    {'verificationDocPath': final String path} => path.isNotEmpty,
    _ => false,
  },
  reviewedAt: switch (json['reviewedAt']) {
    final String at => DateTime.tryParse(at),
    _ => null,
  },
);
