import 'dart:async';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// In-memory platform player used to build a real [Player] for plugin
/// controller tests without starting libmpv.
class FakeCompositionPlatformPlayer extends PlatformPlayer {
  FakeCompositionPlatformPlayer({this.handleValue = 42})
    : super(configuration: const PlayerConfiguration());

  /// Handle reported to the native composition host.
  final int handleValue;

  @override
  Future<int> get handle => Future<int>.value(handleValue);
}

/// Command transport that records every envelope and replies like the Swift
/// composition host (`prepare` returns a binding, session commands return an
/// accepted ack).
class FakeCompositionCommands implements CompositionCommands {
  FakeCompositionCommands({
    this.prepareResponse = const <String, Object?>{
      'bindingId': 12,
      'outputEpoch': 2,
    },
  });

  /// Reply returned for the `prepare` command.
  final Map<String, Object?> prepareResponse;

  final List<(String, Object?)> calls = <(String, Object?)>[];

  /// Optional hook to override a reply or throw an error per method.
  ///
  /// Returning null from the hook falls through to the default reply.
  Future<Object?>? Function(String method, Object? arguments)? responder;

  @override
  Future<Object?> invoke(String method, [Object? arguments]) {
    calls.add((method, arguments));
    final custom = responder?.call(method, arguments);
    if (custom != null) return custom;
    if (method == 'prepare') {
      return Future<Object?>.value(prepareResponse);
    }
    if (method == 'snapshot') {
      return Future<Object?>.value(<String, Object?>{
        'v': 1,
        'state': 'nativeReady',
        'nativeReady': true,
      });
    }
    return Future<Object?>.value(<String, Object?>{'ack': 'accepted'});
  }

  /// Decoded envelopes sent for [op].
  List<Map<String, Object?>> envelopesFor(String op) => calls
      .where((entry) => entry.$1 == op)
      .map((entry) => Map<String, Object?>.from(entry.$2! as Map))
      .toList();

  /// The `payload` map of the last envelope sent for [op].
  Map<String, Object?> payloadFor(String op) {
    final envelopes = envelopesFor(op);
    if (envelopes.isEmpty) return const <String, Object?>{};
    return Map<String, Object?>.from(envelopes.last['payload']! as Map);
  }
}

/// Event transport backed by a broadcast stream so tests can push host
/// envelopes exactly like the Swift `CompositionRegistry`.
class FakeCompositionEvents implements CompositionEvents {
  final StreamController<Object?> controller =
      StreamController<Object?>.broadcast();

  @override
  Stream<Object?> get stream => controller.stream;

  Future<void> close() => controller.close();
}

/// Creates a real [Player] whose platform is [FakeCompositionPlatformPlayer].
Player createFakeCompositionPlayer({int handle = 42}) {
  return Player(
    platformPlayer: FakeCompositionPlatformPlayer(handleValue: handle),
  );
}

/// Test-only composition options: native platform override, short binding
/// timeout so fallback tests do not wait three seconds.
const CompositionOptions kTestCompositionOptions = CompositionOptions(
  platformSupportOverride: true,
  bindingTimeout: Duration(milliseconds: 50),
);

/// Builds an event envelope shaped exactly like the Swift host:
/// `{v, hostId, bindingId, outputEpoch, mediaGen, timelineGen, eventSeq, op,
/// event, payload}`.
Map<String, Object?> compositionEvent({
  required String hostId,
  required String op,
  required int eventSeq,
  Map<String, Object?> payload = const <String, Object?>{},
  int bindingId = 12,
  int outputEpoch = 2,
  int? mediaGen,
  int? timelineGen,
}) {
  return <String, Object?>{
    'v': 1,
    'hostId': hostId,
    'bindingId': bindingId,
    'outputEpoch': outputEpoch,
    'mediaGen': mediaGen ?? 0,
    'timelineGen': timelineGen ?? 0,
    'eventSeq': eventSeq,
    'op': op,
    'event': op,
    'payload': payload,
  };
}

/// Creates a controller and drives `prepare` + `contextReady` so the
/// controller is native-ready (`activeHost == native`).
Future<NativeCompositionController> createNativeReadyComposition({
  FakeCompositionCommands? commands,
  FakeCompositionEvents? events,
  Player? player,
  CompositionOptions options = kTestCompositionOptions,
}) async {
  final resolvedCommands = commands ?? FakeCompositionCommands();
  final resolvedEvents = events ?? FakeCompositionEvents();
  final resolvedPlayer = player ?? createFakeCompositionPlayer();
  final controller = NativeCompositionController.create(
    resolvedPlayer,
    options: options,
    commands: resolvedCommands,
    events: resolvedEvents,
  );
  await Future<void>.delayed(Duration.zero);
  resolvedEvents.controller.add(
    compositionEvent(
      hostId: controller.hostId,
      op: 'contextReady',
      eventSeq: 1,
      payload: const <String, Object?>{
        'bindingId': 12,
        'outputEpoch': 2,
        'activeRenderer': 'gpu-next',
      },
    ),
  );
  await controller.ready;
  return controller;
}
