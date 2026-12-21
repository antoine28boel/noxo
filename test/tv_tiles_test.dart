import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/tv/tiles.dart';

void main() {
  group('saved tiles', () {
    test('round trip', () {
      final text = encodeTiles(kDefaultFavorites);
      expect(decodeTiles(text), kDefaultFavorites);
    });

    test('nothing saved or broken text gives null', () {
      expect(decodeTiles(null), isNull);
      expect(decodeTiles('pas du json'), isNull);
      expect(decodeTiles('{"kind":"app"}'), isNull);
    });

    test('broken tiles are skipped', () {
      const text = '[{"kind":"app","label":"Jellyfin","target":"org.jellyfin.androidtv"},'
          '{"kind":"fax","label":"?","target":"x"},'
          '{"kind":"web","label":"Vide","target":"  "},'
          '42]';
      expect(decodeTiles(text), const [
        TvTile(kind: TileKind.app, label: 'Jellyfin', target: kJellyfinPackage),
      ]);
    });

    test('chosen ids', () {
      expect(decodeIds(encodeIds(['scene.cinema', 'script.nuit'])), ['scene.cinema', 'script.nuit']);
      expect(decodeIds('[1, "scene.a"]'), ['scene.a']);
      expect(decodeIds(null), isNull);
    });
  });

  test('web addresses', () {
    expect(normalizeWebUrl('cinepulse.tv'), 'https://cinepulse.tv');
    expect(normalizeWebUrl(' http://192.168.1.20:8123/lovelace '), 'http://192.168.1.20:8123/lovelace');
    expect(normalizeWebUrl(''), isNull);
    expect(normalizeWebUrl('ftp://exemple.fr'), isNull);
  });

  test('service run by each kind of entity', () {
    expect(haServiceFor('scene.cinema'), ('scene', 'turn_on'));
    expect(haServiceFor('script.bonne_nuit'), ('script', 'turn_on'));
    expect(haServiceFor('light.salon'), ('homeassistant', 'toggle'));
    expect(haServiceFor('button.sonnette'), ('button', 'press'));
    expect(haServiceFor('sensor.temperature'), isNull);
    expect(haServiceFor('sansdomaine'), isNull);
  });

  group('home actions', () {
    final states = [
      {
        'entity_id': 'script.zz_nuit',
        'state': 'off',
        'attributes': {'friendly_name': 'Bonne nuit'},
      },
      {
        'entity_id': 'scene.cinema',
        'state': '2026-12-13T20:00:00+00:00',
        'attributes': {'friendly_name': 'Mode cinéma'},
      },
      {'entity_id': 'scene.cassee', 'state': 'unavailable', 'attributes': <String, Object?>{}},
      {'entity_id': 'light.salon', 'state': 'on', 'attributes': <String, Object?>{}},
      {'entity_id': 'script.sans_nom', 'state': 'off'},
    ];

    test('scenes and scripts are found, by name', () {
      expect(discoverHaActions(states), const [
        TvTile(kind: TileKind.ha, label: 'Bonne nuit', target: 'script.zz_nuit'),
        TvTile(kind: TileKind.ha, label: 'Mode cinéma', target: 'scene.cinema'),
        TvTile(kind: TileKind.ha, label: 'script.sans_nom', target: 'script.sans_nom'),
      ]);
      expect(discoverHaActions('pas une liste'), isEmpty);
    });

    test('chosen ones in their order, or the first ones', () {
      final all = discoverHaActions(states);
      expect(shownActions(all, null, max: 2).map((t) => t.target), ['script.zz_nuit', 'scene.cinema']);
      expect(
        shownActions(all, ['scene.cinema', 'scene.disparue', 'script.zz_nuit']).map((t) => t.target),
        ['scene.cinema', 'script.zz_nuit'],
      );
      expect(shownActions(all, const []), isEmpty);
    });
  });

  test('Noxo dozes off when the remote is left alone', () {
    final day = DateTime(2026, 12, 13, 15);
    expect(owlShouldSleep(day, day.subtract(const Duration(minutes: 5))), isFalse);
    expect(owlShouldSleep(day, day.subtract(const Duration(minutes: 10))), isTrue);
    final night = DateTime(2026, 12, 13, 23, 30);
    expect(owlShouldSleep(night, night.subtract(const Duration(seconds: 30))), isFalse);
    expect(owlShouldSleep(night, night.subtract(const Duration(minutes: 2))), isTrue);
  });
}
