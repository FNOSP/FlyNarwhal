import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/player/player_overlay_controller.dart';

void main() {
  test('auto hides UI after delay when playback is running', () async {
    final controller = PlayerOverlayController(
      autoHideDuration: Duration.zero,
    );

    controller.showUi(isPlaying: true);
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.isUiVisible, isFalse);
    controller.dispose();
  });

  test('keeps active flyout and hovered zone in sync', () {
    final controller = PlayerOverlayController();

    controller.setFlyoutHovered(PlayerFlyoutType.subtitle, true);
    expect(controller.state.activeFlyout, PlayerFlyoutType.subtitle);
    expect(
      controller.state.hoveredZones.contains(PlayerHoverZone.subtitleControl),
      isTrue,
    );

    controller.setFlyoutHovered(PlayerFlyoutType.subtitle, false);
    expect(controller.state.activeFlyout, isNull);
    expect(
      controller.state.hoveredZones.contains(PlayerHoverZone.subtitleControl),
      isFalse,
    );

    controller.dispose();
  });
}
