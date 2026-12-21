import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../assistant/ha_client.dart';
import '../assistant/today.dart';
import 'tiles.dart';
import 'tv_platform.dart';
import 'tv_theme.dart';

/// Noxo's settings on the TV: Home Assistant, favourites, home actions,
/// browser for the sites.
class TvSettings extends StatefulWidget {
  const TvSettings({
    super.key,
    required this.prefs,
    required this.apps,
    required this.haActions,
    required this.platform,
  });

  final SharedPreferences prefs;
  final List<InstalledApp> apps;

  /// Every scene and script found in Home Assistant.
  final List<TvTile> haActions;
  final TvPlatform platform;

  @override
  State<TvSettings> createState() => _TvSettingsState();
}

class _TvSettingsState extends State<TvSettings> {
  late final _url = TextEditingController(text: widget.prefs.getString('ha_url') ?? '');
  final _token = TextEditingController();
  final _siteLabel = TextEditingController();
  final _siteUrl = TextEditingController();

  late final List<TvTile> _favorites =
      decodeTiles(widget.prefs.getString('tv_favorites')) ?? List.of(kDefaultFavorites);

  /// The home actions shown, by entity id.
  late final List<String> _chosen = decodeIds(widget.prefs.getString('tv_ha_chosen')) ??
      [for (final t in shownActions(widget.haActions, null)) t.target];

  String? _haMessage;
  String? _siteMessage;
  bool _saving = false;

  static const _hint = TextStyle(fontSize: 12, color: Colors.white60);

