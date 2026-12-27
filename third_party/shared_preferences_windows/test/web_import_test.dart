@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

void main() {
  test('recovery notification API remains web importable', () {
    WindowsPreferencesRecovery.clearEvents();
    WindowsPreferencesRecovery.record(const PreferencesRecoveryEvent(
        'diagnostic', PreferencesRecoveryMode.temporary));
    expect(WindowsPreferencesRecovery.events, hasLength(1));
  });
}
