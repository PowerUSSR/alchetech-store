// Список программ с сервера и технический отчёт магазина.

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'native.dart';

const String catalogUrl =
    'https://chatcoop.a-vago.ru/dl/vw33759ty1ulx9y1gc4p/store/store.json';
const String reportUrl = 'https://chatcoop.a-vago.ru/av/v1/store-report';
const String storePackage = 'ru.alchetech.store';

class Release {
  final int build;
  final String version;
  final int size;
  final String date;
  final List<String> notes;

  Release.fromJson(Map<String, dynamic> j)
    : build = (j['build'] as num?)?.toInt() ?? 0,
      version = j['version'] as String? ?? '',
      size = (j['size'] as num?)?.toInt() ?? 0,
      date = j['date'] as String? ?? '',
      notes = [for (final n in (j['notes'] as List? ?? [])) n.toString()];

  String get sizeText =>
      size <= 0 ? '' : '${(size / 1000000).toStringAsFixed(0)} МБ';
}

class StoreApp {
  final String id;
  final String package;
  final String name;
  final String summary;
  final String description;
  final bool comingSoon;
  final Map<String, Release> channels;
  final List<Map<String, dynamic>> history;

  StoreApp.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String? ?? '',
      package = j['package'] as String? ?? '',
      name = j['name'] as String? ?? '',
      summary = j['summary'] as String? ?? '',
      description = j['description'] as String? ?? '',
      comingSoon = j['comingSoon'] == true,
      channels = {
        for (final e in ((j['channels'] as Map?) ?? {}).entries)
          e.key.toString(): Release.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          ),
      },
      history = [
        for (final h in (j['history'] as List? ?? []))
          Map<String, dynamic>.from(h as Map),
      ];

  Release? release(String channel) => channels[channel] ?? channels['stable'];

  String get iconAsset => 'assets/icons/$id.png';
}

class Catalog {
  static Future<List<StoreApp>> fetch() async {
    final r = await http
        .get(Uri.parse(catalogUrl), headers: {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw Exception('Сервер ответил ${r.statusCode}');
    }
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final a in (data['apps'] as List? ?? []))
        StoreApp.fromJson(Map<String, dynamic>.from(a as Map)),
    ];
  }
}

/// Технический отчёт магазина: модель телефона, версии программ,
/// разрешения и ошибки установки. Без личных данных.
class StoreReport {
  static const _key = 'alchetech-store-v1';

  static Future<String> _deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('device_id');
    if (id == null) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
      await prefs.setString('device_id', id);
    }
    return id;
  }

  static Future<Map<String, dynamic>> collect(List<StoreApp> apps) async {
    final prefs = await SharedPreferences.getInstance();
    final state = await Native.state();
    final packages = [
      for (final a in apps)
        if (a.package.isNotEmpty) a.package,
    ];
    return {
      'user': 'store',
      'deviceId': await _deviceId(),
      'platform': 'android',
      'device': await Native.deviceInfo(),
      'app': {'name': 'АлХиТех Приложения'},
      'installed': await Native.installedBuilds(packages),
      'permissions': {
        'installApps': await Native.canInstall(),
        'notifications': await Native.notificationsAllowed(),
        'battery': await Native.isIgnoringBattery(),
      },
      'settings': {
        'auto_update': prefs.getBool('auto_update') ?? true,
        'wifi_only': prefs.getBool('wifi_only') ?? false,
        'night_only': prefs.getBool('night_only') ?? false,
        'channel': prefs.getString('channel') ?? 'stable',
      },
      'lastCheck': state['lastCheck'],
      'checks': state['checks'] ?? [],
      'appStates': state['apps'],
      'history': state['history'],
      'errors': state['errors'] ?? [],
    };
  }

  static Future<bool> send(List<StoreApp> apps, {required String reason}) async {
    try {
      final report = await collect(apps);
      report['reason'] = reason;
      final r = await http
          .post(
            Uri.parse(reportUrl),
            headers: {
              'X-Store-Key': _key,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(report),
          )
          .timeout(const Duration(seconds: 15));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Раз в 3 дня, если человек не выключил отчёт.
  static Future<void> sendIfDue(List<StoreApp> apps) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('report_enabled') ?? true)) return;
    final last = DateTime.tryParse(prefs.getString('report_last') ?? '');
    if (last != null && DateTime.now().difference(last).inDays < 3) return;
    if (await send(apps, reason: 'periodic')) {
      await prefs.setString('report_last', DateTime.now().toIso8601String());
    }
  }
}