  bool get _hasToken => (widget.prefs.getString('ha_token') ?? '').isNotEmpty;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    _siteLabel.dispose();
    _siteUrl.dispose();
    super.dispose();
  }

  Future<void> _saveHa() async {
    final base = normalizeHaUrl(_url.text);
    if (base == null) {
      setState(() => _haMessage = 'Adresse invalide.');
      return;
    }
    final typed = _token.text.trim();
    final token = typed.isEmpty ? (widget.prefs.getString('ha_token') ?? '') : typed;
    if (token.isEmpty) {
      setState(() => _haMessage = 'Il manque le jeton.');
      return;
    }
    setState(() {
      _saving = true;
      _haMessage = 'Test en cours…';
    });
    String message;
    try {
      await HaClient(base, token).ping();
      await widget.prefs.setString('ha_url', base);
      await widget.prefs.setString('ha_token', token);
      _token.clear();
      message = 'Connecté et enregistré.';
    } on HaException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Home Assistant injoignable à cette adresse.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _haMessage = message;
    });
  }

  void _saveFavorites() {
    unawaited(widget.prefs.setString('tv_favorites', encodeTiles(_favorites)));
  }

  void _moveFavorite(int index, int by) {
    final to = index + by;
    if (to < 0 || to >= _favorites.length) return;
    setState(() {
      final tile = _favorites.removeAt(index);
      _favorites.insert(to, tile);
    });
    _saveFavorites();
  }

  void _removeFavorite(int index) {
    setState(() => _favorites.removeAt(index));
    _saveFavorites();
  }

  String _appLabel(String package) {
    for (final app in widget.apps) {
      if (app.package == package) return app.label;
    }
    return package;
  }

  /// The package of the chosen app; '' for the default browser; null if
  /// cancelled.
  Future<String?> _pickApp(String title, {bool withDefault = false}) {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          height: 340,
          child: ListView(
            children: [
              if (withDefault)
                ListTile(
                  autofocus: true,
                  leading: const Icon(Icons.public),
                  title: const Text('Navigateur par défaut de la TV'),
                  onTap: () => Navigator.of(context).pop(''),
                ),
              if (widget.apps.isEmpty) const ListTile(title: Text('Aucune app trouvée.')),
              for (final (i, app) in widget.apps.indexed)
                ListTile(
                  autofocus: !withDefault && i == 0,
                  leading: SizedBox(
                    width: 64,
                    height: 36,
                    child: Image.memory(app.image, fit: BoxFit.contain),
                  ),
                  title: Text(app.label),
                  onTap: () => Navigator.of(context).pop(app.package),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        ],
      ),
    );
  }

  Future<void> _addApp() async {
    final package = await _pickApp('Ajouter une app aux favoris');
    if (package == null || package.isEmpty || !mounted) return;
    final tile = TvTile(kind: TileKind.app, label: _appLabel(package), target: package);
    setState(() => _favorites.add(tile));
    _saveFavorites();
  }

  void _addSite() {
    final url = normalizeWebUrl(_siteUrl.text);
    if (url == null) {
      setState(() => _siteMessage = 'Adresse invalide.');
      return;
    }
    final typed = _siteLabel.text.trim();
    final label = typed.isEmpty ? Uri.parse(url).host : typed;
    setState(() {
      _favorites.add(TvTile(kind: TileKind.web, label: label, target: url));
      _siteMessage = '« $label » ajouté aux favoris.';
    });
    _siteLabel.clear();
    _siteUrl.clear();
    _saveFavorites();
  }

  void _toggleAction(String entityId, bool on) {
    setState(() {
      _chosen.remove(entityId);
      if (on) _chosen.add(entityId);
    });
    unawaited(widget.prefs.setString('tv_ha_chosen', encodeIds(_chosen)));
  }

  String get _browserLabel {
    final browser = widget.prefs.getString('tv_browser') ?? '';
    return browser.isEmpty ? 'Navigateur par défaut de la TV' : _appLabel(browser);
  }

  Future<void> _pickBrowser() async {
    final package = await _pickApp('Navigateur pour les sites', withDefault: true);
    if (package == null) return;
    await widget.prefs.setString('tv_browser', package);
    if (!mounted) return;
    setState(() {});
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: kTvAmber),
        ),
      );

  Widget _favoriteRow(int index, TvTile tile) {
    final kind = switch (tile.kind) {
      TileKind.app => 'app',
      TileKind.web => 'site',
      TileKind.ha => 'maison',
    };
    return Row(
      children: [
        Expanded(child: Text('${tile.label}  ·  $kind', style: const TextStyle(fontSize: 15))),
        IconButton(
          tooltip: 'Vers la gauche',
          onPressed: index == 0 ? null : () => _moveFavorite(index, -1),
          icon: const Icon(Icons.arrow_back),
        ),
        IconButton(
          tooltip: 'Vers la droite',
          onPressed: index == _favorites.length - 1 ? null : () => _moveFavorite(index, 1),
          icon: const Icon(Icons.arrow_forward),
        ),
        IconButton(
          tooltip: 'Retirer',
          onPressed: () => _removeFavorite(index),
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final haMessage = _haMessage;
    final siteMessage = _siteMessage;
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages de Noxo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(48, 0, 48, 32),
        children: [
          _heading('Home Assistant'),
          TextField(
            controller: _url,
            decoration: const InputDecoration(
              labelText: 'Adresse',
              hintText: 'http://192.168.1.20:8123',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _token,
            obscureText: true,
            decoration: InputDecoration(
              labelText: _hasToken
                  ? "Jeton (laisser vide pour garder l'actuel)"
                  : "Jeton d'accès longue durée",
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton(
                onPressed: _saving ? null : _saveHa,
                child: const Text('Tester et enregistrer'),
              ),
              const SizedBox(width: 16),
              if (haMessage != null) Expanded(child: Text(haMessage)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            "Astuce : la télécommande de l'app Google TV sur ton téléphone permet de "
            'taper ou de coller le jeton.',
            style: _hint,
          ),
          _heading('Favoris'),
          for (final (i, tile) in _favorites.indexed) _favoriteRow(i, tile),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(onPressed: _addApp, child: const Text('Ajouter une app')),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _siteLabel,
                  decoration: const InputDecoration(labelText: 'Nom du site'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _siteUrl,
                  decoration: const InputDecoration(
                    labelText: 'Adresse du site',
                    hintText: 'https://…',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.tonal(onPressed: _addSite, child: const Text('Ajouter le site')),
            ],
          ),
          if (siteMessage != null)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(siteMessage)),
          _heading('Maison'),
          if (widget.haActions.isEmpty)
            const Text(
              "Aucune scène ni script trouvé : relie d'abord Home Assistant, puis reviens ici.",
              style: _hint,
            ),
          for (final tile in widget.haActions)
            CheckboxListTile(
              value: _chosen.contains(tile.target),
              title: Text(tile.label),
              subtitle: Text(tile.target, style: _hint),
              onChanged: (on) => _toggleAction(tile.target, on ?? false),
            ),
          _heading('Navigateur pour les sites'),
          Row(
            children: [
              Expanded(child: Text(_browserLabel, style: const TextStyle(fontSize: 15))),
              FilledButton.tonal(onPressed: _pickBrowser, child: const Text('Choisir')),
            ],
          ),
          _heading('Télévision'),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(
              onPressed: widget.platform.openSettings,
              child: const Text('Ouvrir les paramètres de la TV'),
            ),
          ),
        ],
      ),
    );
  }
}
