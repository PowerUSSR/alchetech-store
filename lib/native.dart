// Вызовы Android-части магазина (MainActivity.kt / StoreCore.kt).

import 'dart:convert';

import 'package:flutter/services.dart';

class Native {
  static const _ch = MethodChannel('ru.alchetech.store/native');

  static Future<Map<String, int>> installedBuilds(List<String> packages) async {
    final r = await _ch.invokeMapMethod<String, dynamic>('installedBuilds', {
      'packages': packages,
    });
    return {for (final e in (r ?? {}).entries) e.key: (e.value as num).toInt()};
  }

  static Future<Map<String, dynamic>> state() async {
    final raw = await _ch.invokeMethod<String>('state');
    if (raw == null || raw.isEmpty) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<void> runNow({String? pkg}) =>
      _ch.invokeMethod('runNow', {'pkg': pkg});

  static Future<void> schedule() => _ch.invokeMethod('schedule');

  static Future<bool> canInstall() async =>
      await _ch.invokeMethod<bool>('canInstall') ?? false;

  static Future<void> openInstallSettings() =>
      _ch.invokeMethod('openInstallSettings');

  static Future<bool> notificationsAllowed() async =>
      await _ch.invokeMethod<bool>('notificationsAllowed') ?? true;

  static Future<void> requestNotifications() =>
      _ch.invokeMethod('requestNotifications');

  static Future<bool> isIgnoringBattery() async =>
      await _ch.invokeMethod<bool>('isIgnoringBattery') ?? true;

  static Future<void> requestIgnoreBattery() =>
      _ch.invokeMethod('requestIgnoreBattery');

  static Future<bool> launch(String pkg) async =>
      await _ch.invokeMethod<bool>('launch', {'pkg': pkg}) ?? false;

  static Future<int> downloadsSize() async =>
      await _ch.invokeMethod<int>('downloadsSize') ?? 0;

  static Future<int> clearDownloads() async =>
      await _ch.invokeMethod<int>('clearDownloads') ?? 0;

  static Future<Map<String, dynamic>> deviceInfo() async =>
      await _ch.invokeMapMethod<String, dynamic>('deviceInfo') ?? {};
}
