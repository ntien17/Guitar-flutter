import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/metronome_settings.dart';

class MetronomeSettingsStore {
  static const key = 'guitar.metronome.settings.v1';
  Future<MetronomeSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return MetronomeSettings();
    try {
      return MetronomeSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return MetronomeSettings();
    }
  }

  Future<void> save(MetronomeSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key, jsonEncode(settings.toJson()))) {
      throw StateError('Local settings unavailable');
    }
  }
}
