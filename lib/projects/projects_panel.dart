import 'package:flutter/material.dart';

import '../assistant/today.dart';
import 'projects.dart';

const _card = Color(0xFF3A2D23);
const _text = Color(0xFFF5E9D3);
const _muted = Color(0xFFBFAE95);
const _accent = Color(0xFFF2B53A);
const _background = Color(0xFF2B211A);

/// "25/12 09:00", or "aujourd'hui 14:30" / "demain 09:00".
String reminderLabel(DateTime at, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = day.difference(today).inDays;
  final d = switch (diff) {
    0 => "aujourd'hui",
    1 => 'demain',
    _ => '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')}',
  };
  return '$d ${hhmm(at)}';
}

/// The projects panel: quick capture, reminders, ideas to look at again,
/// and every project with its notes sorted by kind.
class ProjectsPanel extends StatefulWidget {
  const ProjectsPanel({
    super.key,
    required this.book,
    required this.onChanged,
    required this.onToday,
    required this.onClose,
  });

  /// Changed in place; [onChanged] saves it.
  final ProjectBook book;
  final VoidCallback onChanged;
  final VoidCallback onToday;
  final VoidCallback onClose;

  @override
  State<ProjectsPanel> createState() => _ProjectsPanelState();
}

class _ProjectsPanelState extends State<ProjectsPanel> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _open = <String>{};
  bool _showDone = false;
  String? _feedback;

  ProjectBook get _book => widget.book;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    widget.onChanged();
    setState(() {});
  }

  void _capture() {
    final line = _input.text;
    if (line.trim().isEmpty) return;
    final now = DateTime.now();
    final r = _book.capture(line, now);
    final note = r.note;
    final project = r.project;
    if (note == null && project == null) {
      setState(() => _feedback = 'Rien à noter.');
      return;
    }
    _input.clear();
    _focus.requestFocus();
    if (project != null) _open.add(project.id);
    final where = project == null ? 'la boîte de réception' : '« ${project.name} »';
    _feedback = note == null
        ? 'Projet « ${project!.name} » créé.'
        : 'Rangé dans $where'
            '${r.newProject ? ' (nouveau projet)' : ''}'
            '${note.remindAt != null ? ' · rappel ${reminderLabel(note.remindAt!, now)}' : ''}.';
    _changed();
  }

  void _setNote(Note n, Note Function(Note n, DateTime now) change) {
    _book.putNote(change(n, DateTime.now()));
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = _book.dueReminders(now);
    final later = _book.laterToday(now);
    final stale = _book.stale(now);
    final inbox = [for (final n in _book.notesOf(null)) if (!n.done) n];
    final byStatus = {
      for (final s in ProjectStatus.values)
        s: [for (final p in _book.liveProjects) if (p.status == s) p]
          ..sort((a, b) => nameKey(a.name).compareTo(nameKey(b.name))),
    };

    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: _background,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle(
          style: const TextStyle(color: _text, fontSize: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              _captureField(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                  children: [
                    if (due.isNotEmpty)
                      _Section(title: 'Rappels', children: [
                        for (final n in due) _reminderRow(n, now),
                      ]),
                    if (later.isNotEmpty)
                      _Section(title: "Plus tard aujourd'hui", children: [
                        for (final n in later) _noteRow(n, now, showProject: true),
                      ]),
                    if (stale.isNotEmpty)
                      _Section(title: 'À revoir', children: [
                        for (final n in stale) _staleRow(n),
                      ]),
                    if (inbox.isNotEmpty)
                      _Section(title: 'Boîte de réception', children: [
                        for (final n in inbox) _noteRow(n, now, canFile: true),
                      ]),
                    for (final s in [
                      ProjectStatus.active,
                      ProjectStatus.upcoming,
                      ProjectStatus.paused,
                    ])
                      if (byStatus[s]!.isNotEmpty)
                        _Section(title: projectStatusLabels[s]!, children: [
                          for (final p in byStatus[s]!) _projectTile(p, now),
                        ]),
                    if (byStatus[ProjectStatus.done]!.isNotEmpty)
                      _Section(title: 'Terminés', children: [
                        InkWell(
                          onTap: () => setState(() => _showDone = !_showDone),
                          child: Text(
                            _showDone
                                ? 'Masquer'
                                : 'Afficher (${byStatus[ProjectStatus.done]!.length})',
                            style: const TextStyle(color: _muted),
                          ),
                        ),
                        if (_showDone)
                          for (final p in byStatus[ProjectStatus.done]!) _projectTile(p, now),
                      ]),
                    if (_book.liveProjects.isEmpty && _book.liveNotes.isEmpty)
                      const _Section(title: 'Pour commencer', children: [
                        Text(
                          'Note une idée en tapant par exemple :\n'
                          '#noxo idée : chasse au curseur @lundi\n\n'
                          '#projet range dans ce projet (créé s\'il n\'existe pas, '
                          '_ pour les espaces). Préfixes : idée, tâche, question, '
                          'ressource. @ pour un rappel : demain, lundi, 25/12, +3j, '
                          '14h, lundi 14h…',
                          style: TextStyle(height: 1.4),
                        ),
                      ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final count = _book.liveProjects.where((p) => p.status != ProjectStatus.done).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Projets',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                Text(count == 0 ? 'Aucun projet ouvert' : '$count ouverts',
                    style: const TextStyle(color: _muted)),
              ],
            ),
          ),
          _HeaderButton(label: "Aujourd'hui", onTap: widget.onToday),
          _HeaderButton(label: 'Fermer', onTap: widget.onClose),
        ],
      ),
    );
  }

  Widget _captureField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _input,
            focusNode: _focus,
            autofocus: true,
            onSubmitted: (_) => _capture(),
            decoration: InputDecoration(
              isDense: true,
              hintText: '#projet idée : texte @demain',
              suffixIcon: IconButton(
                  icon: const Icon(Icons.add, color: _accent), onPressed: _capture),
            ),
          ),
          if (_feedback != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 2),
              child: Text(_feedback!, style: const TextStyle(color: _muted, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  String? _projectName(Note n) =>
      n.projectId == null ? null : _book.projects[n.projectId]?.name;

  Widget _reminderRow(Note n, DateTime now) {
    final project = _projectName(n);
    return _Row(
      text: n.text,
      detail: [if (project != null) project, reminderLabel(n.remindAt!, now)].join(' · '),
      actions: [
        _Action('Fait', () => _setNote(n, (n, t) => n.copyWith(done: true, updatedAt: t))),
        _Action(
            'Demain',
            () => _setNote(
                n,
                (n, t) => n.copyWith(
                    remindAt: () => parseWhen('demain', null, null, t),
                    reminded: false,
                    updatedAt: t))),
        _Action(
            'Oublier',
            () => _setNote(
                n, (n, t) => n.copyWith(remindAt: () => null, reminded: false, updatedAt: t))),
      ],
    );
  }

  Widget _staleRow(Note n) {
    final project = _projectName(n);
    final days = DateTime.now().difference(n.updatedAt).inDays;
    return _Row(
      text: n.text,
      detail: [if (project != null) project, 'notée il y a $days j'].join(' · '),
      actions: [
        _Action('Vu', () => _setNote(n, (n, t) => n.copyWith(reviewedAt: t, updatedAt: t))),
        _Action('Fait', () => _setNote(n, (n, t) => n.copyWith(done: true, updatedAt: t))),
        _Action('Effacer',
            () => _setNote(n, (n, t) => n.copyWith(deleted: true, updatedAt: t))),
      ],
    );
  }

  Widget _noteRow(Note n, DateTime now, {bool showProject = false, bool canFile = false}) {
    final project = showProject ? _projectName(n) : null;
    final detail = [
      if (project != null) project,
      if (showProject || canFile) noteKindLabels[n.kind]!.toLowerCase(),
      if (n.remindAt != null) 'rappel ${reminderLabel(n.remindAt!, now)}',
    ].join(' · ');
    return _Row(
      text: n.text,
      done: n.done,
      detail: detail.isEmpty ? null : detail,
      onToggle: () => _setNote(n, (n, t) => n.copyWith(done: !n.done, updatedAt: t)),
      actions: [
        if (canFile && _book.liveProjects.isNotEmpty)
          _Action('Ranger', () => _fileNote(n)),
        _Action('Effacer', () => _setNote(n, (n, t) => n.copyWith(deleted: true, updatedAt: t))),
      ],
    );
  }

  Future<void> _fileNote(Note n) async {
    final projects = _book.liveProjects.where((p) => p.status != ProjectStatus.done).toList()
      ..sort((a, b) => nameKey(a.name).compareTo(nameKey(b.name)));
    final chosen = await showDialog<Project>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Ranger dans…'),
        children: [
          for (final p in projects)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(context, p), child: Text(p.name)),
        ],
      ),
    );
    if (chosen == null) return;
    _setNote(n, (n, t) => n.copyWith(projectId: () => chosen.id, updatedAt: t));
  }

  Widget _projectTile(Project p, DateTime now) {
    final notes = _book.notesOf(p.id);
    final open = notes.where((n) => !n.done).toList();
    final doneCount = notes.length - open.length;
    final expanded = _open.contains(p.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => setState(() => expanded ? _open.remove(p.id) : _open.add(p.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: expanded ? '▾ ' : '▸ ', style: const TextStyle(color: _muted)),
                    TextSpan(
                        text: p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(
                        text: '  ${open.length}${doneCount > 0 ? ' (+$doneCount faites)' : ''}',
                        style: const TextStyle(color: _muted, fontSize: 12)),
                  ])),
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Statut',
              icon: const Icon(Icons.more_horiz, color: _muted, size: 18),
              onSelected: (choice) {
                final t = DateTime.now();
                if (choice == 'delete') {
                  _book.deleteProject(p.id, t);
                } else {
                  final status = ProjectStatus.values.byName(choice);
                  _book.putProject(p.copyWith(status: status, updatedAt: t));
                }
                _changed();
              },
              itemBuilder: (context) => [
                for (final s in ProjectStatus.values)
                  if (s != p.status)
                    PopupMenuItem(
                        value: s.name, child: Text('Passer en « ${projectStatusLabels[s]} »')),
                const PopupMenuItem(value: 'delete', child: Text('Supprimer le projet')),
              ],
            ),
          ],
        ),
        if (expanded) ...[
          if (open.isEmpty)
            const Padding(
              padding: EdgeInsets.only(left: 14, bottom: 6),
              child: Text('Rien en attente.', style: TextStyle(color: _muted)),
            ),
          for (final kind in NoteKind.values)
            if (open.where((n) => n.kind == kind).toList() case final list
                when list.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 4),
                child: Text(noteKindLabels[kind]!,
                    style: const TextStyle(color: _accent, fontSize: 12)),
              ),
              for (final n in list)
                Padding(
                    padding: const EdgeInsets.only(left: 14), child: _noteRow(n, now)),
            ],
        ],
      ],
    );
  }
}

class _Action {
  const _Action(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;
}

class _Row extends StatelessWidget {
  const _Row({
    required this.text,
    this.detail,
    this.done = false,
    this.onToggle,
    this.actions = const [],
  });

  final String text;
  final String? detail;
  final bool done;
  final VoidCallback? onToggle;
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onToggle != null)
            InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.only(right: 6, top: 1),
                child: Icon(done ? Icons.check_box : Icons.check_box_outline_blank,
                    size: 18, color: _muted),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text,
                    style: done
                        ? const TextStyle(
                            color: _muted, decoration: TextDecoration.lineThrough)
                        : null),
                if (detail != null)
                  Text(detail!, style: const TextStyle(color: _muted, fontSize: 11)),
                if (actions.isNotEmpty)
                  Wrap(spacing: 12, children: [
                    for (final a in actions)
                      InkWell(
                        onTap: a.onTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(a.label,
                              style: const TextStyle(color: _accent, fontSize: 12)),
                        ),
                      ),
                  ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: _accent,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 36),
      ),
      child: Text(label),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(title.toUpperCase(),
                style: const TextStyle(
                    color: _accent, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
          ),
          ...children,
        ],
      ),
    );
  }
}
