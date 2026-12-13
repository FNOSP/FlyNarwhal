import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/error_log_exporter.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/card_expander_item.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsScreen log export', () {
    testWidgets(
      'Given desktop exporter, When screen builds and export runs, Then it triggers export without showing a progress dialog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 1100));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final exporter = _FakeErrorLogExporter(
          availableDates: const <String>['2026-07-16', '2026-07-15'],
          exportCompleter: Completer<void>(),
        );

        await tester.pumpWidget(
          _buildTestApp(prefs: prefs, exporter: exporter),
        );
        await tester.pumpAndSettle();

        final groups = find.byType(GroupedSettingsRows);
        expect(groups, findsNWidgets(4));
        for (final (index, keys) in const [
          ['settings-check-update', 'settings-changelog'],
          ['settings-update-prerelease', 'settings-update-auto-download'],
          ['settings-update-proxy-enabled'],
          ['settings-support-author', 'settings-log-export'],
        ].indexed) {
          for (final key in keys) {
            expect(
              find.descendant(
                of: groups.at(index),
                matching: find.byKey(ValueKey(key)),
              ),
              findsOneWidget,
            );
          }
        }
        expect(
          find.byKey(const ValueKey('settings-log-export')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings-log-date-dropdown')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey('settings-log-export-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey('settings-log-export-button')),
        );
        await tester.pump();

        expect(exporter.lastExportedDate, '2026-07-16');
        expect(
          find.byKey(const ValueKey('settings-log-export-progress')),
          findsNothing,
        );

        exporter.exportCompleter!.complete();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Given export failure, When export button is pressed, Then it shows an error dialog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 1100));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final exporter = _FakeErrorLogExporter(
          availableDates: const <String>['2026-07-16'],
          exportError: const LogExportException('导出失败'),
        );

        await tester.pumpWidget(
          _buildTestApp(prefs: prefs, exporter: exporter),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('settings-log-export-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey('settings-log-export-button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('settings-log-export-error-dialog')),
          findsOneWidget,
        );
        expect(find.text('导出失败'), findsOneWidget);
      },
    );
  });
}

Widget _buildTestApp({
  required SharedPreferences prefs,
  required ErrorLogExporter exporter,
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      errorLogExporterProvider.overrideWithValue(exporter),
    ],
    child: const FluentApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: NavigationView(
        content: SettingsScreen(section: SettingsSection.about),
      ),
    ),
  );
}

class _FakeErrorLogExporter implements ErrorLogExporter {
  _FakeErrorLogExporter({
    required this.availableDates,
    this.exportCompleter,
    this.exportError,
  });

  @override
  bool get isSupported => true;

  final List<String> availableDates;
  final Completer<void>? exportCompleter;
  final Object? exportError;
  String? lastExportedDate;

  @override
  List<String> getAvailableLogDates() => availableDates;

  @override
  Future<void> exportErrorLogs(String date) async {
    lastExportedDate = date;
    if (exportError != null) {
      throw exportError!;
    }

    final completer = exportCompleter;
    if (completer != null) {
      await completer.future;
    }
  }
}
