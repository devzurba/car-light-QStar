import 'dart:convert';

/// A named pair of lights that can be controlled together with the same
/// settings. Members are stored by BLE remote id so groups survive reconnects.
class LightGroup {
  LightGroup({required this.id, required this.name, required this.deviceIds});

  static const int maxMembers = 2;

  final String id;
  String name;
  List<String> deviceIds;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'devices': deviceIds};

  factory LightGroup.fromJson(Map<String, dynamic> j) => LightGroup(
        id: j['id'] as String,
        name: j['name'] as String,
        deviceIds: List<String>.from(j['devices'] as List),
      );

  String encode() => jsonEncode(toJson());

  static LightGroup? tryDecode(String s) {
    try {
      return LightGroup.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
