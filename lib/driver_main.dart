import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_driver/driver_extension.dart';

import 'app.dart';
import 'tooling/driver_test_mode.dart';

Element? _findElementWhere(bool Function(Element) predicate) {
  final root = WidgetsBinding.instance.rootElement;
  if (root == null) return null;
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (predicate(element)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  visit(root);
  return found;
}

Element? _findDescendant(Element root, bool Function(Element) predicate) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (element != root && predicate(element)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  visit(root);
  return found;
}

Map<String, Object?>? _rectOfElement(Element? element) {
  final renderObject = element?.renderObject;
  if (element == null || renderObject is! RenderBox || !renderObject.attached) {
    return null;
  }
  final topLeft = renderObject.localToGlobal(Offset.zero);
  final bottomRight = renderObject.localToGlobal(
    renderObject.size.bottomRight(Offset.zero),
  );
  return <String, Object?>{
    'left': topLeft.dx,
    'top': topLeft.dy,
    'width': bottomRight.dx - topLeft.dx,
    'height': bottomRight.dy - topLeft.dy,
    'right': bottomRight.dx,
    'bottom': bottomRight.dy,
    'centerX': (topLeft.dx + bottomRight.dx) / 2,
    'centerY': (topLeft.dy + bottomRight.dy) / 2,
  };
}

Future<void> main(List<String> args) async {
  kDriverTestMode = true;
  ensureDriverTestExtensions();
  driverProbeHandlers['appPrefs'] = (command, arguments) async {
    final prefs = await SharedPreferences.getInstance();
    if (command == 'setString') {
      final key = arguments['key'] as String;
      final value = arguments['value'] as String;
      await prefs.setString(key, value);
      await prefs.reload();
      return <String, Object?>{'key': key, 'value': prefs.getString(key)};
    }
    if (command == 'getString') {
      final key = arguments['key'] as String;
      return <String, Object?>{'key': key, 'value': prefs.getString(key)};
    }
    if (command == 'setBool') {
      final key = arguments['key'] as String;
      final value = arguments['value'] as bool;
      await prefs.setBool(key, value);
      await prefs.reload();
      return <String, Object?>{'key': key, 'value': prefs.getBool(key)};
    }
    if (command == 'setDouble') {
      final key = arguments['key'] as String;
      final value = (arguments['value'] as num).toDouble();
      await prefs.setDouble(key, value);
      await prefs.reload();
      Object? stored;
      try {
        stored = prefs.getDouble(key);
      } catch (_) {
        stored = prefs.getInt(key);
      }
      return <String, Object?>{'key': key, 'value': stored};
    }
    if (command == 'exit') {
      Future<void>.delayed(const Duration(milliseconds: 150), () => exit(0));
      return <String, Object?>{'exiting': true};
    }
    return <String, Object?>{'error': 'unknown command $command'};
  };
  // Synchronous geometry probe that does not go through Flutter Driver's
  // frame-sync (which waits for transientCallbackCount == 0 and hangs while
  // danmaku Tickers are active).
  driverProbeHandlers['uiGeometry'] = (command, arguments) async {
    if (command == 'rect') {
      Element? element;
      final key = arguments['key'] as String?;
      final text = arguments['text'] as String?;
      if (key != null) {
        element = _findElementWhere(
          (e) => e.widget.key == ValueKey<String>(key),
        );
      } else if (text != null) {
        element = _findElementWhere(
          (e) => e.widget is Text && (e.widget as Text).data == text,
        );
      }
      return <String, Object?>{'rect': _rectOfElement(element)};
    }
    if (command == 'sliderRect') {
      final key = arguments['key'] as String;
      final root = _findElementWhere(
        (e) => e.widget.key == ValueKey<String>(key),
      );
      if (root == null) return <String, Object?>{'rect': null};
      final slider = _findDescendant(root, (e) => e.widget is Slider) ?? root;
      return <String, Object?>{'rect': _rectOfElement(slider)};
    }
    return <String, Object?>{'error': 'unknown uiGeometry command $command'};
  };
  enableFlutterDriverExtension();
  await bootstrapApp();
}
