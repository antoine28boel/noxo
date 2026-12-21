// Noxo's own tasks and projects: the daily to-dos and the projects followed
// over time. Stored on the device (works offline, no Home Assistant needed).
//
// Pure Dart. Every task and project carries an id, an `updatedAt` and a
// `deleted` mark (tombstone) so that two copies (PC, phone) can later be
// merged with [LifeStore.merge].

import 'dart:math' as math;

/// Date only (local midnight).
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// [d] + [days] calendar days (safe across daylight saving changes).
DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

enum RepeatKind { none, daily, weekdays, weekly, monthly }

/// How a task comes back once done.
class Recurrence {
  const Recurrence._(this.kind, {this.days = const [], this.monthDay = 0});

  const Recurrence.none() : this._(RepeatKind.none);
  const Recurrence.daily() : this._(RepeatKind.daily);

  /// Monday to Friday.
  const Recurrence.weekdays() : this._(RepeatKind.weekdays);

  /// On the given days of the week (1 = Monday … 7 = Sunday).
  Recurrence.weekly(Iterable<int> days)
    : this._(RepeatKind.weekly, days: (days.toSet().toList()..sort()));

  /// On day [day] of every month (the last day for short months).
  const Recurrence.monthly(int day) : this._(RepeatKind.monthly, monthDay: day);

  final RepeatKind kind;
  final List<int> days;
  final int monthDay;

  bool get repeats => kind != RepeatKind.none;

  /// Whether the task happens on [day].
  bool matches(DateTime day) {
    switch (kind) {
      case RepeatKind.none:
        return false;
      case RepeatKind.daily:
        return true;
      case RepeatKind.weekdays:
        return day.weekday <= 5;
      case RepeatKind.weekly:
        return days.contains(day.weekday);
      case RepeatKind.monthly:
        final last = _daysInMonth(day.year, day.month);
        return day.day == math.min(monthDay, last);
    }
  }

  /// First day on or after [from] when the task happens.
  DateTime firstFrom(DateTime from) {
    var d = dateOnly(from);
    if (!repeats) return d;
    for (var i = 0; i < 400; i++) {
      if (matches(d)) return d;
      d = addDays(d, 1);
    }
    return dateOnly(from);
  }

  /// First day strictly after [day].
  DateTime nextAfter(DateTime day) => firstFrom(addDays(day, 1));

