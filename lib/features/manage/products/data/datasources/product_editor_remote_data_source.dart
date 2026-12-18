import 'package:dio/dio.dart';

import 'package:staka/core/api_models/product_dto.dart';
import 'package:staka/features/manage/products/domain/models/product_draft.dart';
import 'package:staka/features/manage/products/domain/models/sku_alias.dart';
import 'package:staka/features/manage/shared/manage_scope.dart';

/// One product: `GET`, `POST`, `PATCH` and `DELETE /products[/:id]`, with
/// the body the website's `saveProduct` sends; under `/brand/<id>` for a
/// brand's own catalog.
class ProductEditorRemoteDataSource {
  const new(this._dio, this._scope);

  final Dio _dio;
  final ManageScope _scope;

  Future<ProductDto> fetch(String id) =>
      _product(_dio.get<Map<String, dynamic>>(_scope.path('/products/$id')));

  Future<ProductDto> create(ProductDraft draft) => _product(
    _dio.post<Map<String, dynamic>>(
      _scope.path('/products'),
      data: _body(draft, isEdit: false, scope: _scope),
    ),
  );

  Future<ProductDto> update(String id, ProductDraft draft) => _product(
    _dio.patch<Map<String, dynamic>>(
      _scope.path('/products/$id'),
      data: _body(draft, isEdit: true, scope: _scope),
    ),
  );

  Future<void> delete(String id) =>
      _dio.delete<void>(_scope.path('/products/$id'));

  /// Adds another shop's code to one size/colour (V2-2).
  Future<void> addAlias(String productId, String variantId, SkuAlias alias) =>
      _dio.post<void>(
        _aliasesPath(productId, variantId),
        // The shop's name is optional; an empty one isn't sent.
        data: {
          'code': alias.code,
          if (alias.source.isNotEmpty) 'source': alias.source,
        },
      );

  Future<void> removeAlias(
    String productId,
    String variantId,
    SkuAlias alias,
  ) => _dio.delete<void>(
    // `DELETE …/aliases/:aliasId`: only a saved alias (with its id) can go.
    '${_aliasesPath(productId, variantId)}/'
    '${Uri.encodeComponent(alias.id ?? alias.code)}',
  );

  String _aliasesPath(String productId, String variantId) => _scope.path(
    '/products/${Uri.encodeComponent(productId)}'
    '/variants/${Uri.encodeComponent(variantId)}/aliases',
  );

  /// Admin moderation; always the admin path, whatever the scope.
  Future<void> setHidden(String id, {required bool hidden}) => _dio.post<void>(
    '/admin/products/${Uri.encodeComponent(id)}/${hidden ? 'hide' : 'unhide'}',
  );

  Future<ProductDto> _product(
    Future<Response<Map<String, dynamic>>> request,
  ) async => ProductDto.fromJson((await request).data!);

  /// On edit an empty description, photo, style code, size or colour is
  /// sent as null, which clears it; on create it is left out. Figures,
  /// once added, are always sent. The variants list is the whole set: one
  /// left out is removed. The API takes either `variants` or top-level
  /// `gtin`/`sku`, never both, so only the list is sent.
  /// A brand's own product takes its brand from the URL; the API refuses a
  /// `brandId` in the body there.
  static Map<String, Object?> _body(
    ProductDraft draft, {
    required bool isEdit,
    required ManageScope scope,
  }) => {
    'name': draft.name,
    if (scope is! BrandScope) 'brandId': draft.brandId,
    'category': draft.category.apiName,
    if (draft.styleCode != null || isEdit) 'styleCode': draft.styleCode,
    'variants': [
      for (final variant in draft.variants)
        {
          'id': ?variant.id,
          'gtin': variant.gtin,
          'sku': variant.sku,
          if (variant.size != null || isEdit) 'size': variant.size,
          if (variant.colour != null || isEdit) 'colour': variant.colour,
        },
    ],
    if (draft.description != null || isEdit) 'description': draft.description,
    if (draft.imageUrl != null || isEdit) 'imageUrl': draft.imageUrl,
    if (draft.figures case final figures?)
      'sustainabilityInfo': {
        'carbonScoreGrams': figures.carbonScoreGrams,
        'recyclabilityPercent': figures.recyclabilityPercent,
        'verified': figures.isVerified,
        if (figures.isVerified) 'certifierName': figures.certifierName,
      },
  };
}
