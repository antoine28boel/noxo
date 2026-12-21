// The tiles of Noxo's TV home screen: what they open, how they are saved,
// and when Noxo dozes off in front of the TV.
//
// Pure Dart, so it can be tested without a TV.

import 'dart:convert';

enum TileKind { app, web, ha }

class TvTile {
  const TvTile({required this.kind, required this.label, required this.target});

  final TileKind kind;
  final String label;

  /// Package name (app), address (web) or entity_id (ha).
  final String target;

  Map<String, Object?> toJson() => {'kind': kind.name, 'label': label, 'target': target};

  static TvTile? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    final label = json['label'];
    final target = json['target'];
    if (kind is! String || label is! String || target is! String) return null;
    if (target.trim().isEmpty) return null;
    for (final k in TileKind.values) {
      if (k.name == kind) return TvTile(kind: k, label: label, target: target.trim());
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is TvTile && other.kind == kind && other.label == label && other.target == target;

  @override
  int get hashCode => Object.hash(kind, label, target);

  @override
  String toString() => 'TvTile(${kind.name}, $label, $target)';
}

const kJellyfinPackage = 'org.jellyfin.androidtv';
const kYoutubePackage = 'com.google.android.youtube.tv';

/// The favourites until the user chooses their own.
const kDefaultFavorites = [
  TvTile(kind: TileKind.app, label: 'Jellyfin', target: kJellyfinPackage),
  TvTile(kind: TileKind.web, label: 'Cinepulse', target: 'https://cinepulse.tv'),
  TvTile(kind: TileKind.app, label: 'YouTube', target: kYoutubePackage),
];

String encodeTiles(List<TvTile> tiles) => jsonEncode([for (final t in tiles) t.toJson()]);

/// Null when nothing was saved or the saved text is broken.
List<TvTile>? decodeTiles(String? text) {
  if (text == null) return null;
  try {
    final json = jsonDecode(text);
    if (json is! List) return null;
    return [for (final j in json) ?TvTile.fromJson(j)];
  } on FormatException {
    return null;
  }
}

String encodeIds(List<String> ids) => jsonEncode(ids);

/// Null when nothing was saved or the saved text is broken.
List<String>? decodeIds(String? text) {
  if (text == null) return null;
  try {
    final json = jsonDecode(text);
    if (json is! List) return null;
    return [for (final id in json) if (id is String) id];
  } on FormatException {
    return null;
  }
}

/// Accepts "cinepulse.tv" or "https://cinepulse.tv/films": returns the full
/// address, or null if it cannot be one.
String? normalizeWebUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  return uri.toString();
}

/// The Home Assistant service a tile runs for [entityId], as
/// (domain, service); null if Noxo doesn't know how to run it.
(String, String)? haServiceFor(String entityId) {
  final dot = entityId.indexOf('.');
  if (dot <= 0) return null;
  return switch (entityId.substring(0, dot)) {
    'scene' => ('scene', 'turn_on'),
    'script' => ('script', 'turn_on'),
    'automation' => ('automation', 'trigger'),
    'button' => ('button', 'press'),
    'input_button' => ('input_button', 'press'),
    'light' || 'switch' || 'fan' || 'input_boolean' || 'cover' || 'media_player' =>
      ('homeassistant', 'toggle'),
    _ => null,
  };
}

/// The scenes and scripts found in the answer of `/api/states`, by name.
List<TvTile> discoverHaActions(Object? states) {
  final tiles = <TvTile>[];
  if (states is! List) return tiles;
  for (final s in states) {
    if (s is! Map) continue;
    final id = s['entity_id'];
    if (id is! String) continue;
    if (!id.startsWith('scene.') && !id.startsWith('script.')) continue;
    if (s['state'] == 'unavailable') continue;
    final attrs = s['attributes'];
    final friendly = attrs is Map ? attrs['friendly_name'] : null;
    final label = friendly is String && friendly.trim().isNotEmpty ? friendly.trim() : id;
    tiles.add(TvTile(kind: TileKind.ha, label: label, target: id));
  }
  tiles.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  return tiles;
}

/// The actions shown in the "Maison" row: the chosen ones (entity ids), in
/// their order, or the first [max] of them all when nothing was chosen.
List<TvTile> shownActions(List<TvTile> all, List<String>? chosen, {int max = 12}) {
  if (chosen == null) return all.take(max).toList();
  final byId = {for (final t in all) t.target: t};
  return [for (final id in chosen) ?byId[id]];
}

/// Noxo dozes off when the remote has been left alone for a while: quickly
/// at night, after a long while during the day.
bool owlShouldSleep(DateTime now, DateTime lastInput) {
  final night = now.hour >= 23 || now.hour < 6;
  final idle = now.difference(lastInput);
  return idle >= (night ? const Duration(minutes: 1) : const Duration(minutes: 10));
}
