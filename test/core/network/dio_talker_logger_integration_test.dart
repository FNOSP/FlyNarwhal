import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/dio_client.dart';
import 'package:fly_narwhal/core/network/interceptors/logging_interceptor.dart';
import 'package:talker_dio_logger/talker_dio_logger.dart';

void main() {
  group('DioClient talker logging', () {
    test('attaches talker logging interceptor when logging is enabled', () {
      final client = DioClient.withCallbacks(
        getToken: () => '',
        getCookie: () => '',
        getBaseUrl: () => 'https://example.com',
        dio: Dio(),
        config: const DioClientConfig(
          enableLogging: true,
          enableRetry: false,
          enableErrorHandling: false,
        ),
      );

      final loggingInterceptors =
          client.dio.interceptors.whereType<LoggingInterceptor>().toList();

      expect(loggingInterceptors, hasLength(1));
      expect(loggingInterceptors.single, isA<TalkerDioLogger>());
    });

    test('skips talker logging interceptor when logging is disabled', () {
      final client = DioClient.withCallbacks(
        getToken: () => '',
        getCookie: () => '',
        getBaseUrl: () => 'https://example.com',
        dio: Dio(),
        config: const DioClientConfig(
          enableLogging: false,
          enableRetry: false,
          enableErrorHandling: false,
        ),
      );

      final loggingInterceptors =
          client.dio.interceptors.whereType<LoggingInterceptor>().toList();

      expect(loggingInterceptors, isEmpty);
    });
  });
}