  static const _dayNames = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];

  /// "chaque jour", "chaque lundi et jeudi", "le 5 de chaque mois"…
  String get label {
    switch (kind) {
      case RepeatKind.none:
        return '';
      case RepeatKind.daily:
        return 'chaque jour';
      case RepeatKind.weekdays:
        return 'en semaine';
      case RepeatKind.weekly:
        final names = [for (final d in days) _dayNames[d - 1]];
        if (names.length == 1) return 'chaque ${names.first}';
        return 'chaque ${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';
      case RepeatKind.monthly:
        return 'le ${monthDay == 1 ? '1er' : monthDay} de chaque mois';
    }
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    if (days.isNotEmpty) 'days': days,
    if (monthDay != 0) 'monthDay': monthDay,
  };

  static Recurrence fromJson(Object? json) {
    if (json is! Map) return const Recurrence.none();
    final kind = RepeatKind.values.where((k) => k.name == json['kind']).firstOrNull;
    switch (kind) {
      case RepeatKind.daily:
        return const Recurrence.daily();
      case RepeatKind.weekdays:
        return const Recurrence.weekdays();
      case RepeatKind.weekly:
        final days = json['days'];
        final list = [
          if (days is List)
            for (final d in days)
              if (d is int && d >= 1 && d <= 7) d,
        ];
        return list.isEmpty ? const Recurrence.none() : Recurrence.weekly(list);
      case RepeatKind.monthly:
        final day = json['monthDay'];
        return day is int && day >= 1 && day <= 31
            ? Recurrence.monthly(day)
            : const Recurrence.none();
      case RepeatKind.none:
      case null:
        return const Recurrence.none();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Recurrence &&
      other.kind == kind &&
      other.monthDay == monthDay &&
      other.days.length == days.length &&
      [for (var i = 0; i < days.length; i++) other.days[i] == days[i]].every((b) => b);

  @override
  int get hashCode => Object.hash(kind, monthDay, Object.hashAll(days));

  @override
  String toString() => label.isEmpty ? 'jamais' : label;
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
String? _iso(DateTime? d) => d?.toUtc().toIso8601String();
String _dayIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
DateTime? _parseDay(Object? v) {
  if (v is! String) return null;
  final d = DateTime.tryParse(v);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// What an item is: something to do, or a note kept with a project.
enum TaskKind { task, idea, question, resource }

/// "idée", "question"… as typed before « : ».
const kKindWords = {
  TaskKind.task: 'tâche',
  TaskKind.idea: 'idée',
  TaskKind.question: 'question',
  TaskKind.resource: 'ressource',
};

/// Ideas and questions left untouched this long come back « À revoir ».
const kReviewAfter = Duration(days: 14);

/// A to-do: a one-off or recurring task, or a step of a project; or a note
/// (idea, question, resource) kept with a project or in the inbox.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.day,
    this.minutes,
    this.repeat = const Recurrence.none(),
    this.projectId,
    this.order = 0,
    this.doneAt,
    this.deleted = false,
    this.seenFor,
    this.snoozeUntil,
    this.kind = TaskKind.task,
  });

  final String id;
  final String title;

  /// A task to do, or a note (idea, question, resource).
  final TaskKind kind;

  bool get isNote => kind != TaskKind.task;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Day it is due (for a recurring task: its next occurrence). Null: "un jour".
  final DateTime? day;

  /// Time of day, in minutes after midnight. Only with [day].
  final int? minutes;
  final Recurrence repeat;

  /// Project it is a step of.
  final String? projectId;

  /// Position among the steps of its project.
  final int order;

  /// When it was done (one-off tasks only; a recurring task moves on).
  final DateTime? doneAt;
  final bool deleted;

  /// [occurrenceKey] of the reminder the user already answered.
  final String? seenFor;

  /// "Plus tard": no reminder before this time.
  final DateTime? snoozeUntil;

  bool get done => doneAt != null;

  /// Exact due time, when it has one.
  DateTime? get dueAt {
    final d = day;
    final m = minutes;
    if (d == null || m == null) return null;
    return DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
  }

  /// Identifies the current occurrence (a recurring task has one per day).
  String get occurrenceKey => '${day == null ? '-' : _dayIso(day!)}@${minutes ?? '-'}';

  Task copyWith({
    String? title,
    DateTime? updatedAt,
    DateTime? Function()? day,
    int? Function()? minutes,
    Recurrence? repeat,
    String? Function()? projectId,
    int? order,
    DateTime? Function()? doneAt,
    bool? deleted,
    String? Function()? seenFor,
    DateTime? Function()? snoozeUntil,
    TaskKind? kind,
  }) => Task(
    id: id,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    day: day != null ? day() : this.day,
    minutes: minutes != null ? minutes() : this.minutes,
    repeat: repeat ?? this.repeat,
    projectId: projectId != null ? projectId() : this.projectId,
    order: order ?? this.order,
    doneAt: doneAt != null ? doneAt() : this.doneAt,
    deleted: deleted ?? this.deleted,
    seenFor: seenFor != null ? seenFor() : this.seenFor,
    snoozeUntil: snoozeUntil != null ? snoozeUntil() : this.snoozeUntil,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'createdAt': _iso(createdAt),
    'updatedAt': _iso(updatedAt),
    if (day != null) 'day': _dayIso(day!),
    if (minutes != null) 'minutes': minutes,
    if (repeat.repeats) 'repeat': repeat.toJson(),
    if (projectId != null) 'projectId': projectId,
    if (order != 0) 'order': order,
    if (doneAt != null) 'doneAt': _iso(doneAt),
    if (deleted) 'deleted': true,
    if (seenFor != null) 'seenFor': seenFor,
    if (snoozeUntil != null) 'snoozeUntil': _iso(snoozeUntil),
    if (kind != TaskKind.task) 'kind': kind.name,
  };

  static Task? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final created = _date(json['createdAt']);
    final updated = _date(json['updatedAt']);
    if (id is! String || title is! String || created == null || updated == null) return null;
    final minutes = json['minutes'];
    final projectId = json['projectId'];
    final order = json['order'];
    final seenFor = json['seenFor'];
    final day = _parseDay(json['day']);
    return Task(
      id: id,
      title: title,
      createdAt: created,
      updatedAt: updated,
      day: day,
      minutes: day != null && minutes is int && minutes >= 0 && minutes < 1440 ? minutes : null,
      repeat: day == null ? const Recurrence.none() : Recurrence.fromJson(json['repeat']),
      projectId: projectId is String ? projectId : null,
      order: order is int ? order : 0,
      doneAt: _date(json['doneAt']),
      deleted: json['deleted'] == true,
      seenFor: seenFor is String ? seenFor : null,
      snoozeUntil: _date(json['snoozeUntil']),
      kind: TaskKind.values.where((k) => k.name == json['kind']).firstOrNull ?? TaskKind.task,
    );
  }
}

