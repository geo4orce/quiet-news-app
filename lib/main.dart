import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import 'publication.dart';

const paper = Color(0xfff4f1e9);
const ink = Color(0xff18211d);
const accent = Color(0xff0c5852);

void main() => runApp(const QuietNews());

class QuietNews extends StatelessWidget {
  const QuietNews({
    super.key,
    this.load = loadToday,
    this.open = openSource,
    this.now = DateTime.now,
  });

  final Future<Publication> Function() load;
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
    home: Reader(load: load, open: open, now: now),
  );
}

Future<bool> openSource(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class Reader extends StatefulWidget {
  const Reader({
    super.key,
    required this.load,
    required this.open,
    required this.now,
  });
  final Future<Publication> Function() load;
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
      if (widget.now().isBefore(result.expiresAt)) fresh = result;
    } catch (_) {
      // All transport and validation failures use the same public error state.
    }
    if (!mounted) return;
    setState(() {
      publication = fresh;
      loading = false;
    });
    if (fresh != null) {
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
    if (state == AppLifecycleState.resumed) checkExpiry();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    expiryTimer?.cancel();
    super.dispose();
  }

  Future<void> open(Uri url) async {
    try {
      if (await widget.open(url)) return;
    } catch (_) {
      // A device may have no application registered to handle web links.
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open source.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                Align(
                  alignment: Alignment.centerLeft,
                  child: SvgPicture.asset(
                    'assets/quiet-news.svg',
                    width: 42,
                    height: 42,
                    semanticsLabel: 'Quiet News',
                  ),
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
                    const Text('Today is quiet. Come back tomorrow.'),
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
