import 'dart:convert';

typedef Source = ({String name, Uri url});
typedef Story = ({String headline, String body, List<Source> sources});
typedef Publication = ({
  DateTime day,
  DateTime publishedAt,
  DateTime expiresAt,
  List<Story> stories,
});

Never _invalid() => throw const FormatException('Invalid publication');

Map<String, dynamic> _object(Object? value, Set<String> fields) {
  if (value is! Map<String, dynamic> ||
      value.length != fields.length ||
      !fields.containsAll(value.keys)) {
    _invalid();
  }
  return value;
}

String _text(Object? value) {
  if (value is! String || value.trim().isEmpty) _invalid();
  return value;
}

DateTime _instant(Object? value) {
  final instant = DateTime.tryParse(_text(value));
  if (instant == null ||
      !instant.isUtc ||
      instant.microsecond != 0 ||
      instant.toIso8601String() != value) {
    _invalid();
  }
  return instant;
}

Source _source(Object? value) {
  final source = _object(value, {'name', 'url'});
  final raw = _text(source['url']);
  final url = Uri.tryParse(raw);
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      raw.contains(RegExp(r'[\s\\\x00-\x1f\x7f]'))) {
    _invalid();
  }
  return (name: _text(source['name']), url: url);
}

Story _story(Object? value) {
  final story = _object(value, {'headline', 'body', 'sources'});
  final sources = story['sources'];
  if (sources is! List || sources.isEmpty) _invalid();
  return (
    headline: _text(story['headline']),
    body: _text(story['body']),
    sources: sources.map(_source).toList(),
  );
}

Publication parsePublication(String json, {String? requestedDate}) {
  final data = _object(jsonDecode(json), {
    'edition_date',
    'published_at',
    'expires_at',
    'stories',
  });
  final date = _text(data['edition_date']);
  final day = parseDay(date);
  if (requestedDate != null && date != requestedDate) _invalid();
  final publishedAt = _instant(data['published_at']);
  final expiresAt = _instant(data['expires_at']);
  if (!expiresAt.isAfter(publishedAt)) {
    _invalid();
  }
  final stories = data['stories'];
  if (stories is! List || stories.length > 20) _invalid();
  return (
    day: day,
    publishedAt: publishedAt,
    expiresAt: expiresAt,
    stories: stories.map(_story).toList(),
  );
}

DateTime parseDay(String date) {
  final midnight = '${date}T00:00:00.000Z';
  final day = DateTime.tryParse(midnight);
  if (date.length != 10 || day == null || day.toIso8601String() != midnight) {
    _invalid();
  }
  return day;
}

List<String> parseIndex(String json) {
  final index = _object(jsonDecode(json), {'updated_at', 'dates'});
  _instant(index['updated_at']);
  final dates = index['dates'];
  if (dates is! List) _invalid();
  final result = <String>[];
  for (final entry in dates) {
    final date = _text(entry);
    parseDay(date);
    if (result.isNotEmpty && result.last.compareTo(date) <= 0) _invalid();
    result.add(date);
  }
  return result;
}
