import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/constants/app_constants.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';

/// The FlyNarwhal server reports business errors (4109 legacy authorization
/// disabled, 4001 client too old, ...) as a JSON envelope on a 401 response.
/// Dio throws on the status before the body is decoded, so the data source has
/// to recover the envelope's code from the DioException itself — without it the
/// code is lost and every localized mapping falls back to the English text.
DioException _response({
  required int status,
  required Object? data,
}) {
  final request = RequestOptions(path: ApiEndpoints.flyNarwhalVersion);
  return DioException(
    requestOptions: request,
    type: DioExceptionType.badResponse,
    response: Response<Object?>(
      requestOptions: request,
      statusCode: status,
      data: data,
    ),
  );
}

void main() {
  FlyNarwhalRemoteDataSource newDataSource() => FlyNarwhalRemoteDataSource(
        getToken: () => '',
        getCookie: () => '',
        getFnBaseUrl: () => '',
        getFlyNarwhalBaseUrl: () => 'http://server.local',
        getAuthCode: () => 'FN1_TEST',
      );

  final dataSource = newDataSource();

  test('recovers the business code from a JSON string 401 body', () {
    final info = dataSource.debugWrapFailureInfo(
      _response(
        status: 401,
        data: '{"code":4109,"msg":"Legacy authorization is disabled",'
            '"isSuccess":false}',
      ),
    );

    expect(info.code, ResponseCodes.authCodeLegacyDisabled);
    expect(info.displayMessage, 'Legacy authorization is disabled');
  });

  test('recovers the business code from an already-decoded map body', () {
    final info = dataSource.debugWrapFailureInfo(
      _response(
        status: 401,
        data: <String, Object?>{'code': 4109, 'msg': 'disabled'},
      ),
    );

    expect(info.code, 4109);
    expect(info.displayMessage, 'disabled');
  });

  test('falls back to the Dio message when the body is not an envelope', () {
    final error = _response(status: 401, data: '<html>Gateway</html>');
    final info = dataSource.debugWrapFailureInfo(error);

    expect(info.code, isNull);
    expect(info.displayMessage, error.toString());
  });

  test('keeps the unreachable-server message unchanged', () {
    final request = RequestOptions(path: ApiEndpoints.flyNarwhalVersion);
    final info = dataSource.debugWrapFailureInfo(
      DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      ),
    );

    expect(info, isA<FailureInfo>());
    expect(info.code, isNull);
  });
}
