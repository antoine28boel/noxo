import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'parse.dart';
import 'tasks.dart';

/// Holds Noxo's tasks and projects, saves them after each change and tells
/// the panel and Noxo when something happens.
class LifeController extends ChangeNotifier {
  LifeController({required this.store, required this.save, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Reads the saved JSON (an empty store when missing or unreadable).
  factory LifeController.fromSaved(String? saved, {required Future<void> Function(String) save}) {
    LifeStore store;
    try {
      store = saved == null ? LifeStore() : LifeStore.fromJson(jsonDecode(saved));
    } on FormatException {
      store = LifeStore();
    }
    return LifeController(store: store, save: save);
  }

  final LifeStore store;
  final Future<void> Function(String json) save;
  final DateTime Function() _clock;

  /// Called when a task is checked (Noxo rejoices).
  VoidCallback? onCompleted;

  DateTime get now => _clock();

  void _changed() {
    save(jsonEncode(store.toJson()));
    notifyListeners();
  }

  /// Adds a task (or a note) typed as a sentence. A « #nom » files it in
  /// that project, created if it does not exist yet; « #nom » alone only
  /// creates the project. [projectId] forces the project (a step added from
  /// the project itself). Returns false when there was nothing to add.
  bool addFromText(String text, {String? projectId}) {
    if (text.trim().isEmpty) return false;
    final at = now;
    final parsed = parseTask(text, at);
    var pid = projectId;
    if (pid == null && parsed.project != null) {
      pid = (store.findProject(parsed.project!) ?? store.addProject(parsed.project!, at)).id;
    }
    if (parsed.title.isNotEmpty) {
      store.addTask(
        parsed.title,
        at,
        day: parsed.day,
        minutes: parsed.minutes,
        repeat: parsed.repeat,
        projectId: pid,
        kind: parsed.kind,
      );
    } else if (pid == null || pid == projectId) {
      return false;
    }
    _changed();
    return true;
  }

  /// Adds a task already understood (by the AI, for instance).
  Task? addTask(
    String title, {
    DateTime? day,
    int? minutes,
    Recurrence repeat = const Recurrence.none(),
    String? projectId,
  }) {
    if (title.trim().isEmpty) return null;
    final task = store.addTask(
      title,
      now,
      day: day,
      minutes: minutes,
      repeat: repeat,
      projectId: projectId,
    );
    _changed();
    return task;
  }

  void complete(String id) {
    store.complete(id, now);
    _changed();
    onCompleted?.call();
  }

  void uncomplete(String id) {
    store.uncomplete(id, now);
    _changed();
  }

  void snooze(String id, [Duration delay = const Duration(minutes: 15)]) {
    store.snooze(id, now, delay);
    _changed();
  }

  void dismissReminder(String id) {
    store.dismissReminder(id, now);
    _changed();
  }

  void toTomorrow(String id) {
    store.reschedule(id, now, addDays(now, 1));
    _changed();
  }

  void reschedule(String id, DateTime? day) {
    store.reschedule(id, now, day);
    _changed();
  }

  void rename(String id, String title) {
    store.rename(id, now, title);
    _changed();
  }

  /// « Garder » an idea to review.
  void keep(String id) {
    store.keep(id, now);
    _changed();
  }

  void setStatus(String projectId, ProjectStatus status) {
    store.setStatus(projectId, now, status);
    _changed();
  }

  void deleteTask(String id) {
    store.deleteTask(id, now);
    _changed();
  }

  int slipToTomorrow() {
    final n = store.slipToTomorrow(now);
    _changed();
    return n;
  }

  Project? addProject(String title, {DateTime? deadline}) {
    if (title.trim().isEmpty) return null;
    final p = store.addProject(title, now, deadline: deadline);
    _changed();
    return p;
  }

  void renameProject(String projectId, String title) {
    store.renameProject(projectId, now, title);
    _changed();
  }

  void setDeadline(String projectId, DateTime? deadline) {
    store.setDeadline(projectId, now, deadline);
    _changed();
  }

  void finishProject(String projectId, {bool finished = true}) {
    store.finishProject(projectId, now, finished: finished);
    _changed();
    if (finished) onCompleted?.call();
  }

  void deleteProject(String projectId) {
    store.deleteProject(projectId, now);
    _changed();
  }

  void moveStep(String id, int direction) {
    store.moveStep(id, now, direction);
    _changed();
  }

  /// Daily housekeeping (missed recurring tasks, old history).
  void tick() {
    if (store.rollOver(now)) _changed();
  }
}
