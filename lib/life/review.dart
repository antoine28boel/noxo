// What Noxo says about the tasks and projects: the lines given to the
// morning brief, the evening review, and the short labels of the panel.
//
// Pure Dart.

import 'tasks.dart';

/// From this hour Noxo brings the evening review.
const kEveningFromHour = 19;

String _dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Whether today's evening review still has to be brought. [lastDay]: the
/// day of the last one.
bool eveningDue(DateTime now, String? lastDay) =>
    now.hour >= kEveningFromHour && lastDay != _dayKey(now);

/// "09:05" for 545 minutes.
String timeLabel(int minutes) => _hhmm(minutes);

String _hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

const _shortDays = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _shortMonths = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.', //
];

/// "aujourd'hui", "demain", "hier", "jeu. 24 déc.".
String dayLabel(DateTime day, DateTime now) {
  final diff = dateOnly(day).difference(dateOnly(now)).inHours / 24;
  final n = diff.round();
  if (n == 0) return "aujourd'hui";
  if (n == 1) return 'demain';
  if (n == -1) return 'hier';
  if (n > 1 && n < 7) return _longDays[day.weekday - 1];
  final year = day.year != now.year ? ' ${day.year}' : '';
  return '${_shortDays[day.weekday - 1]} ${day.day} ${_shortMonths[day.month - 1]}$year';
}

const _longDays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

/// When a task is due, in a few words: "09:00", "demain 18:30",
/// "vendredi · chaque semaine"… Empty for a task without a date.
String whenLabel(Task t, DateTime now, {bool showToday = false}) {
  final day = t.day;
  if (day == null) return '';
  final parts = <String>[];
  final isToday = dateOnly(day) == dateOnly(now);
  if (!isToday || showToday) parts.add(dayLabel(day, now));
  if (t.minutes != null) parts.add(_hhmm(t.minutes!));
  var label = parts.join(' ');
  if (t.repeat.repeats) label = label.isEmpty ? t.repeat.label : '$label · ${t.repeat.label}';
  return label;
}

/// How Noxo understood a sentence, shown under the quick-add field.
String understoodLabel({
  required DateTime? day,
  required int? minutes,
  required Recurrence repeat,
  required String? project,
  required DateTime now,
}) {
  final parts = <String>[];
  if (day != null) {
    parts.add(dayLabel(day, now));
    if (minutes != null) parts.add('à ${_hhmm(minutes)}');
  }
  if (repeat.repeats) parts.add(repeat.label);
  if (project != null) parts.add('projet « $project »');
  return parts.isEmpty ? 'sans date' : parts.join(', ');
}

/// "« Ménage »" or "« Ménage » et « Courses »" or "« A », « B » et 2 autres".
String _quoted(List<String> titles, {int max = 2}) {
  final q = [for (final t in titles) '« $t »'];
  if (q.length <= max) {
    if (q.length == 1) return q.first;
    return '${q.sublist(0, q.length - 1).join(', ')} et ${q.last}';
  }
  final rest = q.length - max;
  return '${q.take(max).join(', ')} et $rest autre${rest > 1 ? 's' : ''}';
}

/// Days since a project last moved, from which Noxo mentions it.
const kStaleProjectDays = 7;

/// Deadline of a project close enough to be mentioned.
const kDeadlineSoonDays = 3;

/// What the projects deserve to be told: deadlines close or passed,
/// projects that have not moved for a while.
List<String> projectNotes(LifeStore store, DateTime now) {
  final notes = <String>[];
  final today = dateOnly(now);
  for (final p in store.activeProjects()) {
    // Projects to come or on pause are left in peace.
    if (p.status != ProjectStatus.active) continue;
    final progress = store.progress(p.id);
    final deadline = p.deadline;
    if (deadline != null) {
      final days = deadline.difference(today).inHours ~/ 24;
      if (days < 0) {
        notes.add('Projet « ${p.title} » : échéance dépassée (${progress.percent} %).');
        continue;
      }
      if (days <= kDeadlineSoonDays) {
        final when = days == 0 ? "aujourd'hui" : (days == 1 ? 'demain' : 'dans $days jours');
        notes.add('Projet « ${p.title} » : échéance $when, ${progress.percent} % fait.');
        continue;
      }
    }
    final idle = now.difference(store.lastActivity(p.id)).inDays;
    if (idle >= kStaleProjectDays && progress.next != null) {
      notes.add(
        'Projet « ${p.title} » : rien depuis $idle jours. '
        'Prochaine étape : ${progress.next!.title}.',
      );
    }
  }
  return notes;
}

/// The tasks of the day for the morning brief: "09:00 Dentiste", "Courses",
/// overdue ones marked as such.
List<String> briefTasks(LifeStore store, DateTime now) => [
  for (final t in store.overdue(now)) '${t.title} (en retard)',
  for (final t in store.dueToday(now))
    t.minutes == null ? t.title : '${_hhmm(t.minutes!)} ${t.title}',
];

/// The evening review: what was done, what is left, the projects, tomorrow.
String eveningReview(LifeStore store, DateTime now) {
  final words = <String>[];
  final done = store.doneOn(now);
  final left = [...store.overdue(now), ...store.dueToday(now)];

  if (done.isEmpty) {
    words.add(
      left.isEmpty
          ? 'Bonsoir ! Journée calme côté tâches.'
          : 'Bonsoir ! Rien de coché aujourd\'hui, ça arrive.',
    );
  } else {
    final n = done.length;
    words.add(
      'Bonsoir ! ${n == 1 ? 'Une tâche bouclée' : '$n tâches bouclées'} aujourd\'hui : '
      '${_quoted([for (final c in done) c.title])}.',
    );
  }

  if (left.isNotEmpty) {
    final oneOff = left.where((t) => !t.repeat.repeats).length;
    words.add(
      'Il reste ${_quoted([for (final t in left) t.title])}'
      '${oneOff > 0 ? ' : on glisse à demain ?' : '.'}',
    );
  }

  // Projects that moved today.
  final moved = <String>{for (final c in done) ?c.projectId};
  for (final id in moved) {
    final p = store.projects[id];
    if (p == null || p.deleted) continue;
    final progress = store.progress(id);
    final next = progress.next;
    words.add(
      next == null
          ? '« ${p.title} » : toutes les étapes sont faites, bravo !'
          : '« ${p.title} » avance : ${progress.percent} %. Ensuite : ${next.title}.',
    );
  }

  final tomorrow = addDays(now, 1);
  final tomorrowTasks = [
    for (final t in store.upcoming(now))
      if (dateOnly(t.day!) == tomorrow) t,
  ];
  if (tomorrowTasks.isNotEmpty) {
    final first = tomorrowTasks.firstWhere(
      (t) => t.minutes != null,
      orElse: () => tomorrowTasks.first,
    );
    final n = tomorrowTasks.length;
    final at = first.minutes == null ? '' : ', dès ${_hhmm(first.minutes!)} (${first.title})';
    words.add('Demain : ${n == 1 ? 'une tâche' : '$n tâches'}$at.');
  }
  return words.join(' ');
}
