// Projects and the ideas noted for them.
//
// Pure Dart: the data, quick capture ("#noxo idée : … @lundi"), reminders,
// ideas to look at again, and the merge used later to sync with a Noxo
// server. Every record has an id and an `updatedAt`; deleting only marks it,
// so that two copies can always be merged (the latest change wins).

import 'dart:math';

enum ProjectStatus { active, upcoming, paused, done }

enum NoteKind { idea, task, question, resource }

const projectStatusLabels = {
  ProjectStatus.active: 'En cours',
  ProjectStatus.upcoming: 'À venir',
  ProjectStatus.paused: 'En pause',
  ProjectStatus.done: 'Terminés',
};

const noteKindLabels = {
  NoteKind.idea: 'Idées',
  NoteKind.task: 'Tâches',
  NoteKind.question: 'Questions',
  NoteKind.resource: 'Ressources',
};

/// An idea or question not touched for this long comes back by itself.
const kStaleAfter = Duration(days: 14);

/// Hour of a reminder given without one ("@lundi").
const kDefaultReminderHour = 9;

final _random = Random.secure();

/// 16 random hex digits: unique across devices.
String newId() =>
    List.generate(8, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

class Project {
  const Project({
    required this.id,
    required this.name,
    this.status = ProjectStatus.active,
    this.due,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
  });

  final String id;
  final String name;
  final ProjectStatus status;

  /// Deadline, if any.
  final DateTime? due;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;

  Project copyWith({
    String? name,
    ProjectStatus? status,
    DateTime? Function()? due,
    bool? deleted,
    required DateTime updatedAt,
  }) =>
      Project(
        id: id,
        name: name ?? this.name,
        status: status ?? this.status,
        due: due != null ? due() : this.due,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'status': status.name,
        'due': _iso(due),
        'createdAt': _iso(createdAt),
        'updatedAt': _iso(updatedAt),
        'deleted': deleted,
      };

  static Project? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final created = _date(json['createdAt']);
    final updated = _date(json['updatedAt']);
    if (id is! String || name is! String || created == null || updated == null) return null;
    return Project(
      id: id,
      name: name,
      status: _enum(ProjectStatus.values, json['status'], ProjectStatus.active),
      due: _date(json['due']),
      createdAt: created,
      updatedAt: updated,
      deleted: json['deleted'] == true,
    );
  }
}

class Note {
  const Note({
    required this.id,
    this.projectId,
    required this.text,
    this.kind = NoteKind.idea,
    this.remindAt,
    this.reminded = false,
    this.done = false,
    required this.createdAt,
    required this.updatedAt,
    this.reviewedAt,
    this.deleted = false,
  });

  final String id;

  /// Null: in the inbox, not yet filed.
  final String? projectId;
  final String text;
  final NoteKind kind;
  final DateTime? remindAt;

  /// Whether Noxo already brought this reminder.
  final bool reminded;
  final bool done;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Last time it was looked at again ("Vu").
  final DateTime? reviewedAt;
  final bool deleted;

  Note copyWith({
    String? Function()? projectId,
    String? text,
    NoteKind? kind,
    DateTime? Function()? remindAt,
    bool? reminded,
    bool? done,
    DateTime? reviewedAt,
    bool? deleted,
    required DateTime updatedAt,
  }) =>
      Note(
        id: id,
        projectId: projectId != null ? projectId() : this.projectId,
        text: text ?? this.text,
        kind: kind ?? this.kind,
        remindAt: remindAt != null ? remindAt() : this.remindAt,
        reminded: reminded ?? this.reminded,
        done: done ?? this.done,
        createdAt: createdAt,
        updatedAt: updatedAt,
        reviewedAt: reviewedAt ?? this.reviewedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'projectId': projectId,
        'text': text,
        'kind': kind.name,
        'remindAt': _iso(remindAt),
        'reminded': reminded,
        'done': done,
        'createdAt': _iso(createdAt),
        'updatedAt': _iso(updatedAt),
        'reviewedAt': _iso(reviewedAt),
        'deleted': deleted,
      };

