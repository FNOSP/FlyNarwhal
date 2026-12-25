import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/danmaku.dart';
import 'package:fly_narwhal/data/storage/danmaku_cache_store.dart';
import 'package:fly_narwhal/data/storage/player_settings_store.dart';
import 'package:fly_narwhal/providers/danmaku_controller.dart';

class _MockRemoteDataSource extends Mock
    implements FlyNarwhalRemoteDataSource {}

const _fallbackRequest = DanmakuRequest(
  doubanId: 'douban',
  episodeNumber: 0,
  episodeTitle: '',
  title: 'title',
  seasonNumber: 0,
  season: false,
  guid: 'media-guid',
  parentGuid: '',
);

/// Lets fire-and-forget persistence (`_persistSetting`) settle before reading
/// the store back.
Future<void> _flushPersistence() => Future<void>.delayed(Duration.zero);

void main() {
  setUpAll(() {
    registerFallbackValue(_fallbackRequest);
  });

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  DanmakuController controllerFor(
    SharedPreferences prefs, {
    String? userGuid,
    _MockRemoteDataSource? dataSource,
    DanmakuCacheStore? cacheStore,
  }) {
    final manager = PlayerSettingsManager(prefs, userGuid: userGuid);
    final controller = DanmakuController(
      dataSource ?? _MockRemoteDataSource(),
      manager,
      () => true,
      cacheStore ??
          DanmakuCacheStore(Directory.systemTemp.createTempSync('danmaku-test')),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  group('PlayerSettingsManager danmaku visibility', () {
    test('defaults to visible when nothing is persisted', () async {
      final prefs = await prefsWith({});
      expect(PlayerSettingsManager(prefs).getDanmakuVisible(), isTrue);
    });

    test('round-trips the flag through the unscoped key', () async {
      final prefs = await prefsWith({});
      final manager = PlayerSettingsManager(prefs);
      await manager.setDanmakuVisible(false);
      expect(manager.getDanmakuVisible(), isFalse);
    });

    test('stores the flag per user guid', () async {
      final prefs = await prefsWith({});
      await PlayerSettingsManager(prefs, userGuid: 'user-1')
          .setDanmakuVisible(false);

      expect(
        PlayerSettingsManager(prefs, userGuid: 'user-1').getDanmakuVisible(),
        isFalse,
      );
      // Another user (or anonymous) still sees the default.
      expect(
        PlayerSettingsManager(prefs, userGuid: 'user-2').getDanmakuVisible(),
        isTrue,
      );
      expect(PlayerSettingsManager(prefs).getDanmakuVisible(), isTrue);
    });
  });

  group('DanmakuController visibility persistence', () {
    test('reads persisted visibility into initial state', () async {
      final prefs = await prefsWith({'danmaku_visible': false});
      final controller = controllerFor(prefs);
      expect(controller.state.isVisible, isFalse);
    });

    test('defaults to visible when no preference exists', () async {
      final prefs = await prefsWith({});
      final controller = controllerFor(prefs);
      expect(controller.state.isVisible, isTrue);
    });

    test('setUserVisibility persists the user choice', () async {
      final prefs = await prefsWith({});
      final controller = controllerFor(prefs);
      controller.setUserVisibility(false);
      await _flushPersistence();

      expect(controller.state.isVisible, isFalse);
      expect(PlayerSettingsManager(prefs).getDanmakuVisible(), isFalse);
    });

    test('toggleVisibility persists the toggled value', () async {
      final prefs = await prefsWith({});
      final controller = controllerFor(prefs);
      controller.toggleVisibility();
      await _flushPersistence();

      expect(controller.state.isVisible, isFalse);
      expect(PlayerSettingsManager(prefs).getDanmakuVisible(), isFalse);
    });

    test('setVisibility (system) does not overwrite the saved preference',
        () async {
      final prefs = await prefsWith({'danmaku_visible': true});
      final controller = controllerFor(prefs);
      controller.setVisibility(false);
      await _flushPersistence();

      expect(controller.state.isVisible, isFalse);
      expect(PlayerSettingsManager(prefs).getDanmakuVisible(), isTrue);
    });

    test('loadDanmaku failure hides without persisting', () async {
      final dataSource = _MockRemoteDataSource();
      when(() => dataSource.getDanmaku(any())).thenAnswer(
        (_) async => ResultFailure<Map<String, List<Danmaku>>>(
          FailureInfo.fromMessage('boom'),
        ),
      );

      final prefs = await prefsWith({'danmaku_visible': true});
      final controller = controllerFor(prefs, dataSource: dataSource);
      final loaded = await controller.loadDanmaku(_fallbackRequest);

      expect(loaded, isFalse);
      expect(controller.state.isVisible, isFalse);
      expect(PlayerSettingsManager(prefs).getDanmakuVisible(), isTrue);
    });
  });
}
