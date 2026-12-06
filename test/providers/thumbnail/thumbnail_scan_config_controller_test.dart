import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations_en.dart';
import 'package:fly_narwhal/providers/thumbnail/thumbnail_scan_config_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockDataSource extends Mock implements FlyNarwhalRemoteDataSource {}

void main() {
  late _MockDataSource dataSource;
  final l10n = AppLocalizationsEn();

  ThumbnailScanConfigController controller() =>
      ThumbnailScanConfigController(dataSource, getL10n: () => l10n);

  setUp(() {
    dataSource = _MockDataSource();
  });

  test('a rejection on the failure path is localized', () async {
    when(
      () => dataSource.saveThumbnailScanConfig(
        enabled: any(named: 'enabled'),
        cron: any(named: 'cron'),
        dirs: any(named: 'dirs'),
      ),
    ).thenAnswer(
      (_) async => ResultFailure<SmartAnalysisResult<ThumbnailScanConfig>>(
        FailureInfo.fromResponse(code: 500, msg: 'cron expression is required'),
      ),
    );
    final c = controller();

    final ok = await c.save(
      enabled: true,
      cron: '',
      dirs: const ['/vol1/media'],
    );

    expect(ok, isFalse);
    expect(c.actionError, l10n.thumbnailScanDialogCronRequired);
    expect(c.actionErrorRaw, 'cron expression is required');
  });

  test('saveDirs persists folders without saving the schedule', () async {
    when(() => dataSource.saveThumbnailScanDirs(dirs: any(named: 'dirs')))
        .thenAnswer(
          (_) async => const Success(
            SmartAnalysisResult<ThumbnailScanConfig>(
              data: ThumbnailScanConfig(
                enabled: false,
                cron: '',
                dirs: ['/vol1/drafts'],
                cronValid: true,
              ),
            ),
          ),
        );

    final ok = await controller().saveDirs(dirs: const ['/vol1/drafts']);

    expect(ok, isTrue);
    verify(() => dataSource.saveThumbnailScanDirs(dirs: ['/vol1/drafts']))
        .called(1);
    verifyNever(
      () => dataSource.saveThumbnailScanConfig(
        enabled: any(named: 'enabled'),
        cron: any(named: 'cron'),
        dirs: any(named: 'dirs'),
      ),
    );
  });
}