  static Note? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final text = json['text'];
    final created = _date(json['createdAt']);
    final updated = _date(json['updatedAt']);
    if (id is! String || text is! String || created == null || updated == null) return null;
    final projectId = json['projectId'];
    return Note(
      id: id,
      projectId: projectId is String ? projectId : null,
      text: text,
      kind: _enum(NoteKind.values, json['kind'], NoteKind.idea),
      remindAt: _date(json['remindAt']),
      reminded: json['reminded'] == true,
      done: json['done'] == true,
      createdAt: created,
      updatedAt: updated,
      reviewedAt: _date(json['reviewedAt']),
      deleted: json['deleted'] == true,
    );
  }
}

/// What a quick capture line says.
class Capture {
  const Capture({this.project, this.kind = NoteKind.idea, this.text = '', this.remindAt});

  /// Project name after `#`, if any.
  final String? project;
  final NoteKind kind;
  final String text;
  final DateTime? remindAt;
}

const _kindWords = {
  'idée': NoteKind.idea,
  'idee': NoteKind.idea,
  'tâche': NoteKind.task,
  'tache': NoteKind.task,
  'todo': NoteKind.task,
  'question': NoteKind.question,
  'ressource': NoteKind.resource,
  'lien': NoteKind.resource,
};

const _weekdays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

final _projectTag = RegExp(r'(?:^|\s)#([^\s#@]+)');
final _when = RegExp(r'(?:^|\s)@(\S+)(?:\s+(\d{1,2})(?:h|:)(\d{2})?)?', caseSensitive: false);
final _kindPrefix = RegExp(r'^([a-zâéèêà]+)\s*:\s*', caseSensitive: false);
final _timeOnly = RegExp(r'^(\d{1,2})(?:h|:)(\d{2})?$');
final _dayMonth = RegExp(r'^(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?$');
final _inDays = RegExp(r'^\+(\d+)([jsm])$');

/// Reads a quick capture line:
/// `#projet [idée|tâche|question|ressource :] texte [@quand [heure]]`.
///
/// `@quand`: aujourd'hui, demain, après-demain, a weekday (the next one),
/// 25/12, 25/12/2027, +3j, +2s, +1m, or only a time (14h, 14:30).
/// Underscores in a project name stand for spaces (`#maison_neuve`).
Capture parseCapture(String input, DateTime now) {
  var text = input.trim();

  String? project;
  final tag = _projectTag.firstMatch(text);
  if (tag != null) {
    project = tag.group(1)!.replaceAll('_', ' ').trim();
    text = text.replaceRange(tag.start, tag.end, ' ');
  }

  DateTime? remindAt;
  final when = _when.firstMatch(text);
  if (when != null) {
    final parsed = parseWhen(when.group(1)!, when.group(2), when.group(3), now);
    if (parsed != null) {
      remindAt = parsed;
      text = text.replaceRange(when.start, when.end, ' ');
    }
  }

  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  var kind = NoteKind.idea;
  final prefix = _kindPrefix.firstMatch(text);
  if (prefix != null) {
    final k = _kindWords[prefix.group(1)!.toLowerCase()];
    if (k != null) {
      kind = k;
      text = text.substring(prefix.end).trim();
    }
  }
  return Capture(project: project, kind: kind, text: text, remindAt: remindAt);
}

