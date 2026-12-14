import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/gpu_decode_config_dialog.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:mocktail/mocktail.dart';

class _Server extends Mock implements FlyNarwhalRemoteDataSource {}

void main() {
  testWidgets('Only Rhône uses glass for the GPU selector and its popup', (
    tester,
  ) async {
    final server = _Server();
    when(server.getGpuDecodeConfig).thenAnswer(
      (_) async => const Success(
        SmartAnalysisResult(data: GpuDecodeConfig(hwAccel: 'a')),
      ),
    );
    when(server.getHardwareAcceleration).thenAnswer(
      (_) async => const Success(
        SmartAnalysisResult(
          data: HardwareAccelerationInfo(
            devices: [
              HardwareAccelerationDevice(
                id: 'a',
                name: 'Intel UHD Graphics',
                available: true,
              ),
              HardwareAccelerationDevice(
                id: 'b',
                name: 'NVIDIA',
                available: true,
                discrete: true,
              ),
            ],
          ),
        ),
      ),
    );
    when(
      () => server.saveGpuDecodeConfig(
        hwAccel: 'b',
        hwAccelEnabled: true,
        hwAccelCpuFallback: true,
      ),
    ).thenAnswer(
      (_) async => const Success(
        SmartAnalysisResult(data: GpuDecodeConfig(hwAccel: 'b')),
      ),
    );
    for (final palette in [null, PaintingGlass.rhone]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            flyNarwhalRemoteDataSourceProvider.overrideWithValue(server),
          ],
          child: OverlayGlass(
            palette: palette,
            child: const FluentApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: GpuDecodeConfigDialog(inline: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(ComboBox<String>),
        palette == null ? findsOneWidget : findsNothing,
      );
    }
    final selector = find.byKey(const ValueKey('settings-gpu-decode-selector'));
    expect(
      find.ancestor(of: selector, matching: find.byType(RhoneCardGlass)),
      findsOneWidget,
    );
    await tester.tap(selector);
    await tester.pumpAndSettle();
    final other = find.byKey(const ValueKey('settings-gpu-decode-option-b'));
    expect(
      find.ancestor(of: other, matching: find.byType(RhoneCardGlass)),
      findsOneWidget,
    );
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(other, findsNothing);
    expect(
      find.descendant(of: selector, matching: find.textContaining('NVIDIA')),
      findsOneWidget,
    );
    verify(
      () => server.saveGpuDecodeConfig(
        hwAccel: 'b',
        hwAccelEnabled: true,
        hwAccelCpuFallback: true,
      ),
    ).called(1);
  });
}
