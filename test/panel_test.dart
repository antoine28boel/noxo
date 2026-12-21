import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/assistant/today_panel.dart';
import 'package:noxo/life/life_controller.dart';
import 'package:noxo/life/tasks.dart';

void main() {
  testWidgets('the panel shows the day, the tasks and the projects', (tester) async {
    final now = DateTime(2026, 12, 21, 20);
    final store = LifeStore();
    final p = store.addProject('Rénover la salle de bain', now, deadline: DateTime(2026, 12, 23));
    store.addTask('Demander trois devis aux artisans du coin', now, projectId: p.id);
    store.addTask('Appeler le garage', now, day: now, minutes: 9 * 60);
    store.addTask('Sport', now, day: now, minutes: 18 * 60, repeat: Recurrence.weekly([1, 4]));
    store.addTask('Lire', now);
    final life = LifeController(store: store, save: (_) async {}, clock: () => now);

    tester.view.physicalSize = kPanelSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        body: TodayPanel(
          now: now,
          life: life,
          data: null,
          showEvening: true,
          status: '',
          configured: false,
          haUrl: '',
          onRefresh: () {},
          onClose: () {},
          onSaveSettings: (_, _) async => null,
        ),
      ),
    ));
    expect(find.text("C'EST L'HEURE · 09:00"), findsOneWidget);
    expect(find.text('BILAN DU SOIR'), findsOneWidget);

    expect(find.text("C'EST L'HEURE · 18:00"), findsOneWidget);

    await tester.tap(find.text('Fait').first);
    await tester.pump();
    expect(find.text("C'EST L'HEURE · 09:00"), findsNothing);
    expect(find.text("C'EST L'HEURE · 18:00"), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Pain demain 8h');
    await tester.pump();
    expect(find.text('Compris : demain, à 08:00'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(store.upcoming(now).map((t) => t.title), contains('Pain'));

    await tester.tap(find.textContaining('Tâches ('));
    await tester.pump();
    expect(find.text('UN JOUR'), findsOneWidget);

    await tester.tap(find.text('Projets'));
    await tester.pump();
    await tester.tap(find.text('Rénover la salle de bain'));
    await tester.pump();
    expect(find.text('Demander trois devis aux artisans du coin'), findsOneWidget);
  });
}
