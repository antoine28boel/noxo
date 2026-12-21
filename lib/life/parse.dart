// Understands a task typed as a sentence, offline:
// « Appeler le garage demain 9h », « Sport chaque lundi et jeudi 18h30 »,
// « Payer le loyer le 5 de chaque mois », « Devis #maison vendredi ».
//
// Pure Dart.

import 'tasks.dart';

/// What Noxo understood of a sentence.
class ParsedTask {
  const ParsedTask({
    required this.title,
    this.day,
    this.minutes,
    this.repeat = const Recurrence.none(),
    this.project,
    this.kind = TaskKind.task,
  });

  final String title;
  final DateTime? day;
  final int? minutes;
  final Recurrence repeat;

  /// Name given after « # », to match against the projects.
  final String? project;

  /// « idée : … », « question : … », « ressource : … » (or « lien : »).
  final TaskKind kind;

  @override
  String toString() => '$title | $day | $minutes | $repeat | $project';
}

const _l = r'(?<![a-z0-9])';
const _r = r'(?![a-z0-9])';

const _weekdayNames = {
  'lundi': 1, 'mardi': 2, 'mercredi': 3, 'jeudi': 4, 'vendredi': 5, 'samedi': 6, 'dimanche': 7, //
};
const _wd = '(lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)';

const _monthNames = {
  'janvier': 1, 'janv': 1, 'fevrier': 2, 'fevr': 2, 'fev': 2, 'mars': 3, 'avril': 4, 'avr': 4, //
  'mai': 5, 'juin': 6, 'juillet': 7, 'juil': 7, 'aout': 8, 'septembre': 9, 'sept': 9,
  'octobre': 10, 'oct': 10, 'novembre': 11, 'nov': 11, 'decembre': 12, 'dec': 12,
};
const _mo =
    '(janvier|janv|fevrier|fevr|fev|mars|avril|avr|mai|juin|juillet|juil|aout|'
    'septembre|sept|octobre|oct|novembre|nov|decembre|dec)';

const _numbers = {
  'un': 1, 'une': 1, 'deux': 2, 'trois': 3, 'quatre': 4, 'cinq': 5, 'six': 6, 'sept': 7, //
  'huit': 8, 'neuf': 9, 'dix': 10, 'quinze': 15, 'vingt': 20, 'trente': 30,
};
const _n = r'(\d{1,3}|un|une|deux|trois|quatre|cinq|six|sept|huit|neuf|dix|quinze|vingt|trente)';

int _num(String s) => int.tryParse(s) ?? _numbers[s] ?? 1;
int _dayNum(String s) => s == '1er' ? 1 : int.parse(s);

/// Parts of the day, as a default time.
const _morning = 9 * 60;
const _noon = 12 * 60;
const _afternoon = 14 * 60;
const _evening = 19 * 60;

int? _partOfDay(String? word) => switch (word) {
  'matin' => _morning,
  'midi' => _noon,
  'apres-midi' || 'apres midi' || 'aprem' => _afternoon,
  'soir' => _evening,
  _ => null,
};

