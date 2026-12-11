import 'dart:async';

import 'package:chordpro/chordpro.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/song.dart';
import '../data/song_repository.dart';
import '../data/songie_room.dart';
import '../services/songie_screen_wake_lock.dart';
import '../settings/songie_settings.dart';
import '../widgets/chord_lyric_line.dart';

String _localizedSectionLabel(String label) {
  final value = label.trim();
  final lower = value.toLowerCase();
  if (lower.startsWith('verse')) return 'Strophe${value.substring(5)}';
  if (lower.startsWith('pre-chorus')) {
    return 'Vorrefrain${value.substring(10)}';
  }
  if (lower.startsWith('pre chorus')) {
    return 'Vorrefrain${value.substring(10)}';
  }
  if (lower.startsWith('chorus')) return 'Refrain${value.substring(6)}';
  if (lower.startsWith('refrain')) return 'Refrain${value.substring(7)}';
  if (lower.startsWith('interlude')) {
    return 'Zwischenspiel${value.substring(9)}';
  }
  if (lower == 'tab') return 'Tabulatur';
  return value;
}

class SongReaderContent extends StatefulWidget {
  const SongReaderContent({
    required this.song,
    required this.settings,
    this.songRepository,
    this.userId,
    this.performanceMode = false,
    this.enableAutoScroll = false,
    this.roomTranspositionSemitones,
    this.roomStream,
    super.key,
  });

  final SongieSong song;
  final SongieSettings settings;
  final SongRepository? songRepository;
  final String? userId;
  final bool performanceMode;
  final bool enableAutoScroll;
  final int? roomTranspositionSemitones;
  final Stream<SongieRoom?>? roomStream;

  @override
  State<SongReaderContent> createState() => _SongReaderContentState();
}

class _SongReaderContentState extends State<SongReaderContent> {
  final ScrollController _scrollController = ScrollController();
  Timer? _autoScrollTimer;
  bool _autoScrollActive = false;
  double _scrollSpeed = 35;

  SongieSong get song => widget.song;
  SongieSettings get settings => widget.settings;
  SongRepository? get songRepository => widget.songRepository;
  String? get userId => widget.userId;
  bool get performanceMode => widget.performanceMode;
  int? get roomTranspositionSemitones => widget.roomTranspositionSemitones;
  Stream<SongieRoom?>? get roomStream => widget.roomStream;

