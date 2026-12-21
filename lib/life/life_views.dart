import 'package:flutter/material.dart';

import '../assistant/panel_style.dart';
import 'life_controller.dart';
import 'parse.dart';
import 'review.dart';
import 'tasks.dart';

/// Field where a task is typed as a sentence; shows what Noxo understood.
class QuickAdd extends StatefulWidget {
  const QuickAdd({super.key, required this.life, this.projectId, this.hint});

  final LifeController life;

  /// Adds a step to this project.
  final String? projectId;
  final String? hint;

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.life.addFromText(_text.text, projectId: widget.projectId)) {
      _text.clear();
      setState(() {});
    }
    _focus.requestFocus();
  }

  String? get _understood {
    final text = _text.text.trim();
    if (text.isEmpty) return null;
    final now = widget.life.now;
    final p = parseTask(text, now);
    String? project;
    if (widget.projectId == null && p.project != null) {
      project = widget.life.store.findProject(p.project!)?.title ?? '${p.project} (nouveau)';
    }
    final kind = p.kind == TaskKind.task ? '' : '${kKindWords[p.kind]}, ';
    return kind +
        understoodLabel(
          day: p.day,
          minutes: p.minutes,
          repeat: p.repeat,
          project: project,
          now: now,
        );
  }

  @override
  Widget build(BuildContext context) {
    final understood = _understood;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            focusNode: _focus,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            textInputAction: TextInputAction.done,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hint ?? 'Ajouter : « Appeler le garage demain 9h »',
              hintStyle: const TextStyle(color: panelMuted, fontSize: 13),
              filled: true,
              fillColor: panelCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.add, color: panelAccent, size: 20),
                onPressed: _submit,
                tooltip: 'Ajouter',
              ),
            ),
          ),
          if (understood != null)
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 4),
              child: Text(
                'Compris : $understood',
                style: const TextStyle(color: panelMuted, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

/// One task: a round check box, its title, when it is due.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.life,
    required this.task,
    this.showProject = true,
    this.showToday = false,
    this.reorder = false,
  });

  final LifeController life;
  final Task task;
  final bool showProject;
  final bool showToday;

  /// Up and down buttons (steps of a project).
  final bool reorder;

  @override
  Widget build(BuildContext context) {
    final now = life.now;
    final done = task.done;
    final when = whenLabel(task, now, showToday: showToday);
    final project = task.projectId == null ? null : life.store.projects[task.projectId];
    final late = !done && task.day != null && dateOnly(task.day!).isBefore(dateOnly(now));
    final sub = [
      if (task.isNote) kKindWords[task.kind]!,
      if (when.isNotEmpty) when,
      if (showProject && project != null) project.title,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          InkResponse(
            radius: 18,
            onTap: () => done ? life.uncomplete(task.id) : life.complete(task.id),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 20,
                color: done ? panelAccent : panelMuted,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              onDoubleTap: () => _rename(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: TextStyle(
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? panelMuted : panelText,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: TextStyle(color: late ? panelError : panelMuted, fontSize: 11),
                    ),
                ],
              ),
            ),
          ),
          if (reorder) ...[
            _Tiny(icon: Icons.keyboard_arrow_up, onTap: () => life.moveStep(task.id, -1)),
            _Tiny(icon: Icons.keyboard_arrow_down, onTap: () => life.moveStep(task.id, 1)),
          ],
          PopupMenuButton<String>(
            tooltip: 'Plus',
            icon: const Icon(Icons.more_horiz, size: 18, color: panelMuted),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onSelected: (v) {
              switch (v) {
                case 'today':
                  life.reschedule(task.id, now);
                case 'tomorrow':
                  life.toTomorrow(task.id);
                case 'nodate':
                  life.reschedule(task.id, null);
                case 'rename':
                  _rename(context);
                case 'delete':
                  life.deleteTask(task.id);
              }
            },
            itemBuilder: (_) => [
              if (!done && (task.day == null || dateOnly(task.day!) != dateOnly(now)))
                const PopupMenuItem(value: 'today', child: Text("Aujourd'hui")),
              if (!done) const PopupMenuItem(value: 'tomorrow', child: Text('Demain')),
              if (!done && task.day != null)
                const PopupMenuItem(value: 'nodate', child: Text('Sans date')),
              const PopupMenuItem(value: 'rename', child: Text('Renommer')),
              const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final title = await askText(context, title: 'Renommer', initial: task.title);
    if (title != null) life.rename(task.id, title);
  }
}

