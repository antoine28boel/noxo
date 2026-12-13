import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' as services;
import 'package:shared_preferences/shared_preferences.dart';

import '../assistant/brief.dart';
import '../assistant/ha_client.dart';
import '../assistant/today.dart';
import 'settings_screen.dart';
import 'tiles.dart';
import 'tv_owl.dart';
import 'tv_platform.dart';
import 'tv_theme.dart';
import 'tv_tile_card.dart';

/// The TV's home screen: Noxo and his word of the day on the left, rows of
/// tiles on the right (favourites, home actions, today, every app).
class TvHome extends StatefulWidget {
  const TvHome({super.key, required this.prefs, this.platform = const TvPlatform()});

  final SharedPreferences prefs;
  final TvPlatform platform;

  @override
  State<TvHome> createState() => _TvHomeState();
}

class _TvHomeState extends State<TvHome> {
  final _owlKey = GlobalKey();
  final _mood = OwlMood();

  List<InstalledApp> _apps = const [];
  List<TvTile> _favorites = kDefaultFavorites;
  List<TvTile> _haActions = const [];
  List<String>? _haChosen;
  TodayData? _today;
  Brief? _brief;
  String? _haError;

  DateTime _now = DateTime.now();
  DateTime _lastInput = DateTime.now();
  bool _refreshing = false;
  bool _briefing = false;

  Timer? _clock;
  Timer? _refresh;
  AppLifecycleListener? _life;

  String get _haUrl => widget.prefs.getString('ha_url') ?? '';
  String get _haToken => widget.prefs.getString('ha_token') ?? '';
  bool get _haConfigured => _haUrl.isNotEmpty && _haToken.isNotEmpty;

  String? get _browser {
    final browser = widget.prefs.getString('tv_browser');
    return browser == null || browser.isEmpty ? null : browser;
  }

