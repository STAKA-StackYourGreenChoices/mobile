import 'package:json_annotation/json_annotation.dart';

part 'sku_alias_dto.g.dart';

/// A code another shop uses for a variant (V2-2): `{ source, code }`.
@JsonSerializable(createToJson: false)
class SkuAliasDto {
  const new({required this.code, this.source = '', this.id});

  factory fromJson(Map<String, dynamic> json) => _$SkuAliasDtoFromJson(json);

  /// Removing one goes by this id.
  final String? id;

  /// Optional in the API: empty when it has none.
  @JsonKey(defaultValue: '')
  final String source;
  final String code;
}
