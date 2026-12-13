import 'package:shared_preferences/shared_preferences.dart';

import '../models/light_group.dart';

class DeviceStorage {
  static const _groupsKey      = 'light_groups';
  static const _savedIdsKey    = 'saved_device_ids';
  static const _autoLaunchKey  = 'auto_launch';
  static const _amberKey       = 'last_amber';
  static const _brightnessKey  = 'last_brightness';
  static const _effectKey      = 'last_effect';
  static const _masterOnKey    = 'last_master_on';

  // ── Saved device IDs ───────────────────────────────────────────────────────
  static Future<List<String>> loadSavedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return List<String>.from(prefs.getStringList(_savedIdsKey) ?? []);
  }

  static Future<void> saveDeviceId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_savedIdsKey) ?? [];
    if (!ids.contains(id)) {
      ids.add(id);
      await prefs.setStringList(_savedIdsKey, ids);
    }
  }

  static Future<void> removeDeviceId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_savedIdsKey) ?? [];
    ids.remove(id);
    await prefs.setStringList(_savedIdsKey, ids);
  }

  // ── Groups ─────────────────────────────────────────────────────────────────
  static Future<List<LightGroup>> loadGroups() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_groupsKey) ?? [])
        .map(LightGroup.tryDecode)
        .whereType<LightGroup>()
        .toList();
  }

  static Future<void> saveGroups(List<LightGroup> groups) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _groupsKey, groups.map((g) => g.encode()).toList());
  }

  // ── Settings ───────────────────────────────────────────────────────────────
  static Future<bool> getAutoLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoLaunchKey) ?? false;
  }

  static Future<void> setAutoLaunch(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoLaunchKey, value);
  }

  // ── Last light state (persisted on heartbeat so it survives restarts) ─────
  static Future<void> saveLastState({
    required int amber,
    required int brightness,
    required int effect,
    required bool masterOn,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_amberKey,      amber);
    await prefs.setInt(_brightnessKey, brightness);
    await prefs.setInt(_effectKey,     effect);
    await prefs.setBool(_masterOnKey,  masterOn);
  }

  static Future<({int amber, int brightness, int effect, bool masterOn})>
      loadLastState() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      amber:      prefs.getInt(_amberKey)       ?? 0,
      brightness: prefs.getInt(_brightnessKey)  ?? 100,
      effect:     prefs.getInt(_effectKey)       ?? 0,
      masterOn:   prefs.getBool(_masterOnKey)    ?? true,
    );
  }
}