/// Where a project stands (finished: [Project.finishedAt]).
enum ProjectStatus { active, upcoming, paused }

const kStatusLabels = {
  ProjectStatus.active: 'en cours',
  ProjectStatus.upcoming: 'à venir',
  ProjectStatus.paused: 'en pause',
};

/// A project followed over time: its steps are [Task]s with its id.
class Project {
  const Project({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.deadline,
    this.finishedAt,
    this.deleted = false,
    this.status = ProjectStatus.active,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deadline;

  /// En cours, à venir or en pause (Noxo only nags about the first).
  final ProjectStatus status;

  /// Marked as finished (kept for the record, out of the active list).
  final DateTime? finishedAt;
  final bool deleted;

  bool get finished => finishedAt != null;

  Project copyWith({
    String? title,
    DateTime? updatedAt,
    DateTime? Function()? deadline,
    DateTime? Function()? finishedAt,
    bool? deleted,
    ProjectStatus? status,
  }) => Project(
    id: id,
    status: status ?? this.status,
    title: title ?? this.title,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deadline: deadline != null ? deadline() : this.deadline,
    finishedAt: finishedAt != null ? finishedAt() : this.finishedAt,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'createdAt': _iso(createdAt),
    'updatedAt': _iso(updatedAt),
    if (deadline != null) 'deadline': _dayIso(deadline!),
    if (finishedAt != null) 'finishedAt': _iso(finishedAt),
    if (deleted) 'deleted': true,
    if (status != ProjectStatus.active) 'status': status.name,
  };

  static Project? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final created = _date(json['createdAt']);
    final updated = _date(json['updatedAt']);
    if (id is! String || title is! String || created == null || updated == null) return null;
    return Project(
      id: id,
      title: title,
      createdAt: created,
      updatedAt: updated,
      deadline: _parseDay(json['deadline']),
      finishedAt: _date(json['finishedAt']),
      deleted: json['deleted'] == true,
      status:
          ProjectStatus.values.where((k) => k.name == json['status']).firstOrNull ??
          ProjectStatus.active,
    );
  }
}

/// Something done, for the evening review and the projects' progress.
class Completion {
  const Completion({required this.taskId, required this.title, required this.at, this.projectId});

  final String taskId;
  final String title;
  final DateTime at;
  final String? projectId;

  Map<String, Object?> toJson() => {
    'taskId': taskId,
    'title': title,
    'at': _iso(at),
    if (projectId != null) 'projectId': projectId,
  };