/// The moment named by `@word [hour[minute]]`, or null if [word] is not one.
DateTime? parseWhen(String word, String? hour, String? minute, DateTime now) {
  final w = word.toLowerCase().replaceAll('’', "'");
  final today = DateTime(now.year, now.month, now.day);

  final timeOnly = _timeOnly.firstMatch(w);
  if (timeOnly != null && hour == null) {
    final h = int.parse(timeOnly.group(1)!);
    final m = int.tryParse(timeOnly.group(2) ?? '') ?? 0;
    if (h > 23 || m > 59) return null;
    final at = today.add(Duration(hours: h, minutes: m));
    return at.isAfter(now) ? at : at.add(const Duration(days: 1));
  }

  DateTime? day;
  if (w == "aujourd'hui" || w == 'aujourdhui' || w == 'auj') {
    day = today;
  } else if (w == 'demain') {
    day = today.add(const Duration(days: 1));
  } else if (w == 'après-demain' || w == 'apres-demain') {
    day = today.add(const Duration(days: 2));
  } else if (_weekdays.contains(w)) {
    var ahead = (_weekdays.indexOf(w) + 1 - now.weekday) % 7;
    if (ahead == 0) ahead = 7;
    day = today.add(Duration(days: ahead));
  } else if (_inDays.firstMatch(w) case final m?) {
    final n = int.parse(m.group(1)!);
    day = switch (m.group(2)) {
      'j' => today.add(Duration(days: n)),
      's' => today.add(Duration(days: 7 * n)),
      _ => DateTime(today.year, today.month + n, today.day),
    };
  } else if (_dayMonth.firstMatch(w) case final m?) {
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    if (d < 1 || d > 31 || mo < 1 || mo > 12) return null;
    var y = int.tryParse(m.group(3) ?? '');
    if (y != null && y < 100) y += 2000;
    day = DateTime(y ?? now.year, mo, d);
    if (y == null && day.isBefore(today)) day = DateTime(now.year + 1, mo, d);
  }
  if (day == null) return null;

  final h = hour == null ? kDefaultReminderHour : int.parse(hour);
  final m = int.tryParse(minute ?? '') ?? 0;
  if (h > 23 || m > 59) return null;
  final at = day.add(Duration(hours: h, minutes: m));
  // "@aujourd'hui" after 9 am: right away.
  return at.isBefore(now) ? now : at;
}

/// Lowercase, without accents: to find a project by name.
String nameKey(String name) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final out = StringBuffer();
  for (final c in name.toLowerCase().trim().split('')) {
    final i = from.indexOf(c);
    out.write(i >= 0 ? to[i] : c);
  }
  return out.toString().replaceAll(RegExp(r'[\s_-]+'), ' ');
}

/// What [ProjectBook.capture] did.
class CaptureResult {
  const CaptureResult({this.note, this.project, this.newProject = false});

  final Note? note;
  final Project? project;
  final bool newProject;
}

/// All projects and notes, kept locally and merged with other copies.
class ProjectBook {
  ProjectBook({Map<String, Project>? projects, Map<String, Note>? notes})
      : projects = projects ?? {},
        notes = notes ?? {};

  final Map<String, Project> projects;
  final Map<String, Note> notes;

  Iterable<Project> get liveProjects => projects.values.where((p) => !p.deleted);
  Iterable<Note> get liveNotes => notes.values.where((n) => !n.deleted);

  Project? projectNamed(String name) {
    final key = nameKey(name);
    for (final p in liveProjects) {
      if (nameKey(p.name) == key) return p;
    }
    return null;
  }

  Project addProject(String name, DateTime now,
      {ProjectStatus status = ProjectStatus.active}) {
    final p = Project(
        id: newId(), name: name.trim(), status: status, createdAt: now, updatedAt: now);
    projects[p.id] = p;
    return p;
  }

  void putProject(Project p) => projects[p.id] = p;
  void putNote(Note n) => notes[n.id] = n;

  /// Deletes a project and its notes (kept as marks for the sync).
  void deleteProject(String id, DateTime now) {
    final p = projects[id];
    if (p == null) return;
    projects[id] = p.copyWith(deleted: true, updatedAt: now);
    for (final n in liveNotes.where((n) => n.projectId == id).toList()) {
      notes[n.id] = n.copyWith(deleted: true, updatedAt: now);
    }
  }

