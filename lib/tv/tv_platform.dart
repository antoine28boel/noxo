import 'dart:typed_data' as td;

import 'package:flutter/services.dart' as services;

/// An app installed on the TV, as listed by Android.
class InstalledApp {
  const InstalledApp({
    required this.package,
    required this.label,
    required this.image,
    required this.isBanner,
  });

  final String package;
  final String label;

  /// PNG: the app's 16:9 TV banner, or its square icon.
  final td.Uint8List image;
  final bool isBanner;
}

/// What only Android can do, through the "noxo/tv" channel of
/// `android/app/src/main/kotlin/fr/noxo/noxo/MainActivity.kt`.
class TvPlatform {
  const TvPlatform();

  static const _channel = services.MethodChannel('noxo/tv');

  Future<List<InstalledApp>> listApps() async {
    try {
      final list = await _channel.invokeListMethod<Object?>('listApps');
      return [
        for (final a in list ?? const <Object?>[])
          if (a is Map &&
              a['package'] is String &&
              a['label'] is String &&
              a['image'] is td.Uint8List)
            InstalledApp(
              package: a['package'] as String,
              label: a['label'] as String,
              image: a['image'] as td.Uint8List,
              isBanner: a['banner'] == true,
            ),
      ];
    } on services.PlatformException {
      return const [];
    } on services.MissingPluginException {
      return const [];
    }
  }

  Future<bool> launchApp(String package) => _call('launchApp', {'package': package});

  /// Opens [url] in [browser] (a package name) if it is installed, else in
  /// the TV's default browser. False when there is no browser at all.
  Future<bool> openUrl(String url, {String? browser}) =>
      _call('openUrl', {'url': url, 'browser': browser});

  Future<bool> openSettings() => _call('openSettings', const {});

  Future<bool> _call(String method, Map<String, Object?> arguments) async {
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on services.PlatformException {
      return false;
    } on services.MissingPluginException {
      return false;
    }
  }
}