  static Completion? fromJson(Object? json) {
    if (json is! Map) return null;
    final taskId = json['taskId'];
    final title = json['title'];
    final at = _date(json['at']);
    final projectId = json['projectId'];
    if (taskId is! String || title is! String || at == null) return null;
    return Completion(
      taskId: taskId,
      title: title,
      at: at,
      projectId: projectId is String ? projectId : null,
    );
  }
}

/// How far a project has come.
class ProjectProgress {
  const ProjectProgress({required this.done, required this.total, this.next});

  final int done;
  final int total;

  /// The first step still to do.
  final Task? next;

  /// 0..1 (0 without steps).
  double get ratio => total == 0 ? 0 : done / total;
  int get percent => (ratio * 100).round();
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// All of Noxo's tasks and projects.
class LifeStore {
  LifeStore({Map<String, Task>? tasks, Map<String, Project>? projects, List<Completion>? log})
    : tasks = tasks ?? {},
      projects = projects ?? {},
      log = log ?? [];

  final Map<String, Task> tasks;
  final Map<String, Project> projects;
  final List<Completion> log;

  static final _rng = math.Random();

  /// A new id, unique across devices for all practical purposes.
  static String newId(DateTime now) =>
      '${now.microsecondsSinceEpoch.toRadixString(36)}-'
      '${_rng.nextInt(1 << 32).toRadixString(36)}';

  // ------------------------------------------------------------- queries

  Iterable<Task> get _live => tasks.values.where((t) => !t.deleted);

  /// Tasks to do, due before today.
  List<Task> overdue(DateTime now) {
    final today = dateOnly(now);
    return _sorted(_live.where((t) => !t.done && t.day != null && t.day!.isBefore(today)));
  }

  /// Tasks to do today.
  List<Task> dueToday(DateTime now) =>
      _sorted(_live.where((t) => !t.done && t.day != null && _sameDay(t.day!, now)));

  /// Tasks due after today.
  List<Task> upcoming(DateTime now) {
    final today = dateOnly(now);
    return _sorted(_live.where((t) => !t.done && t.day != null && t.day!.isAfter(today)));
  }

  /// Tasks without a date, outside projects.
  List<Task> someday() =>
      _sorted(_live.where((t) => !t.done && t.day == null && t.projectId == null && !t.isNote));

  /// Notes (ideas, questions, resources) outside projects: the inbox.
  List<Task> inbox() =>
      _sorted(_live.where((t) => !t.done && t.day == null && t.projectId == null && t.isNote));

  /// Ideas and questions without a date, untouched for [kReviewAfter]: worth
  /// a second look (keep or drop).
  List<Task> toReview(DateTime now) => _sorted(
    _live.where(
      (t) =>
          !t.done &&
          t.day == null &&
          (t.kind == TaskKind.idea || t.kind == TaskKind.question) &&
          now.difference(t.updatedAt) >= kReviewAfter,
    ),
  );

  /// What was done on the day of [now], in order.
  List<Completion> doneOn(DateTime now) => [
    for (final c in log)
      if (_sameDay(c.at, now)) c,
  ]..sort((a, b) => a.at.compareTo(b.at));