class _Tiny extends StatelessWidget {
  const _Tiny({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkResponse(
    radius: 14,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: Icon(icon, size: 18, color: panelMuted),
    ),
  );
}

/// Asks for a line of text in a small dialog.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
}) {
  final text = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: panelBackground,
      title: Text(title, style: const TextStyle(fontSize: 18)),
      content: TextField(
        controller: text,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(context, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        PanelButton(label: 'Annuler', onTap: () => Navigator.pop(context)),
        PanelButton(
          label: 'OK',
          onTap: () => Navigator.pop(context, text.text.trim().isEmpty ? null : text.text.trim()),
        ),
      ],
    ),
  ).whenComplete(text.dispose);
}

/// "C'est l'heure" cards: one per task whose time has come.
class ReminderCards extends StatelessWidget {
  const ReminderCards({super.key, required this.life});

  final LifeController life;

  @override
  Widget build(BuildContext context) {
    final reminders = life.store.reminders(life.now);
    return Column(
      children: [
        for (final t in reminders)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
            decoration: BoxDecoration(
              color: panelCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: panelAccent, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "C'EST L'HEURE · ${timeLabel(t.minutes ?? 0)}",
                  style: const TextStyle(
                    color: panelAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(t.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    PanelButton(label: 'Vu', onTap: () => life.dismissReminder(t.id)),
                    PanelButton(label: 'Dans 15 min', onTap: () => life.snooze(t.id)),
                    PanelButton(label: 'Fait', onTap: () => life.complete(t.id)),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The evening review, with a button to move what is left to tomorrow.
class EveningCard extends StatelessWidget {
  const EveningCard({super.key, required this.life});

  final LifeController life;

  @override
  Widget build(BuildContext context) {
    final now = life.now;
    final canSlip = [
      ...life.store.overdue(now),
      ...life.store.dueToday(now),
    ].any((t) => !t.repeat.repeats);
    return PanelSection(
      title: 'Bilan du soir',
      children: [
        Text(eveningReview(life.store, now), style: const TextStyle(height: 1.4)),
        if (canSlip)
          Align(
            alignment: Alignment.centerRight,
            child: PanelButton(label: 'Glisser le reste à demain', onTap: life.slipToTomorrow),
          ),
      ],
    );
  }
}

/// Today's tasks (late ones first) for the "Aujourd'hui" tab.
class TodayTasks extends StatelessWidget {
  const TodayTasks({super.key, required this.life});

  final LifeController life;

  @override
  Widget build(BuildContext context) {
    final now = life.now;
    final late = life.store.overdue(now);
    final today = life.store.dueToday(now);
    final done = life.store.doneOn(now).length;
    return PanelSection(
      title: 'Tâches du jour',
      trailing: done > 0
          ? Text(
              '$done faite${done > 1 ? 's' : ''}',
              style: const TextStyle(color: panelMuted, fontSize: 11),
            )
          : null,
      children: [
        QuickAdd(life: life),
        if (late.isEmpty && today.isEmpty)
          Text(
            done > 0 ? 'Tout est fait. Bravo !' : 'Rien de prévu.',
            style: const TextStyle(color: panelMuted),
          ),
        for (final t in late) TaskTile(life: life, task: t),
        for (final t in today) TaskTile(life: life, task: t),
      ],
    );
  }
}

/// Short news of the projects for the "Aujourd'hui" tab.
class ProjectsDigest extends StatelessWidget {
  const ProjectsDigest({super.key, required this.life, required this.onOpen});

  final LifeController life;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final projects = life.store.activeProjects();
    if (projects.isEmpty) return const SizedBox.shrink();
    final notes = projectNotes(life.store, life.now);
    return PanelSection(
      title: 'Projets',
      trailing: PanelButton(label: 'Voir', onTap: onOpen),
      children: [
        for (final p in projects.take(4)) _ProgressLine(life: life, project: p),
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(n, style: const TextStyle(color: panelMuted, fontSize: 12)),
          ),
      ],
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.life, required this.project});

  final LifeController life;
  final Project project;

  @override
  Widget build(BuildContext context) {
    final progress = life.store.progress(project.id);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(project.title, overflow: TextOverflow.ellipsis)),
          SizedBox(
            width: 90,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress.ratio,
                minHeight: 6,
                backgroundColor: panelBackground,
                color: panelAccent,
              ),
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              '${progress.percent} %',
              textAlign: TextAlign.right,
              style: const TextStyle(color: panelMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Tâches" tab: everything to do, by date.
class TasksView extends StatelessWidget {
  const TasksView({super.key, required this.life, this.header = const []});

  final LifeController life;

  /// Shown first (the evening review).
  final List<Widget> header;

  @override
  Widget build(BuildContext context) {
    final now = life.now;
    final s = life.store;
    final late = s.overdue(now);
    final today = s.dueToday(now);
    final upcoming = s.upcoming(now);
    final someday = s.someday();
    final review = s.toReview(now);
    final inbox = s.inbox().where((t) => !review.contains(t)).toList();
    final done = s.doneOn(now);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      children: [
        ...header,
        QuickAdd(life: life),
        if (late.isNotEmpty)
          PanelSection(
            title: 'En retard',
            children: [for (final t in late) TaskTile(life: life, task: t)],
          ),
        PanelSection(
          title: "Aujourd'hui",
          children: [
            if (today.isEmpty) const Text('Rien de prévu.', style: TextStyle(color: panelMuted)),
            for (final t in today) TaskTile(life: life, task: t),
          ],
        ),
        if (upcoming.isNotEmpty)
          PanelSection(
            title: 'À venir',
            children: [for (final t in upcoming) TaskTile(life: life, task: t)],
          ),
        if (someday.isNotEmpty)
          PanelSection(
            title: 'Un jour',
            children: [for (final t in someday) TaskTile(life: life, task: t)],
          ),
        if (review.isNotEmpty)
          PanelSection(
            title: 'À revoir',
            children: [
              const Text(
                'Idées et questions qui n\'ont pas bougé depuis deux semaines.',
                style: TextStyle(color: panelMuted, fontSize: 12),
              ),
              for (final t in review)
                Row(
                  children: [
                    Expanded(
                      child: TaskTile(life: life, task: t),
                    ),
                    PanelButton(label: 'Garder', onTap: () => life.keep(t.id)),
                  ],
                ),
            ],
          ),
        if (inbox.isNotEmpty)
          PanelSection(
            title: 'Boîte à idées',
            children: [for (final t in inbox) TaskTile(life: life, task: t)],
          ),
        if (done.isNotEmpty)
          PanelSection(
            title: 'Fait aujourd\'hui',
            children: [
              for (final c in done)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('✓  ${c.title}', style: const TextStyle(color: panelMuted)),
                ),
            ],
          ),
        const Padding(
          padding: EdgeInsets.only(top: 4, left: 4),
          child: Text(
            'Astuces : « chaque lundi 18h », « le 5 de chaque mois », « dans 2 heures », '
            '« #projet » pour le ranger dans un projet (créé s\'il n\'existe pas), '
            '« idée : », « question : », « ressource : » pour une note. '
            'Double-clic sur une tâche pour la renommer.',
            style: TextStyle(color: panelMuted, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

/// The "Projets" tab: projects with their steps and progress.
class ProjectsView extends StatefulWidget {
  const ProjectsView({super.key, required this.life});

  final LifeController life;

  @override
  State<ProjectsView> createState() => _ProjectsViewState();
}

class _ProjectsViewState extends State<ProjectsView> {
  final _name = TextEditingController();
  final _open = <String>{};
  bool _showFinished = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final text = _name.text.trim();
    if (text.isEmpty) return;
    // « Site web pour le 15 janvier »: the date is the deadline.
    final parsed = parseTask(text, widget.life.now);
    final p = widget.life.addProject(parsed.title, deadline: parsed.day);
    if (p != null) _open.add(p.id);
    _name.clear();
  }

  @override
  Widget build(BuildContext context) {
    final life = widget.life;
    final active = life.store.activeProjects();
    final finished = life.store.finishedProjects();
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: _name,
            onSubmitted: (_) => _create(),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Nouveau projet : « Rénover la salle de bain pour mars »',
              hintStyle: const TextStyle(color: panelMuted, fontSize: 13),
              filled: true,
              fillColor: panelCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.add, color: panelAccent, size: 20),
                onPressed: _create,
              ),
            ),
          ),
        ),
        if (active.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Aucun projet en cours. Donne-lui un nom, puis découpe-le en étapes : '
              'Noxo suivra l\'avancée et te dira quand il stagne.',
              style: TextStyle(color: panelMuted),
            ),
          ),
        for (final p in active) _projectCard(p),
        if (finished.isNotEmpty) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: PanelButton(
              label: _showFinished
                  ? 'Masquer les projets terminés'
                  : 'Projets terminés (${finished.length})',
              onTap: () => setState(() => _showFinished = !_showFinished),
            ),
          ),
          if (_showFinished)
            for (final p in finished)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('✓  ${p.title}', style: const TextStyle(color: panelMuted)),
                    ),
                    PanelButton(
                      label: 'Reprendre',
                      onTap: () => life.finishProject(p.id, finished: false),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }

  Widget _projectCard(Project p) {
    final life = widget.life;
    final now = life.now;
    final progress = life.store.progress(p.id);
    final open = _open.contains(p.id);
    final deadline = p.deadline;
    final late = deadline != null && deadline.isBefore(dateOnly(now));
    final steps = life.store.steps(p.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: panelCard, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => open ? _open.remove(p.id) : _open.add(p.id)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.title,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (p.status != ProjectStatus.active)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            kStatusLabels[p.status]!,
                            style: const TextStyle(color: panelMuted, fontSize: 12),
                          ),
                        ),
                      if (deadline != null)
                        Text(
                          dayLabel(deadline, now),
                          style: TextStyle(color: late ? panelError : panelMuted, fontSize: 12),
                        ),
                      Icon(
                        open ? Icons.expand_less : Icons.expand_more,
                        size: 18,
                        color: panelMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: progress.ratio,
                            minHeight: 6,
                            backgroundColor: panelBackground,
                            color: panelAccent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${progress.done}/${progress.total}',
                        style: const TextStyle(color: panelMuted, fontSize: 12),
                      ),
                    ],
                  ),
                  if (progress.next != null && !open)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Prochaine étape : ${progress.next!.title}',
                        style: const TextStyle(color: panelMuted, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final s in steps)
                    TaskTile(
                      life: life,
                      task: s,
                      showProject: false,
                      showToday: true,
                      reorder: true,
                    ),
                  Padding(
                    padding: const EdgeInsets.only(left: 6, top: 4),
                    child: QuickAdd(
                      life: life,
                      projectId: p.id,
                      hint: 'Étape : « Demander 3 devis avant vendredi »',
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      PanelButton(
                        label: deadline == null ? 'Échéance' : 'Changer l\'échéance',
                        onTap: () => _askDeadline(p),
                      ),
                      PanelButton(
                        label: 'Renommer',
                        onTap: () async {
                          final t = await askText(context, title: 'Renommer', initial: p.title);
                          if (t != null) life.renameProject(p.id, t);
                        },
                      ),
                      PopupMenuButton<ProjectStatus>(
                        tooltip: 'Statut',
                        onSelected: (status) => life.setStatus(p.id, status),
                        itemBuilder: (_) => [
                          for (final st in ProjectStatus.values)
                            CheckedPopupMenuItem(
                              value: st,
                              checked: p.status == st,
                              child: Text(kStatusLabels[st]!),
                            ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                          child: Text(
                            'Statut : ${kStatusLabels[p.status]}',
                            style: const TextStyle(color: panelAccent),
                          ),
                        ),
                      ),
                      PanelButton(label: 'Terminé', onTap: () => life.finishProject(p.id)),
                      PanelButton(
                        label: 'Supprimer',
                        color: panelError,
                        onTap: () => _confirmDelete(p),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _askDeadline(Project p) async {
    final text = await askText(
      context,
      title: 'Échéance de « ${p.title} »',
      hint: '« 15 mars », « dans 3 semaines », vide = aucune',
    );
    if (!mounted) return;
    if (text == null) {
      widget.life.setDeadline(p.id, null);
      return;
    }
    final day = parseTask(text, widget.life.now).day;
    if (day != null) widget.life.setDeadline(p.id, day);
  }

  Future<void> _confirmDelete(Project p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panelBackground,
        title: Text('Supprimer « ${p.title} » ?', style: const TextStyle(fontSize: 18)),
        content: const Text('Le projet et ses étapes seront effacés.'),
        actions: [
          PanelButton(label: 'Annuler', onTap: () => Navigator.pop(context, false)),
          PanelButton(
            label: 'Supprimer',
            color: panelError,
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (ok == true) widget.life.deleteProject(p.id);
  }
}

/// A small text button in the panel's accent colour.
class PanelButton extends StatelessWidget {
  const PanelButton({super.key, required this.label, required this.onTap, this.color});

  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color ?? panelAccent,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label),
    );
  }
}
