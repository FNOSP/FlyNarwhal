import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/controllers/player_overlay_controller.dart';

void main() {
  test('pausing cancels pending hide and resuming re-arms it', () async {
    final controller = PlayerOverlayController(autoHideDuration: Duration.zero);
    addTearDown(controller.dispose);
    controller.showUi(isPlaying: true);
    controller.showUi(isPlaying: false);
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.isUiVisible, isTrue);
    controller.showUi(isPlaying: true);
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.isUiVisible, isFalse);
  });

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
