import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import 'publication.dart';
import 'reader_store.dart';

const paper = Color(0xfff4f1e9);
const ink = Color(0xff18211d);
const accent = Color(0xff0c5852);

final defaultStore = ReaderStore();

void main() => runApp(const QuietNews());

class QuietNews extends StatelessWidget {
  const QuietNews({
    super.key,
    this.load,
    this.store,
    this.open = openSource,
    this.now = DateTime.now,
  });

  final Future<Publication> Function()? load;
  final ReaderStore? store;
  final Future<bool> Function(Uri) open;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Quiet News',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: accent, primary: accent),
      scaffoldBackgroundColor: paper,
    ),
    home: Reader(
      load: load ?? (store ?? defaultStore).today,
      open: open,
      now: now,
      store: store ?? defaultStore,
    ),
  );
}

Future<bool> openSource(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class Reader extends StatefulWidget {
  const Reader({
    super.key,
    required this.load,
    required this.store,
    this.dated = false,
    required this.open,
    required this.now,
  });
  final Future<Publication> Function() load;
  final ReaderStore store;
  final bool dated;
  final Future<bool> Function(Uri) open;
  final DateTime Function() now;

  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> with WidgetsBindingObserver {
  Publication? publication;
  Future<void>? pending;
  Timer? expiryTimer;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  Future<void> refresh() =>
      pending ??= load().whenComplete(() => pending = null);

  Future<void> load() async {
    expiryTimer?.cancel();
    setState(() {
      publication = null;
      loading = true;
    });
    Publication? fresh;
    try {
      final result = await widget.load();
      if (!mounted) return;
      if (widget.dated || widget.now().isBefore(result.expiresAt)) {
        fresh = result;
      }
    } catch (_) {
      // All transport and validation failures use the same public error state.
    }
    if (!mounted) return;
    setState(() {
      publication = fresh;
      loading = false;
    });
    if (!widget.dated && fresh != null) {
      expiryTimer = Timer(
        fresh.expiresAt.difference(widget.now()),
        checkExpiry,
      );
    }
  }

  void checkExpiry() {
    expiryTimer?.cancel();
    final current = publication;
    if (current == null) return;
    final remaining = current.expiresAt.difference(widget.now());
    if (remaining <= Duration.zero) {
      refresh();
    } else {
      expiryTimer = Timer(remaining, checkExpiry);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.dated && state == AppLifecycleState.resumed) checkExpiry();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    expiryTimer?.cancel();
    super.dispose();
  }

  Future<void> open(
    Uri url, {
    String failureMessage = 'Could not open source.',
  }) async {
    try {
      if (await widget.open(url)) return;
    } catch (_) {
      // A device may have no application registered to handle web links.
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failureMessage)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.dated
        ? AppBar(
            title: const Text('Dated edition'),
            actions: const [TodayButton()],
          )
        : null,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SvgPicture.asset(
                      'assets/quiet-news.svg',
                      width: 42,
                      height: 42,
                      semanticsLabel: 'Quiet News',
                    ),
                    if (!widget.dated)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ArchivePage(
                                  store: widget.store,
                                  open: widget.open,
                                  now: widget.now,
                                ),
                              ),
                            ),
                            child: const Text('Archive'),
                          ),
                          PopupMenuButton<Uri>(
                            tooltip: 'About Quiet News',
                            onSelected: (url) => open(
                              url,
                              failureMessage: 'Could not open page.',
                            ),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: Uri.https(
                                  'quietnews.ai',
                                  '/app/support/',
                                ),
                                child: const Text('Support and corrections'),
                              ),
                              PopupMenuItem(
                                value: Uri.https(
                                  'quietnews.ai',
                                  '/app/privacy/',
                                ),
                                child: const Text('Privacy policy'),
                              ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 20),
                if (loading)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Loading news',
                    ),
                  )
                else if (publication == null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(liveRegion: true, child: const Text('Error.')),
                      TextButton(
                        onPressed: refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                else if (publication case final current?) ...[
                  Semantics(
                    header: true,
                    child: Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatFullDate(current.day),
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontSize: 30,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (current.stories.isEmpty)
                    Text(
                      widget.dated
                          ? 'This day was quiet.'
                          : 'Today is quiet. Come back tomorrow.',
                    ),
                  for (final story in current.stories) ...[
                    Semantics(
                      header: true,
                      child: Text(
                        story.headline,
                        style: const TextStyle(
                          fontFamily: 'serif',
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      story.body,
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontSize: 18,
                        height: 1.5,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: [
                        for (final source in story.sources)
                          TextButton(
                            onPressed: () => open(source.url),
                            child: Text(source.name),
                          ),
                      ],
                    ),
                    const Divider(height: 36),
                  ],
                ],
                const SizedBox(height: 24),
                const Text('AI-powered daily news'),
                const Text(
                  'Verify important details with the original sources.',
                ),
                const Text('© 2026 Web-Opt LLC. All rights reserved.'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class TodayButton extends StatelessWidget {
  const TodayButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
    child: const Text('Today'),
  );
}

class ArchivePage extends StatefulWidget {
  const ArchivePage({
    super.key,
    required this.store,
    required this.open,
    required this.now,
  });
  final ReaderStore store;
  final Future<bool> Function(Uri) open;
  final DateTime Function() now;

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  late Future<ArchiveDates> dates = widget.store.archive();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Archive'),
      actions: const [TodayButton()],
    ),
    body: SafeArea(
      child: FutureBuilder<ArchiveDates>(
        future: dates,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading archive',
              ),
            );
          }
          final result = snapshot.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (result == null || result.savedOnly)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result == null || result.dates.isEmpty
                            ? 'Archive unavailable. No saved editions.'
                            : 'Archive unavailable. Showing saved editions.',
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => dates = widget.store.archive()),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (result.dates.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No published editions.'),
                ),
              if (result != null)
                Expanded(
                  child: ListView.builder(
                    itemCount: result.dates.length,
                    itemBuilder: (context, index) {
                      final date = result.dates[index];
                      return ListTile(
                        title: Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatFullDate(parseDay(date)),
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Reader(
                              dated: true,
                              store: widget.store,
                              load: () => widget.store.dated(date),
                              now: widget.now,
                              open: widget.open,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
