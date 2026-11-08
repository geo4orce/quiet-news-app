import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'publication.dart';

const maxFeedBytes = 512 * 1024;
const maxSavedDays = 30;

typedef ArchiveDates = ({List<String> dates, bool savedOnly});

Future<String> fetchFeed(String name) async {
  final client = HttpClient();
  Future<String> read() async {
    final request = await client.getUrl(
      Uri.https('quietnews.ai', '/data/$name.json'),
    );
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Feed unavailable (${response.statusCode})');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > maxFeedBytes) {
        throw const FormatException('Feed too large');
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  try {
    return await read().timeout(const Duration(seconds: 20));
  } finally {
    client.close(force: true);
  }
}

Future<Directory> _readerDirectory() async =>
    Directory('${(await getApplicationSupportDirectory()).path}/reader');

class ReaderStore {
  ReaderStore({
    this.fetch = fetchFeed,
    this.directory = _readerDirectory,
    this.now = DateTime.now,
  });
  final Future<String> Function(String) fetch;
  final Future<Directory> Function() directory;
  final DateTime Function() now;
  Future<void> _pending = Future.value();
  Directory? _ready;

  // Serialize cache operations so pruning and replacing files cannot race.
  Future<T> _disk<T>(Future<T> Function(Directory) operation) {
    final result = _pending.then((_) async {
      var dir = _ready;
      if (dir == null) {
        dir = await directory();
        await dir.create(recursive: true);
        final partial = File('${dir.path}/pending.tmp');
        if (await partial.exists()) await partial.delete();
        await _prune(dir);
        _ready = dir;
      }
      return operation(dir);
    });
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<List<File>> _datedFiles(Directory dir) => dir
      .list(followLinks: false)
      .where(
        (entry) =>
            entry is File &&
            RegExp(
              r'^\d{4}-\d{2}-\d{2}\.json$',
            ).hasMatch(entry.uri.pathSegments.last),
      )
      .cast<File>()
      .toList();

  Future<void> _prune(Directory dir, {String? keep}) async {
    final entries = await _datedFiles(dir);
    final excess = entries.length - maxSavedDays;
    if (excess <= 0) return;
    entries.removeWhere((entry) => entry.path == keep);
    final modified = {
      for (final entry in entries) entry: await entry.lastModified(),
    };
    entries.sort((a, b) => modified[a]!.compareTo(modified[b]!));
    for (final old in entries.take(excess)) {
      await old.delete();
    }
  }

  Future<void> _replace(Directory dir, String name, String data) async {
    final partial = File('${dir.path}/pending.tmp');
    await partial.writeAsString(data, flush: true);
    await partial.rename('${dir.path}/$name.json');
  }

  Future<void> _save(String name, String date, String data) =>
      _disk((dir) async {
        final file = File('${dir.path}/$date.json');
        final isNew = !await file.exists();
        await _replace(dir, date, data);
        if (isNew) await _prune(dir, keep: file.path);
        if (name == 'current') await _replace(dir, name, data);
      });

  Future<Publication> _readCached(Directory dir, String name) async {
    final file = File('${dir.path}/$name.json');
    try {
      if (await file.length() > maxFeedBytes) {
        throw const FormatException('Cache too large');
      }
      return parsePublication(
        utf8.decode(await file.readAsBytes()),
        requestedDate: name == 'current' ? null : name,
      );
    } on FormatException {
      await file.delete();
      rethrow;
    }
  }

  Future<Publication> _load(String name) async {
    String data;
    try {
      data = await fetch(name);
    } on SocketException {
      return _disk((dir) => _readCached(dir, name));
    } on TimeoutException {
      return _disk((dir) => _readCached(dir, name));
    }
    final publication = parsePublication(
      data,
      requestedDate: name == 'current' ? null : name,
    );
    if (name == 'current' && !now().isBefore(publication.expiresAt)) {
      throw const FormatException('Today has expired');
    }
    final date = publication.day.toIso8601String().substring(0, 10);
    try {
      await _save(name, date, data);
    } on Exception {
      // A full or unavailable disk must still allow online reading.
    }
    return publication;
  }

  Future<Publication> today() async {
    final publication = await _load('current');
    if (!now().isBefore(publication.expiresAt)) {
      throw const FormatException('Today has expired');
    }
    return publication;
  }

  Future<Publication> dated(String date) {
    parseDay(date);
    return _load(date);
  }

  Future<ArchiveDates> archive() async {
    try {
      return (dates: parseIndex(await fetch('index')), savedOnly: false);
    } on Exception {
      final dates = await _disk((dir) async {
        final saved = <String>[];
        for (final file in await _datedFiles(dir)) {
          final date = file.uri.pathSegments.last.substring(0, 10);
          try {
            await _readCached(dir, date);
            saved.add(date);
          } on FormatException {
            // The corrupt file has been removed. Other dates remain readable.
          }
        }
        return saved..sort((a, b) => b.compareTo(a));
      });
      return (dates: dates, savedOnly: true);
    }
  }
}
