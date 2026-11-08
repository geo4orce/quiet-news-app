import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_news/publication.dart';
import 'package:quiet_news/reader_store.dart';

void main() {
  final fixture = File('test/fixtures/current.json').readAsStringSync();
  const edition = '2026-11-06';
  final publication = parsePublication(fixture);
  late Directory dir;
  late DateTime now;
  late Map<String, String> feeds;
  var offline = false;
  String index(List<String> dates) => jsonEncode({
    'updated_at': publication.publishedAt.toIso8601String(),
    'dates': dates,
  });
  String day(String date) =>
      jsonEncode({...jsonDecode(fixture) as Map, 'edition_date': date});
  ReaderStore launch() => ReaderStore(
    directory: () async => dir,
    now: () => now,
    fetch: (name) async {
      if (offline) throw const SocketException('offline');
      return feeds[name] ?? (throw const HttpException('Not found'));
    },
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('quiet-reader-');
    now = publication.publishedAt;
    offline = false;
    feeds = {
      'index': index([edition, '2026-11-05']),
      'current': fixture,
      '2026-11-05': day('2026-11-05'),
    };
  });
  tearDown(() => dir.delete(recursive: true));

  test('validates the complete publication index contract', () {
    expect(parseIndex(index([])), isEmpty);
    for (final invalid in [
      '{}',
      '[]',
      '{"updated_at":"bad","dates":[]}',
      index(['2026-02-30']),
      index([edition, edition]),
      index(['2026-11-05', edition]),
      index([edition]).replaceFirst('"dates"', '"extra":true,"dates"'),
    ]) {
      expect(() => parseIndex(invalid), throwsFormatException);
    }
  });

  test(
    'cold offline start enforces Today expiry and keeps visited dates readable',
    () async {
      final online = launch();
      expect((await online.archive()).dates, [edition, '2026-11-05']);
      expect(await dir.list().isEmpty, isTrue);
      await online.today();
      await online.dated('2026-11-05');
      offline = true;
      final restarted = launch();
      expect((await restarted.today()).day, publication.day);
      now = publication.expiresAt;
      await expectLater(restarted.today(), throwsFormatException);
      final archive = await restarted.archive();
      expect(archive.savedOnly, isTrue);
      expect(archive.dates, [edition, '2026-11-05']);
      expect(
        (await restarted.dated(edition)).stories.first.headline,
        'A bridge reopens',
      );
      expect(
        (await restarted.dated('2026-11-05')).day,
        DateTime.utc(2026, 11, 5),
      );
      await expectLater(
        restarted.dated('2026-11-04'),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test(
    'invalid index preserves Today and bad server payloads cannot replace saved days',
    () async {
      final store = launch();
      await store.today();
      feeds['index'] = '{}';
      expect((await store.archive()).dates, [edition]);
      expect((await store.today()).day, publication.day);
      feeds['current'] = '{}';
      await expectLater(store.today(), throwsFormatException);
      feeds[edition] = day('2026-11-05');
      await expectLater(store.dated(edition), throwsFormatException);
      await expectLater(
        store.dated('2026-11-01'),
        throwsA(isA<HttpException>()),
      );
      offline = true;
      expect((await store.dated(edition)).day, publication.day);
    },
  );

  test(
    'cold start discards interrupted writes and corrupt cache data',
    () async {
      await launch().today();
      final partial = File('${dir.path}/pending.tmp');
      await partial.writeAsString('{');
      final current = File('${dir.path}/current.json');
      await current.writeAsBytes([0xff]);
      final dated = File('${dir.path}/$edition.json');
      await dated.writeAsString(day('2026-11-05'));
      offline = true;
      final store = launch();
      await expectLater(store.today(), throwsFormatException);
      expect((await store.archive()).dates, isEmpty);
      expect(await dir.list().isEmpty, isTrue);
    },
  );

  test(
    'concurrent writes retain at most 30 dated files and evict oldest saved',
    () async {
      final store = launch();
      for (var i = 1; i <= maxSavedDays; i++) {
        final date = '2026-10-${i.toString().padLeft(2, '0')}';
        feeds[date] = day(date);
      }
      await Future.wait(
        feeds.keys.where((name) => name.startsWith('2026-10')).map(store.dated),
      );
      await File(
        '${dir.path}/2026-10-01.json',
      ).setLastModified(DateTime.utc(2020));
      await store.today();
      offline = true;
      final dates = (await store.archive()).dates;
      expect(dates, hasLength(maxSavedDays));
      expect(dates, contains(edition));
      expect(dates, isNot(contains('2026-10-01')));
      expect(await File('${dir.path}/pending.tmp').exists(), isFalse);
    },
  );
}
