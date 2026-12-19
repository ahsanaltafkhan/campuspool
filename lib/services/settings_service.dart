import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Device-local app settings (kept in a small JSON file).
class AppSettings {
  const AppSettings({this.lowData = false});

  /// Fewer map tiles, no extra route downloads, slower live-location updates.
  final bool lowData;

  AppSettings copyWith({bool? lowData}) => AppSettings(lowData: lowData ?? this.lowData);

  Map<String, dynamic> toJson() => {'lowData': lowData};
  factory AppSettings.fromJson(Map<String, dynamic> j) =>
      AppSettings(lowData: j['lowData'] as bool? ?? false);
}

class SettingsNotifier extends Notifier<AppSettings> {
  File? _file;

  @override
  AppSettings build() {
    _load();
    return const AppSettings();
  }

  Future<File> _f() async =>
      _file ??= File('${(await getApplicationSupportDirectory()).path}/settings.json');

  Future<void> _load() async {
    try {
      final f = await _f();
      if (await f.exists()) {
        state = AppSettings.fromJson(
            jsonDecode(await f.readAsString()) as Map<String, dynamic>);
      }
    } catch (_) {/* defaults */}
  }

  Future<void> setLowData(bool v) async {
    state = state.copyWith(lowData: v);
    try {
      await (await _f()).writeAsString(jsonEncode(state.toJson()));
    } catch (_) {}
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