  void _toggleAutoScroll() {
    if (_autoScrollActive) {
      _stopAutoScroll();
      return;
    }
    if (!_scrollController.hasClients ||
        _scrollController.position.maxScrollExtent <= 0) {
      return;
    }
    setState(() => _autoScrollActive = true);
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!_scrollController.hasClients) return;
      final position = _scrollController.position;
      final nextOffset = position.pixels + _scrollSpeed * 0.05;
      if (nextOffset >= position.maxScrollExtent) {
        _scrollController.jumpTo(position.maxScrollExtent);
        _stopAutoScroll();
      } else {
        _scrollController.jumpTo(nextOffset);
      }
    });
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    if (_autoScrollActive && mounted) {
      setState(() => _autoScrollActive = false);
    }
  }

  bool _onUserScroll(UserScrollNotification notification) {
    if (_autoScrollActive && notification.direction != ScrollDirection.idle) {
      _stopAutoScroll();
    }
    return false;
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _saveTransposition(BuildContext context, int semitones) async {
    final repository = songRepository;
    final uid = userId;
    if (repository == null || uid == null) return;
    try {
      await repository.setMySongTransposition(
        uid: uid,
        songId: song.id,
        semitones: semitones,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Transponierung konnte nicht gespeichert werden: $error',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SongReaderWakeLock(
      settings: settings,
      child: StreamBuilder<SongieRoom?>(
        stream: roomStream,
        builder: (context, roomSnapshot) {
          final room = roomSnapshot.data;
          final sharedTransposition = roomStream == null
              ? roomTranspositionSemitones
              : room == null
                  ? roomTranspositionSemitones
                  : room.currentSongId == song.id
                      ? room.transpositionSemitones
                      : null;
          return StreamBuilder<Map<String, SongPreference>>(
            stream: songRepository == null || userId == null
                ? null
                : songRepository!.watchMySongPreferences(uid: userId!),
            builder: (context, preferenceSnapshot) {
              final personalTransposition =
                  preferenceSnapshot.data?[song.id]?.transpositionSemitones ??
                      0;
              final transposition =
                  sharedTransposition ?? personalTransposition;
              return AnimatedBuilder(
                animation: settings,
                builder: (context, _) {
                  final fontSize = settings.lyricsFontSize *
                      (performanceMode ? 1.12 : 1.0);
                  final displayedKey = song.key.isEmpty
                      ? ''
                      : transposeChordSymbol(song.key, transposition);
                  final transpositionLabel = transposition == 0
                      ? ''
                      : ' (${transposition > 0 ? '+' : ''}$transposition)';
                  return Column(
                    children: [
                      if (widget.enableAutoScroll && settings.autoScrollEnabled)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.tonalIcon(
                              onPressed: _toggleAutoScroll,
                              icon: Icon(
                                _autoScrollActive ? Icons.pause : Icons.play_arrow,
                              ),
                              label: Text(_autoScrollActive ? 'Pause' : 'Start'),
                            ),
                          ),
                        ),
                      Expanded(
                                child: Slider(
                                  min: 10,
                                  max: 100,
                                  divisions: 18,
                                  value: _scrollSpeed,
                                  label: '${_scrollSpeed.round()} px/s',
                                  onChanged: (value) {
                                    setState(() => _scrollSpeed = value);
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 34,
                                child: Text(
                                  '${_scrollSpeed.round()}',
                                  textAlign: TextAlign.end,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: NotificationListener<UserScrollNotification>(
                          onNotification: _onUserScroll,
                          child: ListView(
                            controller: _scrollController,
                            padding: EdgeInsets.fromLTRB(
                              performanceMode ? 32 : 24,
                              performanceMode ? 28 : 24,
                              performanceMode ? 32 : 24,
                              48,
                            ),
                            children: [
                      Text(
                        song.title,
                        style:
                            Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                      ),
                      if (song.artist.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          song.artist,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (settings.showChords && song.key.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Tonart: $displayedKey$transpositionLabel',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                        ),
                      ],
                      if (!_autoScrollActive)
                        ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(bottom: 8),
                        title: const Text('Liedoptionen'),
                        children: [
                          if (settings.showChords &&
                              sharedTransposition != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Gemeinsame Tonart im Raum',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                            ),
                          ] else if (settings.showChords &&
                              songRepository != null &&
                              userId != null) ...[
                            Row(
                              children: [
                                const Text('Griffe transponieren'),
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: 'Einen Halbton tiefer',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: transposition <= -11
                                      ? null
                                      : () => _saveTransposition(context, transposition - 1),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                                Text(
                                  transposition > 0 ? '+$transposition' : '$transposition',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                IconButton(
                                  tooltip: 'Einen Halbton höher',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: transposition >= 11
                                      ? null
                                      : () => _saveTransposition(context, transposition + 1),
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                                if (transposition != 0)
                                  TextButton(
                                    onPressed: () => _saveTransposition(context, 0),
                                    child: const Text('Zurücksetzen'),
                                  ),
                              ],
                            ),
                          ],
                          if (songRepository != null) ...[
                            const SizedBox(height: 8),
                            SongFeedbackPanel(
                              song: song,
                              songRepository: songRepository!,
                              userId: userId,
                            ),
                          ],
                          if (widget.enableAutoScroll && settings.autoScrollEnabled) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Text('Scrolltempo'),
                                Expanded(
                                  child: Slider(
                                    min: 10,
                                    max: 100,
                                    divisions: 18,
                                    value: _scrollSpeed,
                                    label: '${_scrollSpeed.round()} px/s',
                                    onChanged: (value) {
                                      setState(() => _scrollSpeed = value);
                                    },
                                  ),
                                ),
                                SizedBox(
                                  width: 34,
                                  child: Text(
                                    '${_scrollSpeed.round()}',
                                    textAlign: TextAlign.end,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 28),
                      for (final section in song.document.sections) ...[
                        if (section.label != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 16, bottom: 8),
                            child: Text(
                              _localizedSectionLabel(section.label!),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ],
                        for (final line in section.lines)
                          ChordLyricLine(
                            line: line,
                            fontSize: fontSize,
                            showChords: settings.showChords,
                            isTab: section.kind == SongSectionKind.tab,
                            transposeSemitones: transposition,
                          ),
                        const SizedBox(height: 12),
                      ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _SongReaderWakeLock extends StatefulWidget {
  const _SongReaderWakeLock({
    required this.settings,
    required this.child,
  });

  final SongieSettings settings;
  final Widget child;

  @override
  State<_SongReaderWakeLock> createState() => _SongReaderWakeLockState();
}

class _SongReaderWakeLockState extends State<_SongReaderWakeLock>
    with WidgetsBindingObserver {
  final Object _readerToken = Object();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings.addListener(_onSettingsChanged);
    unawaited(
      SongieScreenWakeLock.attach(
        _readerToken,
        enabled: widget.settings.keepScreenOnWhileReading,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _SongReaderWakeLock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_onSettingsChanged);
      widget.settings.addListener(_onSettingsChanged);
      unawaited(
        SongieScreenWakeLock.updatePreference(
          widget.settings.keepScreenOnWhileReading,
        ),
      );
    }
  }

  void _onSettingsChanged() {
    unawaited(
      SongieScreenWakeLock.updatePreference(
        widget.settings.keepScreenOnWhileReading,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(SongieScreenWakeLock.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.settings.removeListener(_onSettingsChanged);
    unawaited(SongieScreenWakeLock.detach(_readerToken));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class SongFeedbackPanel extends StatelessWidget {
  const SongFeedbackPanel({
    required this.song,
    required this.songRepository,
    required this.userId,
    super.key,
  });

  final SongieSong song;
  final SongRepository songRepository;
  final String? userId;

  Future<void> _setRating(
    BuildContext context,
    int? rating,
  ) async {
    final uid = userId;
    if (uid == null) return;
    try {
      await songRepository.setMySongRating(
        uid: uid,
        songId: song.id,
        rating: rating,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deine Bewertung konnte nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  Future<void> _setHidden(BuildContext context, bool hidden) async {
    final uid = userId;
    if (uid == null) return;
    try {
      await songRepository.setMySongHidden(
        uid: uid,
        songId: song.id,
        hidden: hidden,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Deine Sammlungs-Einstellung konnte nicht gespeichert werden: $error',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final average = song.ratingAverage;
    final formattedAverage =
        average?.toStringAsFixed(1).replaceFirst('.', ',');
    final ratingSummary = average == null
        ? 'Noch keine Gemeinschaftsbewertung'
        : '$formattedAverage von 5 · ${song.ratingCount} Bewertungen';

    final preferencesStream = userId == null
        ? null
        : songRepository.watchMySongPreferences(uid: userId!);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.star, color: Theme.of(context).colorScheme.tertiary),
              const SizedBox(width: 6),
              Expanded(child: Text(ratingSummary)),
            ],
          ),
          const SizedBox(height: 8),
          if (userId == null)
            Text(
              'Melde dich an, um das Lied persönlich zu bewerten.',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            StreamBuilder<Map<String, SongPreference>>(
              stream: preferencesStream,
              builder: (context, snapshot) {
                final preference =
                    snapshot.data?[song.id] ?? SongPreference.empty;
                final rating = preference.rating ?? 0;
                return Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Meine Bewertung',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    for (var value = 1; value <= 5; value++)
                      IconButton(
                        tooltip: '$value Sterne',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 34,
                          height: 34,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: snapshot.hasError
                            ? null
                            : () => _setRating(
                                  context,
                                  rating == value ? null : value,
                                ),
                        icon: Icon(
                          value <= rating ? Icons.star : Icons.star_border,
                          color: value <= rating
                              ? const Color(0xFFD69E36)
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    IconButton(
                      tooltip: preference.hidden
                          ? 'Wieder in meine Sammlung aufnehmen'
                          : 'Aus meiner Sammlung ausblenden',
                      visualDensity: VisualDensity.compact,
                      onPressed: snapshot.hasError
                          ? null
                          : () => _setHidden(context, !preference.hidden),
                      icon: Icon(
                        preference.hidden
                            ? Icons.thumb_down
                            : Icons.thumb_down_off_alt,
                        color: preference.hidden
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (preference.hidden)
                      Text(
                        'Ausgeblendet',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (snapshot.hasError)
                      Text(
                        'Persönliche Einstellungen konnten nicht geladen werden.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.error,
                            ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
