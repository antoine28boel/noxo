import 'package:flutter/material.dart';

import '../life/life_controller.dart';
import '../life/life_views.dart';
import 'brief.dart';
import 'panel_theme.dart';
import 'today.dart';

/// Size of the panel window, in logical pixels.
const kPanelSize = Size(400, 600);

/// Tabs of the panel.
enum PanelTab { today, tasks, projects }

/// Noxo's panel: the day (brief, reminders, agenda, tasks, evening review),
/// all the tasks, the projects, and the Home Assistant settings.
class TodayPanel extends StatefulWidget {
  const TodayPanel({
    super.key,
    required this.now,
    required this.life,
    required this.data,
    this.brief,
    required this.showEvening,
    required this.status,
    required this.configured,
    required this.haUrl,
    required this.onRefresh,
    required this.onClose,
    required this.onSaveSettings,
  });

  final DateTime now;

  /// Noxo's own tasks and projects.
  final LifeController life;

  /// Last data fetched from Home Assistant (possibly the offline cache).
  final TodayData? data;

  /// Today's brief, if Noxo has brought one.
  final Brief? brief;

  /// Whether the evening review is shown (from the evening on).
  final bool showEvening;

  /// One line about freshness: "À jour à 09:12", "Hors ligne…".
  final String status;

  /// Whether a Home Assistant address and token are saved.
  final bool configured;
  final String haUrl;

  final VoidCallback onRefresh;
  final VoidCallback onClose;

  /// Saves the address and token (an empty token keeps the saved one).
  /// Returns an error message, or null when the connection works.
  final Future<String?> Function(String url, String token) onSaveSettings;

  @override
  State<TodayPanel> createState() => _TodayPanelState();
}

class _TodayPanelState extends State<TodayPanel> {
  bool _settings = false;
  PanelTab _tab = PanelTab.today;
  late final _url = TextEditingController(text: widget.haUrl);
  final _token = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSaveSettings(_url.text, _token.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      if (error == null) {
        _token.clear();
        _settings = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: kPanelBackground,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle(
          style: const TextStyle(color: kPanelText, fontSize: 14),
          child: ListenableBuilder(
            listenable: widget.life,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                if (!_settings) _tabs(),
                Expanded(
                  child: _settings
                      ? _settingsForm()
                      : switch (_tab) {
                          PanelTab.today => _today(),
                          PanelTab.tasks => TasksView(life: widget.life),
                          PanelTab.projects => ProjectsView(life: widget.life),
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 6, 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _settings ? 'Home Assistant' : 'Noxo',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                Text(frenchDate(widget.now), style: const TextStyle(color: kPanelMuted)),
              ],
            ),
          ),
          if (!_settings && widget.configured && _tab == PanelTab.today)
            PanelButton(label: 'Actualiser', onTap: widget.onRefresh),
          PanelButton(
            label: _settings ? 'Retour' : 'Réglages',
            onTap: () => setState(() => _settings = !_settings),
          ),
          PanelButton(label: 'Fermer', onTap: widget.onClose),
        ],
      ),
    );
  }

  Widget _tabs() {
    final now = widget.life.now;
    final pending = widget.life.store.overdue(now).length + widget.life.store.dueToday(now).length;
    final labels = {
      PanelTab.today: "Aujourd'hui",
      PanelTab.tasks: pending > 0 ? 'Tâches ($pending)' : 'Tâches',
      PanelTab.projects: 'Projets',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(
        children: [
          for (final tab in PanelTab.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  color: _tab == tab ? kPanelCard : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _tab = tab),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Text(
                        labels[tab]!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _tab == tab ? kPanelAccent : kPanelMuted,
                          fontWeight: _tab == tab ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _today() {
    final data = widget.data;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      children: [
        if (widget.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(widget.status, style: const TextStyle(color: kPanelMuted, fontSize: 12)),
          ),
        ReminderCards(life: widget.life),
        if (widget.showEvening) EveningCard(life: widget.life),
        if (widget.brief case final brief? when !widget.showEvening)
          PanelSection(
            title: 'Brief',
            children: [
              Text(brief.text, style: const TextStyle(height: 1.4)),
              if (brief.byAi)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Rédigé par l\'IA de Home Assistant',
                    style: TextStyle(color: kPanelMuted, fontSize: 11),
                  ),
                ),
            ],
          ),
        TodayTasks(life: widget.life),
        ProjectsDigest(life: widget.life, onOpen: () => setState(() => _tab = PanelTab.projects)),
        if (widget.configured && data != null) ...[
          if (data.weather != null)
            PanelSection(title: 'Météo', children: [Text(weatherLabel(data.weather!))]),
          PanelSection(
            title: 'Agenda',
            children: [
              if (data.events.isEmpty)
                const Text('Rien de prévu.', style: TextStyle(color: kPanelMuted)),
              for (final e in data.events) _EventRow(event: e),
            ],
          ),
        ],
      ],
    );
  }

  Widget _settingsForm() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      children: [
        const Text(
          'Facultatif : relier Noxo à Home Assistant pour l\'agenda, la météo et '
          'l\'IA du brief. Les tâches et projets restent dans Noxo. '
          'Adresse de ton Home Assistant et jeton d\'accès longue durée '
          '(profil utilisateur → Sécurité → Jetons d\'accès longue durée). '
          'Le jeton reste sur ce PC.',
          style: TextStyle(color: kPanelMuted),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _url,
          enabled: !_saving,
          decoration: const InputDecoration(
            labelText: 'Adresse',
            hintText: 'https://ha.exemple.fr',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _token,
          enabled: !_saving,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'Jeton',
            hintText: widget.configured ? 'Laisser vide pour garder le jeton actuel' : null,
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, style: const TextStyle(color: kPanelDanger)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Test en cours…' : 'Tester et enregistrer'),
          ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final AgendaEvent event;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(eventTime(event), style: const TextStyle(color: kPanelMuted)),
          ),
          Expanded(child: Text(event.title)),
        ],
      ),
    );
  }
}
