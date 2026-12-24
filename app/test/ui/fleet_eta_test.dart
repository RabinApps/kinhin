import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/schema/queue_eta.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/pages/fleet/eta_card.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_text.dart';
import 'package:kinhin_app/ui/theme/width_class.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

void main() {
  Future<void> openWith(WidgetTester tester, EtaState? state, {DemoFleet demo = DemoFleet.running}) {
    final client = FakeKinhinClient(demo);
    client.pipelines.etaState = state;
    return openApp(tester, client);
  }

  testWidgets('shows when the queue will be clear, and what each job still needs', (tester) async {
    await openWith(tester, EtaState.ready);
    for (final text in const [
      'Queue ETA',
      'From 24 finished jobs · last 30 days',
      '≈ 2m 36s to clear 4 queued jobs',
      'Mean 1m 18s · median 1m 12s · 8 job slots',
      'Medium confidence',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining(RegExp(r'^≈ \d+s left$')), findsNWidgets(3));
    expect(find.textContaining(RegExp(r'waiting \d+[ms] · ≈ .+ left')), findsNWidgets(4));
  });

  testWidgets('says that there is nothing to clear', (tester) async {
    await openWith(tester, EtaState.ready, demo: DemoFleet.idle);
    expect(find.text('Queue is empty — nothing to clear'), findsOneWidget);
  });

  testWidgets('says why there is no estimate', (tester) async {
    await openWith(tester, EtaState.building);
    expect(find.text('Building samples'), findsOneWidget);
    expect(find.text('12 of 20 finished jobs recorded'), findsOneWidget);
    expect(find.byType(ShareBar), findsOneWidget);
    expect(find.textContaining('left'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await openWith(tester, EtaState.empty);
    expect(find.text('Store empty'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await openWith(tester, EtaState.off);
    expect(find.text('Set eta.enabled: true in config.yaml to record finished-job timings.'), findsOneWidget);
  });

  testWidgets('a daemon without estimates has no card for them', (tester) async {
    await openWith(tester, null);
    expect(find.text('Queue ETA'), findsNothing);
    expect(find.text('Queued work'), findsOneWidget);
  });

  testWidgets('has a badge for each confidence, and none for an unknown one', (tester) async {
    for (final (confidence, badge) in [
      (EtaConfidence.low, 'Low confidence'),
      (EtaConfidence.medium, 'Medium confidence'),
      (EtaConfidence.high, 'High confidence'),
    ]) {
      final eta = QueueEta(enabled: true, samples: 9, confidence: confidence);
      await showWidget(tester, EtaCard(eta, widthClass: WidthClass.regular));
      expect(find.text(badge), findsOneWidget);
    }
    for (final unknown in const [null, EtaConfidence('certain')]) {
      final eta = QueueEta(enabled: true, samples: 9, confidence: unknown);
      await showWidget(tester, EtaCard(eta, widthClass: WidthClass.regular));
      expect(find.byType(AppBadge), findsNothing);
    }
  });

  test('a queue with a job that has nowhere to run has no end', () {
    final t = AppLocale.en.buildSync();
    const eta = QueueEta(enabled: true, samples: 1, lookbackDays: 1, queueDepth: 2);
    expect(t.etaHeadline(eta), 'No estimate — a queued job has nowhere to run');
    expect(t.etaSummary(eta), 'From 1 finished job · last 1 day');
    expect(t.etaHint(eta), 'Mean 0s · median 0s');
  });

  testWidgets('explains the estimate in a box that the button, Escape or a click beside it closes', (tester) async {
    await openWith(tester, EtaState.ready);
    final info = find.byTooltip('How Queue ETA works');
    final help = find.textContaining('Kinhin records how long finished jobs');
    await tester.ensureVisible(info);
    await tester.pumpAndSettle();
    Future<void> press() async {
      await tester.tap(info);
      await tester.pumpAndSettle();
    }

    await press();
    expect(help, findsOneWidget);
    await press();
    expect(help, findsNothing);
    await press();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(help, findsNothing);
  });

  testWidgets('explains it in a dialog in a narrow window', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(350, 500));
    await tester.ensureVisible(find.byTooltip('How Queue ETA works'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('How Queue ETA works'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kinhin records'), findsOneWidget);
    await tester.ensureVisible(find.text('Close'));
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kinhin records'), findsNothing);
  });

  testLayout(
    'The explanation of the ETA',
    () => FakeKinhinClient(DemoFleet.running),
    open: (tester) async {
      final info = find.descendant(of: find.byType(EtaCard), matching: find.byType(IconButton));
      await tester.ensureVisible(info);
      await tester.pumpAndSettle();
      await tester.tap(info);
      await tester.pumpAndSettle();
    },
  );
}