/// Reads [input] as a task, dates relative to [now].
ParsedTask parseTask(String input, DateTime now) {
  // Positions in [folded] match those in [text]: matches are cut from both.
  var text = input.replaceAll(RegExp(r'\s+'), ' ').trim();
  var folded = foldText(text);
  final today = dateOnly(now);

  /// Finds [pattern] in the folded text and removes it; returns the match.
  RegExpMatch? take(String pattern) {
    final m = RegExp(pattern).firstMatch(folded);
    if (m == null) return null;
    text = '${text.substring(0, m.start)} ${text.substring(m.end)}';
    folded = '${folded.substring(0, m.start)} ${folded.substring(m.end)}';
    return m;
  }

  String? project;
  var kind = TaskKind.task;
  DateTime? day;
  int? minutes;
  int? defaultMinutes;
  var repeat = const Recurrence.none();

  // ---- project: « #maison », « #site-web »
  final tag = RegExp(r'#([^\s#]+)').firstMatch(text);
  if (tag != null) {
    project = tag.group(1)!.replaceAll(RegExp(r'[-_]'), ' ');
    take(RegExp.escape(folded.substring(tag.start, tag.end)));
  }

  // ---- kind: « idée : … »
  if (take(r'^ *(idee|tache|question|ressource|lien) ?: ?') case final m?) {
    kind = switch (m.group(1)) {
      'idee' => TaskKind.idea,
      'question' => TaskKind.question,
      'ressource' || 'lien' => TaskKind.resource,
      _ => TaskKind.task,
    };
  }

  // « @demain », « @lundi 14h »: the @ is only a marker.
  text = text.replaceAll('@', ' ');
  folded = folded.replaceAll('@', ' ');

  // « +3j », « +2s », « +1m »: in 3 days, 2 weeks, 1 month.
  if (take(r'(?<![a-z0-9])\+(\d{1,3}) ?(j|s|m)(?![a-z0-9])') case final m?) {
    final n = int.parse(m.group(1)!);
    day = switch (m.group(2)) {
      'j' => addDays(today, n),
      's' => addDays(today, 7 * n),
      _ => DateTime(now.year, now.month + n, now.day),
    };
  }

  // ---- recurrence
  if (take('$_l(?:tous les|chaque) (?:jours?|matins?|soirs?)$_r|${_l}quotidiennement$_r')
      case final m?) {
    repeat = const Recurrence.daily();
    final word = m.group(0)!;
    if (word.contains('matin')) defaultMinutes = _morning;
    if (word.contains('soir')) defaultMinutes = _evening;
  } else if (take(
        '$_l(?:en semaine|du lundi au vendredi|(?:tous )?les jours de (?:la )?semaine|'
        'chaque jour de (?:la )?semaine|les jours ouvres)$_r',
      ) !=
      null) {
    repeat = const Recurrence.weekdays();
  } else if (take(
        '$_l(?:chaque|tous les|toutes les|les) $_wd(?:s)?((?:(?:, ?| et | ou )(?:le )?$_wd(?:s)?)*)$_r',
      )
      case final m?) {
    final days = [for (final w in RegExp(_wd).allMatches(m.group(0)!)) _weekdayNames[w.group(0)!]!];
    repeat = Recurrence.weekly(days);
  } else if (take(
        '$_l(?:le )?(1er|\\d{1,2}) (?:de )?(?:chaque|tous les) mois$_r|'
        '$_l(?:chaque|tous les) mois,? le (1er|\\d{1,2})$_r',
      )
      case final m?) {
    final d = _dayNum(m.group(1) ?? m.group(2)!);
    if (d >= 1 && d <= 31) repeat = Recurrence.monthly(d);
  } else if (take('$_l(?:toutes les semaines|chaque semaine|une fois par semaine)$_r') != null) {
    repeat = Recurrence.weekly([now.weekday]);
  } else if (take('$_l(?:tous les mois|chaque mois|une fois par mois)$_r') != null) {
    repeat = Recurrence.monthly(now.day);
  }

  // ---- « dans 3 jours », « dans 2 heures », « dans 20 min »
  if (take('$_l(?:dans|d\'ici) $_n (jours?|semaines?|mois|heures?|h|minutes?|mins?)$_r')
      case final m?) {
    final n = _num(m.group(1)!);
    final unit = m.group(2)!;
    if (unit.startsWith('j')) {
      day = addDays(today, n);
    } else if (unit.startsWith('s')) {
      day = addDays(today, 7 * n);
    } else if (unit == 'mois') {
      day = DateTime(now.year, now.month + n, now.day);
    } else {
      final at = now.add(unit.startsWith('h') ? Duration(hours: n) : Duration(minutes: n));
      day = dateOnly(at);
      minutes = at.hour * 60 + at.minute;
    }
  }

  // ---- time: « 9h », « à 18h30 », « 14:15 », « à midi »
  if (minutes == null) {
    if (take(
          '$_l(?:a |vers |pour )?(\\d{1,2}) ?(?:h|heures?)(?: ?(\\d{2}))?$_r|'
          '$_l(?:a |vers |pour )?(\\d{1,2}):(\\d{2})$_r',
        )
        case final m?) {
      final h = int.parse(m.group(1) ?? m.group(3)!);
      final min = int.tryParse(m.group(2) ?? m.group(4) ?? '') ?? 0;
      if (h <= 23 && min <= 59) minutes = h * 60 + min;
    } else if (take('$_l(?:a |vers )?midi$_r') != null) {
      minutes = _noon;
    }
  }

  // ---- days
  if (day == null) {
    if (take("$_l(?:aujourd'hui|aujourdhui)$_r") != null) {
      day = today;
    } else if (take('${_l}ce (matin|midi|soir)$_r|${_l}cet? (apres-midi|apres midi|aprem)$_r')
        case final m?) {
      day = today;
      defaultMinutes = _partOfDay(m.group(1) ?? m.group(2));
    } else if (take('${_l}apres[- ]demain(?: (matin|midi|soir|apres-midi))?$_r') case final m?) {
      day = addDays(today, 2);
      defaultMinutes = _partOfDay(m.group(1));
    } else if (take('${_l}demain(?: (matin|midi|soir|apres-midi|apres midi))?$_r') case final m?) {
      day = addDays(today, 1);
      defaultMinutes = _partOfDay(m.group(1));
    } else if (take('$_l(?:ce )?(?:week-end|weekend)$_r') != null) {
      day = now.weekday >= 6 ? today : addDays(today, 6 - now.weekday);
    } else if (take('${_l}la semaine prochaine$_r') != null) {
      day = addDays(today, 8 - now.weekday);
    } else if (take('${_l}le mois prochain$_r') != null) {
      day = DateTime(now.year, now.month + 1, 1);
    } else if (take('$_l(?:le |du )?(?:$_wd )?(1er|\\d{1,2})[/.](\\d{1,2})(?:[/.](\\d{2,4}))?$_r')
        case final m?) {
      day = _date(now, _dayNum(m.group(2)!), int.parse(m.group(3)!), m.group(4));
    } else if (take('$_l(?:le |du )?(?:$_wd )?(1er|\\d{1,2}) $_mo\\.?(?: (\\d{4}))?$_r')
        case final m?) {
      day = _date(now, _dayNum(m.group(2)!), _monthNames[m.group(3)!]!, m.group(4));
    } else if (take('$_l(?:le |du )(?:$_wd )?(1er|\\d{1,2})$_r(?! ?(?:h|heures?|:|/))')
        case final m?) {
      // « le 24 »: the next 24th.
      final d = _dayNum(m.group(2)!);
      if (d >= 1 && d <= 31) {
        var candidate = _safeDate(now.year, now.month, d);
        if (candidate.isBefore(today)) candidate = _safeDate(now.year, now.month + 1, d);
        day = candidate;
      }
    } else if (take('$_l(?:le |ce |pour )?$_wd( prochain)?(?: (matin|midi|soir|apres-midi))?$_r')
        case final m?) {
      final wd = _weekdayNames[m.group(1)!]!;
      var delta = (wd - now.weekday) % 7;
      if (delta == 0) delta = 7;
      day = addDays(today, delta);
      defaultMinutes = _partOfDay(m.group(3));
    }
  }

  // Part of the day alone: « appeler maman le soir ».
  if (minutes == null && defaultMinutes == null) {
    if (take('$_l(?:le |ce )?(matin|soir)$_r') case final m?) {
      defaultMinutes = _partOfDay(m.group(1));
    }
  }
  minutes ??= defaultMinutes;

  // ---- settle the day
  if (repeat.repeats) {
    var first = repeat.firstFrom(day ?? today);
    // Today's occurrence is already past: start with the next one.
    if (day == null &&
        minutes != null &&
        _sameDay(first, now) &&
        minutes <= now.hour * 60 + now.minute) {
      first = repeat.nextAfter(first);
    }
    day = first;
  } else if (day == null && minutes != null) {
    // A time alone: today if it is still ahead, otherwise tomorrow.
    day = minutes > now.hour * 60 + now.minute ? today : addDays(today, 1);
  }

  return ParsedTask(
    title: _cleanTitle(text),
    day: day,
    minutes: day == null ? null : minutes,
    repeat: day == null ? const Recurrence.none() : repeat,
    project: project,
    kind: kind,
  );
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// The day [d] of [month] (clamped to the end of the month).
DateTime _safeDate(int year, int month, int d) {
  final first = DateTime(year, month, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, d > last ? last : d);
}

/// A date without a year is the next one to come.
DateTime? _date(DateTime now, int d, int month, String? year) {
  if (month < 1 || month > 12 || d < 1 || d > 31) return null;
  if (year != null) {
    var y = int.parse(year);
    if (y < 100) y += 2000;
    return _safeDate(y, month, d);
  }
  var date = _safeDate(now.year, month, d);
  if (date.isBefore(dateOnly(now))) date = _safeDate(now.year + 1, month, d);
  return date;
}

/// Removes the little words left at the ends once dates are cut out.
String _cleanTitle(String text) {
  var t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  const edge = r"(?:a|à|le|la|les|de|du|pour|et|ou|ce|cet|cette|dès|des|vers|d'ici|,|-|:|;)";
  final start = RegExp('^$edge(?:\\s+|\$)', caseSensitive: false);
  final end = RegExp('(?:^|\\s+)$edge\$', caseSensitive: false);
  for (var i = 0; i < 4; i++) {
    final before = t;
    t = t.replaceFirst(end, '').replaceFirst(start, '').trim();
    t = t
        .replaceAllMapped(RegExp(r'\s+([,;:])'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'[,;:\-]+$'), '')
        .trim();
    if (t == before) break;
  }
  if (t.isEmpty) return '';
  return t[0].toUpperCase() + t.substring(1);
}
