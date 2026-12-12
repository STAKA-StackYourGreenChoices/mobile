import 'package:dio/dio.dart';

import 'package:staka/core/models/brand_membership.dart';
import 'package:staka/features/brand_portal/data/dtos/brand_portal_dtos.dart';
import 'package:staka/features/brand_portal/domain/models/brand_member.dart';
import 'package:staka/features/brand_portal/domain/models/brand_profile.dart';

/// `GET/PATCH /brand/:brandId`, `GET/POST /brand/:brandId/members`,
/// `DELETE /brand/:brandId/members/:userId` (API plan V2-12).
class BrandPortalRemoteDataSource {
  const new(this._dio);

  final Dio _dio;

  static String _brand(String brandId) =>
      '/brand/${Uri.encodeComponent(brandId)}';

  Future<BrandProfile> fetchProfile(String brandId) async {
    final response = await _dio.get<Map<String, dynamic>>(_brand(brandId));
    return brandProfileFromJson(response.data!);
  }

  /// JSON: the API's edit takes no files, so a new logo isn't sent yet.
  /// Empty optional fields are left out.
  Future<BrandProfile> updateProfile(
    String brandId,
    BrandProfileDraft draft,
  ) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      _brand(brandId),
      data: {
        'name': draft.name,
        'contactEmail': draft.contactEmail,
        'description': ?draft.description,
        'websiteUrl': ?draft.websiteUrl,
        'contactPhone': ?draft.contactPhone,
      },
    );
    return brandProfileFromJson(response.data!);
  }

  Future<List<BrandMember>> fetchMembers(String brandId) async {
    final response = await _dio.get<List<dynamic>>(
      '${_brand(brandId)}/members',
    );
    return [
      for (final item in response.data!)
        brandMemberFromJson(item as Map<String, dynamic>),
    ];
  }

  Future<void> invite(
    String brandId, {
    required String emailOrPhone,
    required BrandRole role,
  }) => _dio.post<void>(
    // `POST …/invites` with `{email}` or `{phone}` (E.164) and the role;
    // the API sends the invite link.
    '${_brand(brandId)}/invites',
    data: {
      if (emailOrPhone.contains('@'))
        'email': emailOrPhone.trim()
      else
        'phone': emailOrPhone,
      'role': brandRoleToJson(role),
    },
  );

  /// The API removes by membership id, so it's looked up from the person.
  Future<void> removeMember(String brandId, String userId) async {
    final response = await _dio.get<List<dynamic>>(
      '${_brand(brandId)}/members',
    );
    final membershipId = [
      for (final item in response.data ?? const <dynamic>[])
        if (item case {'id': final String id, 'userId': final String who}
            when who == userId)
          id,
    ].firstOrNull;
    if (membershipId == null) return;
    await _dio.delete<void>(
      '${_brand(brandId)}/members/${Uri.encodeComponent(membershipId)}',
    );
  }
}
