import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'sidebar widths are saved and restored per normalized user GUID',
    () async {
      SharedPreferences.setMockInitialValues({'sidebar_width': 400.0});
      final prefs = await SharedPreferences.getInstance();
      final manager = PreferencesManager(prefs);

      expect(manager.getSidebarWidth(), 272);
      expect(manager.getSidebarWidth(userGuid: 'alice'), 272);
      await manager.saveSidebarWidth(310, userGuid: ' alice ');
      await manager.saveSidebarWidth(390, userGuid: 'bob');
      await manager.saveSidebarWidth(230, userGuid: ' ');

      final restarted = PreferencesManager(
        await SharedPreferences.getInstance(),
      );
      expect(restarted.getSidebarWidth(userGuid: 'alice'), 310);
      expect(restarted.getSidebarWidth(userGuid: 'bob'), 390);
      expect(restarted.getSidebarWidth(userGuid: 'unknown'), 272);
      expect(prefs.getDouble('sidebar_width'), 400);
      expect(prefs.getDouble('alice::sidebar_width'), 310);
      expect(prefs.getDouble('bob::sidebar_width'), 390);
    },
  );

  test(
    'invalid types and non-finite values fall back; bounds are clamped',
    () async {
      SharedPreferences.setMockInitialValues({
        'wrong::sidebar_width': 'wide',
        'nan::sidebar_width': double.nan,
        'infinite::sidebar_width': double.infinity,
        'small::sidebar_width': 20.0,
        'large::sidebar_width': 999.0,
      });
      final manager = PreferencesManager(await SharedPreferences.getInstance());

      expect(manager.getSidebarWidth(userGuid: 'wrong'), 272);
      expect(manager.getSidebarWidth(userGuid: 'nan'), 272);
      expect(manager.getSidebarWidth(userGuid: 'infinite'), 272);
      expect(manager.getSidebarWidth(userGuid: 'small'), 180);
      expect(manager.getSidebarWidth(userGuid: 'large'), 440);
      await manager.saveSidebarWidth(-5, userGuid: 'saved-small');
      await manager.saveSidebarWidth(900, userGuid: 'saved-large');
      await manager.saveSidebarWidth(double.nan, userGuid: 'saved-invalid');
      expect(manager.getSidebarWidth(userGuid: 'saved-small'), 180);
      expect(manager.getSidebarWidth(userGuid: 'saved-large'), 440);
      expect(manager.getSidebarWidth(userGuid: 'saved-invalid'), 272);
    },
  );
}