  Brief? get _todayBrief {
    final brief = _brief;
    return brief != null && brief.day == dayKey(_now) ? brief : null;
  }

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    services.HardwareKeyboard.instance.addHandler(_onKey);
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
    _refresh = Timer.periodic(const Duration(minutes: 15), (_) => _refreshHa());
    // Back from an app: its list may have changed, and time has passed.
    _life = AppLifecycleListener(onResume: () {
      unawaited(_loadApps());
      unawaited(_refreshHa());
    });
    unawaited(_loadApps());
    unawaited(_refreshHa());
  }

  @override
  void dispose() {
    services.HardwareKeyboard.instance.removeHandler(_onKey);
    _clock?.cancel();
    _refresh?.cancel();
    _life?.dispose();
    _mood.dispose();
    super.dispose();
  }

  void _loadPrefs() {
    final prefs = widget.prefs;
    _favorites = decodeTiles(prefs.getString('tv_favorites')) ?? kDefaultFavorites;
    _haActions = decodeTiles(prefs.getString('tv_ha_cache')) ?? const [];
    _haChosen = decodeIds(prefs.getString('tv_ha_chosen'));
    final today = prefs.getString('today_cache');
    if (today != null) {
      try {
        _today = TodayData.fromJson(jsonDecode(today));
      } on FormatException {
        _today = null;
      }
    }
    final brief = prefs.getString('brief');
    if (brief != null) {
      try {
        _brief = Brief.fromJson(jsonDecode(brief));
      } on FormatException {
        _brief = null;
      }
    }
  }

  /// Any key of the remote wakes Noxo up.
  bool _onKey(services.KeyEvent event) {
    final wasAsleep = _mood.sleeping;
    _lastInput = DateTime.now();
    if (wasAsleep) _tick();
    return false;
  }

  void _tick() {
    final now = DateTime.now();
    _mood.sleeping = owlShouldSleep(now, _lastInput);
    if (!mounted) return;
    setState(() => _now = now);
    unawaited(_checkBrief());
  }

  Future<void> _loadApps() async {
    final apps = await widget.platform.listApps();
    if (!mounted) return;
    setState(() => _apps = apps);
  }

  /// Reads the home actions and today's data from Home Assistant; keeps the
  /// last ones if it fails.
  Future<void> _refreshHa() async {
    if (!_haConfigured || _refreshing) return;
    _refreshing = true;
    try {
      final client = HaClient(_haUrl, _haToken);
      final states = await client.states();
      final actions = discoverHaActions(states);
      final today = await client.fetchToday(DateTime.now(), states: states);
      await widget.prefs.setString('tv_ha_cache', encodeTiles(actions));
      await widget.prefs.setString('today_cache', jsonEncode(today.toJson()));
      if (!mounted) return;
      setState(() {
        _haActions = actions;
        _today = today;
        _haError = null;
      });
      unawaited(_checkBrief());
    } on HaException catch (e) {
      if (mounted) setState(() => _haError = e.message);
    } catch (_) {
      if (mounted) setState(() => _haError = 'Home Assistant injoignable');
    } finally {
      _refreshing = false;
    }
  }

  /// Once a day, Noxo writes his word of the day (by Home Assistant's AI if
  /// there is one, else by himself).
  Future<void> _checkBrief() async {
    final now = DateTime.now();
    final today = _today;
    if (!_haConfigured || _briefing || _mood.sleeping) return;
    if (today == null || !isFromToday(today, now) || !briefDue(now, _brief?.day)) return;
    _briefing = true;
    try {
      final ai = await HaClient(_haUrl, _haToken).aiBrief(today, now);
      final brief = Brief(day: dayKey(now), text: ai ?? offlineBrief(today, now), byAi: ai != null);
      await widget.prefs.setString('brief', jsonEncode(brief.toJson()));
      if (!mounted) return;
      setState(() => _brief = brief);
    } finally {
      _briefing = false;
    }
  }

  /// Noxo looks at the tile that has the focus.
  void _lookAt(Rect target) {
    final box = _owlKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final eyes = box.localToGlobal(Offset(box.size.width / 2, box.size.height * 0.45));
    final d = target.center - eyes;
    _mood.look = Offset((d.dx / 400).clamp(-1.0, 1.0), (d.dy / 250).clamp(-1.0, 1.0));
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 4)));
  }

  Future<void> _press(TvTile tile) async {
    switch (tile.kind) {
      case TileKind.app:
        final ok = await widget.platform.launchApp(tile.target);
        if (!ok) _say("${tile.label} n'est pas installée sur cette TV.");
      case TileKind.web:
        await _openWeb(tile.target);
      case TileKind.ha:
        await _runHa(tile);
    }
  }

  Future<void> _openWeb(String url) async {
    final ok = await widget.platform.openUrl(url, browser: _browser);
    if (!ok) {
      _say('Aucun navigateur pour ouvrir ce site : installes-en un depuis le Play Store '
          '(TV Bro, par exemple).');
    }
  }

  Future<void> _runHa(TvTile tile) async {
    final service = haServiceFor(tile.target);
    if (service == null || !_haConfigured) return;
    try {
      await HaClient(_haUrl, _haToken)
          .callService(service.$1, service.$2, {'entity_id': tile.target});
      _mood.cheer();
      _say("C'est fait : ${tile.label}.");
    } on HaException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Home Assistant injoignable.');
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => TvSettings(
        prefs: widget.prefs,
        apps: _apps,
        haActions: _haActions,
        platform: widget.platform,
      ),
    ));
    if (!mounted) return;
    setState(_loadPrefs);
    unawaited(_refreshHa());
  }

  InstalledApp? _app(String package) {
    for (final app in _apps) {
      if (app.package == package) return app;
    }
    return null;
  }

  static IconData _haIcon(String entityId) {
    if (entityId.startsWith('scene.')) return Icons.auto_awesome;
    if (entityId.startsWith('script.')) return Icons.play_circle_outline;
    if (entityId.startsWith('light.')) return Icons.lightbulb_outline;
    return Icons.power_settings_new;
  }

  Widget _tileCard(TvTile tile, {bool autofocus = false}) {
    switch (tile.kind) {
      case TileKind.app:
        final app = _app(tile.target);
        return TvTileCard(
          label: tile.label,
          subtitle: app == null && _apps.isNotEmpty ? 'Pas installée' : null,
          dimmed: app == null && _apps.isNotEmpty,
          banner: app != null && app.isBanner ? MemoryImage(app.image) : null,
          iconImage: app != null && !app.isBanner ? MemoryImage(app.image) : null,
          icon: Icons.apps,
          autofocus: autofocus,
          onFocused: _lookAt,
          onPressed: () => _press(tile),
        );
      case TileKind.web:
        return TvTileCard(
          label: tile.label,
          icon: Icons.public,
          autofocus: autofocus,
          onFocused: _lookAt,
          onPressed: () => _press(tile),
        );
      case TileKind.ha:
        return TvTileCard(
          label: tile.label,
          icon: _haIcon(tile.target),
          autofocus: autofocus,
          onFocused: _lookAt,
          onPressed: () => _press(tile),
        );
    }
  }

  List<Widget> _favoriteCards() {
    final cards = <Widget>[
      for (final (i, tile) in _favorites.indexed) _tileCard(tile, autofocus: i == 0),
    ];
    if (_haConfigured) {
      cards.add(TvTileCard(
        label: 'Home Assistant',
        icon: Icons.home_outlined,
        autofocus: cards.isEmpty,
        onFocused: _lookAt,
        onPressed: () => _openWeb(_haUrl),
      ));
    }
    cards.add(TvTileCard(
      label: 'Réglages',
      icon: Icons.settings_outlined,
      autofocus: cards.isEmpty,
      onFocused: _lookAt,
      onPressed: _openSettings,
    ));
    return cards;
  }

  List<Widget> _homeCards() {
    if (!_haConfigured) {
      return [
        TvTileCard(
          label: 'Relier Home Assistant',
          icon: Icons.home_outlined,
          onFocused: _lookAt,
          onPressed: _openSettings,
        ),
      ];
    }
    final shown = shownActions(_haActions, _haChosen);
    if (shown.isEmpty) {
      return [
        TvTileCard(
          label: _haError ?? 'Aucune scène ni script',
          subtitle: 'OK pour réessayer',
          icon: Icons.refresh,
          onFocused: _lookAt,
          onPressed: _refreshHa,
        ),
      ];
    }
    return [for (final tile in shown) _tileCard(tile)];
  }

  List<Widget> _appCards() {
    return [
      for (final app in _apps)
        TvTileCard(
          label: app.label,
          banner: app.isBanner ? MemoryImage(app.image) : null,
          iconImage: app.isBanner ? null : MemoryImage(app.image),
          onFocused: _lookAt,
          onPressed: () => _press(TvTile(kind: TileKind.app, label: app.label, target: app.package)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // The Back button never leaves the home screen.
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [kTvBark, kTvNight],
            ),
          ),
          child: SafeArea(
            // TVs may crop the edges of the picture (overscan).
            minimum: const EdgeInsets.fromLTRB(40, 28, 24, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 240, child: _sidePanel()),
                const SizedBox(width: 24),
                Expanded(child: _rows()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidePanel() {
    final weather = _today?.weather;
    final date = frenchDate(_now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          hhmm(_now),
          style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w300, color: kTvCream),
        ),
        Text(
          '${date[0].toUpperCase()}${date.substring(1)}',
          style: const TextStyle(fontSize: 15, color: Colors.white70),
        ),
        if (weather != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(weatherLabel(weather),
                style: const TextStyle(fontSize: 15, color: kTvAmber)),
          ),
        const SizedBox(height: 12),
        SizedBox(key: _owlKey, width: 220, height: 170, child: TvOwl(mood: _mood)),
        const SizedBox(height: 10),
        _bubble(),
      ],
    );
  }

  String get _bubbleText {
    if (_mood.sleeping) return 'Zzz… Appuie sur une touche pour me réveiller.';
    if (!_haConfigured) {
      return 'Hou hou ! Relie-moi à Home Assistant dans les réglages : '
          'je te préparerai ta journée.';
    }
    final brief = _todayBrief;
    if (brief != null) return brief.text;
    final today = _today;
    if (today != null && isFromToday(today, _now)) return offlineBrief(today, _now);
    return 'Hou hou ! Je regarde ce que te réserve la journée…';
  }

  Widget _bubble() {
    return Container(
      width: 230,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: kTvCream,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        _bubbleText,
        maxLines: 7,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13.5, height: 1.3, color: kTvBark),
      ),
    );
  }

  Widget _rows() {
    final today = _today;
    // A Column (not a lazy list): every row exists, so the remote can always
    // move down to the next one.
    return SingleChildScrollView(
      clipBehavior: Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section('Favoris', _favoriteCards()),
          _section('Maison', _homeCards()),
          if (today != null &&
              isFromToday(today, _now) &&
              (today.events.isNotEmpty || today.tasks.isNotEmpty))
            _todaySection(today),
          if (_apps.isNotEmpty) _section('Applications', _appCards()),
        ],
      ),
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(left: 8, bottom: 6),
        child: Text(
          text,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: kTvCream),
        ),
      );

  Widget _section(String title, List<Widget> cards) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(title),
          SizedBox(
            height: TvTileCard.height + 20,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              itemCount: cards.length,
              separatorBuilder: (context, index) => const SizedBox(width: 16),
              itemBuilder: (context, index) => cards[index],
            ),
          ),
        ],
      ),
    );
  }

  Widget _todaySection(TodayData today) {
    final lines = <String>[
      for (final e in today.events)
        if (e.allDay || e.end.isAfter(_now)) '${eventTime(e)}  ${e.title}',
      for (final t in today.tasks) '☐  $t',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title("Aujourd'hui"),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final line in lines.take(8))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: kTvCard,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(line, style: const TextStyle(fontSize: 13, color: kTvCream)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
