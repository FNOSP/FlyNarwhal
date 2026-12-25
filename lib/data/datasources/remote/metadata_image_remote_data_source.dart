import 'package:dio/dio.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/base_response.dart';

/// An image returned by the metadata image service.
class MetadataImageResult {
  /// Creates a result containing its temporary filename and saved hash path.
  const MetadataImageResult({required this.filename, required this.hashPath});

  /// Filename used by the temporary image preview endpoint.
  final String filename;

  /// Path to submit with the metadata form.
  final String hashPath;

  factory MetadataImageResult.fromJson(Map<String, dynamic> json) {
    final filename = json['filename'];
    final hashPath = json['hash_path'];
    if (hashPath is! String || hashPath.isEmpty) {
      throw const FormatException('Missing image hash path');
    }
    return MetadataImageResult(
      filename: filename is String ? filename : '',
      hashPath: hashPath,
    );
  }
}

/// Remote operations for metadata image selection and upload.
class MetadataImageRemoteDataSource {
  /// Creates an image data source using the authenticated client.
  MetadataImageRemoteDataSource(this._client);

  final DioClient _client;

  /// Searches the official image provider for a metadata item.
  Future<ApiResult<List<MetadataImageResult>>> search({
    required String guid,
    required String category,
    required String photoType,
  }) => _client.post<List<MetadataImageResult>>(
    ApiEndpoints.metadataImageSearch,
    data: {'guid': guid, 'category': category, 'photo_type': photoType},
    converter: (data) {
      final response = FnBaseResponse<Map<String, dynamic>>.fromJson(
        data,
        (json) => Map<String, dynamic>.from(json as Map),
      );
      if (response.code != ResponseCodes.success) throw Exception(response.msg);
      final images = response.data?['images'];
      if (images is! List) return [];
      return images
          .map(
            (image) => MetadataImageResult.fromJson(
              Map<String, dynamic>.from(image as Map),
            ),
          )
          .toList();
    },
  );

  /// Uploads a selected image only when the enclosing form is confirmed.
  Future<ApiResult<MetadataImageResult>> upload({
    required List<int> bytes,
    required String filename,
    required String imageType,
  }) => _client.post<MetadataImageResult>(
    ApiEndpoints.imageTempUpload,
    data: FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: DioMediaType('image', 'png'),
      ),
      'image_type': imageType,
    }),
    converter: _parseImage,
  );

  /// Generates a new still for a local video.
  Future<ApiResult<MetadataImageResult>> screenshot(String guid) =>
      _client.post<MetadataImageResult>(
        ApiEndpoints.metadataImageScreenshot,
        data: {'item_guid': guid},
        converter: _parseImage,
      );

  MetadataImageResult _parseImage(dynamic data) {
    final response = FnBaseResponse<MetadataImageResult>.fromJson(
      data,
      (json) =>
          MetadataImageResult.fromJson(Map<String, dynamic>.from(json as Map)),
    );
    if (response.code != ResponseCodes.success || response.data == null) {
      throw Exception(response.msg);
    }
    return response.data!;
  }
}