  /// Files a quick capture line; creates the project if it is new. A line
  /// with only `#projet` just creates the project.
  CaptureResult capture(String input, DateTime now) {
    final c = parseCapture(input, now);
    Project? project;
    var created = false;
    if (c.project case final name? when name.isNotEmpty) {
      project = projectNamed(name);
      if (project == null) {
        project = addProject(name, now);
        created = true;
      }
    }
    if (c.text.isEmpty) return CaptureResult(project: project, newProject: created);
    final note = Note(
      id: newId(),
      projectId: project?.id,
      text: c.text,
      kind: c.kind,
      remindAt: c.remindAt,
      createdAt: now,
      updatedAt: now,
    );
    notes[note.id] = note;
    return CaptureResult(note: note, project: project, newProject: created);
  }

  List<Note> notesOf(String? projectId) {
    final list = [for (final n in liveNotes) if (n.projectId == projectId) n];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Reminders whose time has come, oldest first.
  List<Note> dueReminders(DateTime now) {
    final list = [
      for (final n in liveNotes)
        if (!n.done && n.remindAt != null && !n.remindAt!.isAfter(now)) n,
    ];
    list.sort((a, b) => a.remindAt!.compareTo(b.remindAt!));
    return list;
  }

  /// Due reminders Noxo has not brought yet.
  List<Note> newReminders(DateTime now) => [
        for (final n in dueReminders(now))
          if (!n.reminded) n,
      ];

  /// Reminders later today.
  List<Note> laterToday(DateTime now) {
    final list = [
      for (final n in liveNotes)
        if (!n.done &&
            n.remindAt != null &&
            n.remindAt!.isAfter(now) &&
            n.remindAt!.year == now.year &&
            n.remindAt!.month == now.month &&
            n.remindAt!.day == now.day)
          n,
    ];
    list.sort((a, b) => a.remindAt!.compareTo(b.remindAt!));
    return list;
  }

  /// Ideas and questions left untouched for [kStaleAfter], in projects
  /// still alive: they come back to be looked at again.
  List<Note> stale(DateTime now) {
    final list = <Note>[];
    for (final n in liveNotes) {
      if (n.done || n.remindAt != null) continue;
      if (n.kind != NoteKind.idea && n.kind != NoteKind.question) continue;
      final p = n.projectId == null ? null : projects[n.projectId];
      if (p != null && (p.deleted || p.status == ProjectStatus.done)) continue;
      final touched = n.reviewedAt != null && n.reviewedAt!.isAfter(n.updatedAt)
          ? n.reviewedAt!
          : n.updatedAt;
      if (now.difference(touched) >= kStaleAfter) list.add(n);
    }
    list.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    return list;
  }

  /// Takes from [other] every record changed more recently than here.
  void merge(ProjectBook other) {
    other.projects.forEach((id, p) {
      final mine = projects[id];
      if (mine == null || p.updatedAt.isAfter(mine.updatedAt)) projects[id] = p;
    });
    other.notes.forEach((id, n) {
      final mine = notes[id];
      if (mine == null || n.updatedAt.isAfter(mine.updatedAt)) notes[id] = n;
    });
  }

  Map<String, Object?> toJson() => {
        'version': 1,
        'projects': [for (final p in projects.values) p.toJson()],
        'notes': [for (final n in notes.values) n.toJson()],
      };

  static ProjectBook fromJson(Object? json) {
    final book = ProjectBook();
    if (json is! Map) return book;
    final projects = json['projects'];
    final notes = json['notes'];
    if (projects is List) {
      for (final p in projects) {
        if (Project.fromJson(p) case final project?) book.projects[project.id] = project;
      }
    }
    if (notes is List) {
      for (final n in notes) {
        if (Note.fromJson(n) case final note?) book.notes[note.id] = note;
      }
    }
    return book;
  }
}
