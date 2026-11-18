import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_news/main.dart';
import 'package:quiet_news/publication.dart';
import 'package:quiet_news/reader_store.dart';

final fixture = File('test/fixtures/current.json').readAsStringSync();
final stories = parsePublication(fixture);
final quiet = parsePublication(
  jsonEncode({...jsonDecode(fixture) as Map, 'stories': []}),
);
const quietMessage = 'Today is quiet. Come back tomorrow.';

void main() {
  test(
    'validates publication and keeps a saved date readable beyond expiry',
    () {
      expect(
        parsePublication(fixture, requestedDate: '2026-11-06').day,
        DateTime.utc(2026, 11, 6),
      );
      expect(
        () => parsePublication(fixture, requestedDate: '2026-11-05'),
        throwsFormatException,
      );
      expect(() => parsePublication('{'), throwsFormatException);
      for (final change in [
        {'extra': true},
        {'stories': null},
        {'stories': List.filled(21, {})},
        {'edition_date': '2026-02-30'},
        {'published_at': 'yesterday'},
        {'expires_at': '2026-11-08T10:00:00.000123Z'},
        {'expires_at': '2026-11-07T09:08:13.553Z'},
      ]) {
        expect(
          () => parsePublication(
            jsonEncode({...jsonDecode(fixture) as Map, ...change}),
          ),
          throwsFormatException,
        );
      }
      for (final link in [
        'file:///tmp/story',
        '/relative',
        'https://',
        'https://fake@example.org/story',
      ]) {
        expect(
          () => parsePublication(
            fixture.replaceAll('https://example.org/bridge', link),
          ),
          throwsFormatException,
        );
      }
      expect(
        () => parsePublication(
          fixture.replaceFirst('"headline":', '"extra": true, "headline":'),
        ),
        throwsFormatException,
      );
    },
  );

  testWidgets('opens support and privacy from Today', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      QuietNews(
        now: () => quiet.publishedAt,
        load: () async => quiet,
        open: (url) async {
          opened.add(url);
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();

    for (final (label, path) in [
      ('Support and corrections', '/app/support/'),
      ('Privacy policy', '/app/privacy/'),
    ]) {
      await tester.tap(find.byTooltip('About Quiet News'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(opened.last, Uri.https('quietnews.ai', path));
    }
  });

  testWidgets(
    'loads Today, opens the named source, and refreshes a short feed',
    (tester) async {
      final first = Completer<Publication>();
      var calls = 0;
      Uri? opened;
      await tester.pumpWidget(
        QuietNews(
          now: () => stories.publishedAt,
          load: () => ++calls == 1 ? first.future : Future.value(quiet),
          open: (uri) async {
            opened = uri;
            return true;
          },
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      first.complete(stories);
      await tester.pumpAndSettle();
      expect(find.text('The crossing reopened on Friday.'), findsOneWidget);
      await tester.tap(find.text('Example source'));
      expect(opened.toString(), 'https://example.org/bridge');
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text(quietMessage), findsOneWidget);
    },
  );

  testWidgets('network and malformed responses show Error and Retry recovers', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      QuietNews(
        now: () => quiet.publishedAt,
        load: () async {
          calls++;
          if (calls == 1) throw const SocketException('offline');
          if (calls == 2) return parsePublication('{}');
          return quiet;
        },
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      expect(find.text('Error.'), findsOneWidget);
      expect(find.text(quietMessage), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
    }
    expect(find.text(quietMessage), findsOneWidget);
  });

  for (final resume in [false, true]) {
    testWidgets(
      'removes expired stories on ${resume ? "resume" : "timer"} and checks the replacement',
      (tester) async {
        var now = stories.expiresAt.subtract(const Duration(seconds: 5));
        final replacement = Completer<Publication>();
        var calls = 0;
        await tester.pumpWidget(
          QuietNews(
            now: () => now,
            load: () =>
                ++calls == 1 ? Future.value(stories) : replacement.future,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('A bridge reopens'), findsOneWidget);
        now = stories.expiresAt;
        if (resume) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
        } else {
          await tester.pump(const Duration(seconds: 5));
        }
        expect(calls, 2);
        expect(find.text('A bridge reopens'), findsNothing);
        replacement.complete(quiet);
        await tester.pumpAndSettle();
        expect(find.text(quietMessage), findsNothing);
        expect(find.text('Error.'), findsOneWidget);
      },
    );
  }

  testWidgets('rejects a pull-to-refresh response that expires in flight', (
    tester,
  ) async {
    var now = quiet.expiresAt.subtract(const Duration(minutes: 1));
    final replacement = Completer<Publication>();
    var calls = 0;
    await tester.pumpWidget(
      QuietNews(
        now: () => now,
        load: () => ++calls == 1 ? Future.value(quiet) : replacement.future,
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, 2);
    now = quiet.expiresAt;
    replacement.complete(stories);
    await tester.pumpAndSettle();
    expect(find.text('Error.'), findsOneWidget);
    expect(find.text('A bridge reopens'), findsNothing);
  });

  testWidgets(
    'opens an expired quiet edition at large text and returns to Today',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        QuietNews(
          load: () async => stories,
          store: _ArchiveFixture(),
          now: () => stories.publishedAt,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thursday, November 5, 2026'));
      await tester.pumpAndSettle();
      expect(find.text('This day was quiet.'), findsOneWidget);
      expect(find.text(quietMessage), findsNothing);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Archive'), findsOneWidget);
      expect(find.text('Friday, November 6, 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _ArchiveFixture extends ReaderStore {
  @override
  Future<ArchiveDates> archive() async =>
      (dates: ['2026-11-05'], savedOnly: false);

  @override
  Future<Publication> dated(String date) async => (
    day: parseDay(date),
    publishedAt: DateTime.utc(2026, 11, 5),
    expiresAt: DateTime.utc(2026, 11, 6),
    stories: <Story>[],
  );
}