  /// Projects not finished: en cours, then à venir, then en pause; the
  /// closest deadline first.
  List<Project> activeProjects() {
    final list = projects.values.where((p) => !p.deleted && !p.finished).toList();
    list.sort((a, b) {
      if (a.status != b.status) return a.status.index.compareTo(b.status.index);
      final da = a.deadline, db = b.deadline;
      if (da != null && db != null && da != db) return da.compareTo(db);
      if ((da == null) != (db == null)) return da == null ? 1 : -1;
      return a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  List<Project> finishedProjects() =>
      projects.values.where((p) => !p.deleted && p.finished).toList()
        ..sort((a, b) => b.finishedAt!.compareTo(a.finishedAt!));

  /// Steps of a project, in their order.
  List<Task> steps(String projectId) {
    final list = _live.where((t) => t.projectId == projectId).toList();
    list.sort((a, b) {
      final byOrder = a.order.compareTo(b.order);
      return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  ProjectProgress progress(String projectId) {
    final list = steps(projectId).where((t) => !t.repeat.repeats && !t.isNote).toList();
    final done = list.where((t) => t.done).length;
    return ProjectProgress(
      done: done,
      total: list.length,
      next: list.where((t) => !t.done).firstOrNull,
    );
  }

  /// Last time something happened in the project (a step done, or creation).
  DateTime lastActivity(String projectId) {
    var last = projects[projectId]?.createdAt ?? DateTime(2000);
    for (final c in log) {
      if (c.projectId == projectId && c.at.isAfter(last)) last = c.at;
    }
    return last;
  }

  /// Timed tasks of today whose time has come and that the user has not
  /// answered yet: Noxo comes to remind them.
  List<Task> reminders(DateTime now) => [
    for (final t in dueToday(now))
      if (t.dueAt != null &&
          !t.dueAt!.isAfter(now) &&
          t.seenFor != t.occurrenceKey &&
          (t.snoozeUntil == null || !t.snoozeUntil!.isAfter(now)))
        t,
  ];

  /// Project, if any, whose name matches [name] (case and accents ignored,
  /// beginning of the name is enough).
  Project? findProject(String name) {
    final wanted = foldText(name).replaceAll(RegExp(r'[-_]'), ' ').trim();
    if (wanted.isEmpty) return null;
    final active = activeProjects();
    for (final p in active) {
      if (foldText(p.title) == wanted) return p;
    }
    for (final p in active) {
      if (foldText(p.title).startsWith(wanted)) return p;
    }
    for (final p in active) {
      if (foldText(p.title).replaceAll(' ', '').startsWith(wanted.replaceAll(' ', ''))) return p;
    }
    return null;
  }

  /// Timed first, by time; then untimed, by creation.
  static List<Task> _sorted(Iterable<Task> list) => list.toList()
    ..sort((a, b) {
      final da = a.day, db = b.day;
      if (da != null && db != null && da != db) return da.compareTo(db);
      final ma = a.minutes, mb = b.minutes;
      if (ma != null && mb != null && ma != mb) return ma.compareTo(mb);
      if ((ma == null) != (mb == null)) return ma == null ? 1 : -1;
      return a.createdAt.compareTo(b.createdAt);
    });

  // ----------------------------------------------------------- changes

  Task addTask(
    String title,
    DateTime now, {
    DateTime? day,
    int? minutes,
    Recurrence repeat = const Recurrence.none(),
    String? projectId,
    TaskKind kind = TaskKind.task,
  }) {
    var order = 0;
    if (projectId != null) {
      for (final s in steps(projectId)) {
        order = math.max(order, s.order + 1);
      }
    }
    final task = Task(
      id: newId(now),
      title: title.trim(),
      createdAt: now,
      updatedAt: now,
      day: day == null ? null : dateOnly(day),
      minutes: day == null ? null : minutes,
      repeat: day == null ? const Recurrence.none() : repeat,
      projectId: projectId,
      order: order,
      kind: kind,
    );
    tasks[task.id] = task;
    return task;
  }

  /// Checks a task. A recurring one moves on to its next occurrence.
  void complete(String id, DateTime now) {
    final t = tasks[id];
    if (t == null || t.deleted || t.done) return;
    log.add(Completion(taskId: t.id, title: t.title, at: now, projectId: t.projectId));
    if (t.repeat.repeats && t.day != null) {
      final from = t.day!.isAfter(dateOnly(now)) ? t.day! : dateOnly(now);
      tasks[id] = t.copyWith(
        updatedAt: now,
        day: () => t.repeat.nextAfter(from),
        seenFor: () => null,
        snoozeUntil: () => null,
      );
    } else {
      tasks[id] = t.copyWith(updatedAt: now, doneAt: () => now, snoozeUntil: () => null);
    }
  }

  /// Unchecks a one-off task done by mistake.
  void uncomplete(String id, DateTime now) {
    final t = tasks[id];
    if (t == null || !t.done) return;
    tasks[id] = t.copyWith(updatedAt: now, doneAt: () => null);
    final i = log.lastIndexWhere((c) => c.taskId == id);
    if (i >= 0) log.removeAt(i);
  }

  /// "Plus tard": Noxo comes back in [delay].
  void snooze(String id, DateTime now, Duration delay) {
    final t = tasks[id];
    if (t == null) return;
    tasks[id] = t.copyWith(updatedAt: now, snoozeUntil: () => now.add(delay));
  }

  /// "Vu": no more reminder for this occurrence; the task stays to do.
  void dismissReminder(String id, DateTime now) {
    final t = tasks[id];
    if (t == null) return;
    tasks[id] = t.copyWith(updatedAt: now, seenFor: () => t.occurrenceKey);
  }

  /// Moves a task to [day] (keeps its time).
  void reschedule(String id, DateTime now, DateTime? day) {
    final t = tasks[id];
    if (t == null) return;
    tasks[id] = t.copyWith(
      updatedAt: now,
      day: () => day == null ? null : dateOnly(day),
      minutes: day == null ? () => null : null,
      repeat: day == null ? const Recurrence.none() : null,
      seenFor: () => null,
      snoozeUntil: () => null,
    );
  }

  void rename(String id, DateTime now, String title) {
    final t = tasks[id];
    if (t == null || title.trim().isEmpty) return;
    tasks[id] = t.copyWith(updatedAt: now, title: title.trim());
  }

  /// « Garder » a note to review: it leaves « À revoir » for a while.
  void keep(String id, DateTime now) {
    final t = tasks[id];
    if (t == null) return;
    tasks[id] = t.copyWith(updatedAt: now);
  }

  void deleteTask(String id, DateTime now) {
    final t = tasks[id];
    if (t == null) return;
    tasks[id] = t.copyWith(updatedAt: now, deleted: true);
  }

  /// Everything left from today and before (one-off tasks) goes to tomorrow.
  /// Returns how many tasks moved.
  int slipToTomorrow(DateTime now) {
    final tomorrow = addDays(now, 1);
    var n = 0;
    for (final t in [...overdue(now), ...dueToday(now)]) {
      if (t.repeat.repeats) continue;
      reschedule(t.id, now, tomorrow);
      n++;
    }
    return n;
  }

  /// A missed occurrence of a recurring task is not a debt: it moves on to
  /// today (or its next day). Returns whether anything changed.
  bool rollOver(DateTime now) {
    final today = dateOnly(now);
    var changed = false;
    for (final t in _live.toList()) {
      final day = t.day;
      if (!t.repeat.repeats || day == null || !day.isBefore(today)) continue;
      tasks[t.id] = t.copyWith(
        updatedAt: now,
        day: () => t.repeat.firstFrom(today),
        seenFor: () => null,
        snoozeUntil: () => null,
      );
      changed = true;
    }
    // Keeps two months of history.
    final before = log.length;
    log.removeWhere((c) => now.difference(c.at) > const Duration(days: 62));
    return changed || log.length != before;
  }

  Project addProject(String title, DateTime now, {DateTime? deadline}) {
    final p = Project(
      id: newId(now),
      title: title.trim(),
      createdAt: now,
      updatedAt: now,
      deadline: deadline == null ? null : dateOnly(deadline),
    );
    projects[p.id] = p;
    return p;
  }

  void renameProject(String projectId, DateTime now, String title) {
    final p = projects[projectId];
    if (p == null || title.trim().isEmpty) return;
    projects[projectId] = p.copyWith(updatedAt: now, title: title.trim());
  }

  void setDeadline(String projectId, DateTime now, DateTime? deadline) {
    final p = projects[projectId];
    if (p == null) return;
    projects[projectId] = p.copyWith(
      updatedAt: now,
      deadline: () => deadline == null ? null : dateOnly(deadline),
    );
  }

  void setStatus(String projectId, DateTime now, ProjectStatus status) {
    final p = projects[projectId];
    if (p == null) return;
    projects[projectId] = p.copyWith(updatedAt: now, status: status);
  }

  void finishProject(String projectId, DateTime now, {bool finished = true}) {
    final p = projects[projectId];
    if (p == null) return;
    projects[projectId] = p.copyWith(updatedAt: now, finishedAt: () => finished ? now : null);
  }

  /// Deletes a project and its steps.
  void deleteProject(String projectId, DateTime now) {
    final p = projects[projectId];
    if (p == null) return;
    projects[projectId] = p.copyWith(updatedAt: now, deleted: true);
    for (final s in steps(projectId)) {
      deleteTask(s.id, now);
    }
  }

  /// Moves a step up (-1) or down (+1) among its project's steps.
  void moveStep(String id, DateTime now, int direction) {
    final t = tasks[id];
    final pid = t?.projectId;
    if (t == null || pid == null) return;
    final list = steps(pid);
    final i = list.indexWhere((s) => s.id == id);
    final j = i + direction;
    if (i < 0 || j < 0 || j >= list.length) return;
    final other = list[j];
    list[j] = t;
    list[i] = other;
    for (var k = 0; k < list.length; k++) {
      if (list[k].order != k) tasks[list[k].id] = list[k].copyWith(updatedAt: now, order: k);
    }
  }

  // ------------------------------------------------------ storage, sync

  Map<String, Object?> toJson() => {
    'version': 1,
    'tasks': [for (final t in tasks.values) t.toJson()],
    'projects': [for (final p in projects.values) p.toJson()],
    'log': [for (final c in log) c.toJson()],
  };

  static LifeStore fromJson(Object? json) {
    final store = LifeStore();
    if (json is! Map) return store;
    final tasks = json['tasks'];
    final projects = json['projects'];
    final log = json['log'];
    if (tasks is List) {
      for (final j in tasks) {
        final t = Task.fromJson(j);
        if (t != null) store.tasks[t.id] = t;
      }
    }
    if (projects is List) {
      for (final j in projects) {
        final p = Project.fromJson(j);
        if (p != null) store.projects[p.id] = p;
      }
    }
    if (log is List) {
      for (final j in log) {
        final c = Completion.fromJson(j);
        if (c != null) store.log.add(c);
      }
    }
    return store;
  }

  /// Brings in another copy (from another device): for each task and
  /// project the most recent change wins; histories are joined.
  void merge(LifeStore other) {
    for (final t in other.tasks.values) {
      final mine = tasks[t.id];
      if (mine == null || t.updatedAt.isAfter(mine.updatedAt)) tasks[t.id] = t;
    }
    for (final p in other.projects.values) {
      final mine = projects[p.id];
      if (mine == null || p.updatedAt.isAfter(mine.updatedAt)) projects[p.id] = p;
    }
    final seen = {for (final c in log) '${c.taskId}@${c.at.microsecondsSinceEpoch}'};
    for (final c in other.log) {
      if (seen.add('${c.taskId}@${c.at.microsecondsSinceEpoch}')) log.add(c);
    }
    log.sort((a, b) => a.at.compareTo(b.at));
  }
}

const _fold = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', //
  'ç': 'c',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i',
  'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o', 'œ': 'o',
  'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u',
  'ÿ': 'y', 'ñ': 'n', 'æ': 'a',
  '’': "'", '‘': "'", 'ʼ': "'",
};

/// Lower case without accents, one character for one character (so that
/// positions found in the folded text are valid in the original).
String foldText(String s) {
  final out = StringBuffer();
  for (final unit in s.split('')) {
    final lower = unit.toLowerCase();
    final one = lower.length == 1 ? lower : unit;
    out.write(_fold[one] ?? one);
  }
  return out.toString();
}
