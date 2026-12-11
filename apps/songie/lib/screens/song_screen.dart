import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/song.dart';
import '../data/song_repository.dart';
import '../data/songie_room.dart';
import '../settings/songie_settings.dart';
import 'song_reader_content.dart';

class SongScreen extends StatelessWidget {
  const SongScreen({
    required this.song,
    required this.settings,
    required this.songRepository,
    this.userId,
    this.roomTranspositionSemitones,
    this.roomStream,
    super.key,
  });

  final SongieSong song;
  final SongieSettings settings;
  final SongRepository songRepository;
  final String? userId;
  final int? roomTranspositionSemitones;
  final Stream<SongieRoom?>? roomStream;

  void _openPerformanceMode(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PerformanceScreen(
          song: song,
          settings: settings,
          roomTranspositionSemitones: roomTranspositionSemitones,
          roomStream: roomStream,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lied'),
        actions: [
          TextButton(
            onPressed: () => _openPerformanceMode(context),
            child: const Text('Vollbild'),
          ),
        ],
      ),
      body: SongReaderContent(
        song: song,
        settings: settings,
        enableAutoScroll: true,
        songRepository: songRepository,
        userId: userId,
        roomTranspositionSemitones: roomTranspositionSemitones,
        roomStream: roomStream,
      ),
    );
  }
}

class PerformanceScreen extends StatefulWidget {
  const PerformanceScreen({
    required this.song,
    required this.settings,
    this.roomTranspositionSemitones,
    this.roomStream,
    super.key,
  });

  final SongieSong song;
  final SongieSettings settings;
  final int? roomTranspositionSemitones;
  final Stream<SongieRoom?>? roomStream;

  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  Timer? _hideControlsTimer;
  bool _controlsVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_enterPerformanceMode());
    });
    _scheduleControlsHide();
  }

  Future<void> _enterPerformanceMode() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _scheduleControlsHide() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _revealControls() {
    if (!mounted) return;
    setState(() => _controlsVisible = true);
    _scheduleControlsHide();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _revealControls,
                child: SongReaderContent(
                  song: widget.song,
                  settings: widget.settings,
                  enableAutoScroll: true,
                  performanceMode: true,
                  roomTranspositionSemitones: widget.roomTranspositionSemitones,
                  roomStream: widget.roomStream,
                ),
              ),
            ),
            if (_controlsVisible)
              Positioned(
                top: 8,
                right: 12,
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  elevation: 2,
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () {
                          unawaited(widget.settings.setLyricsFontSize(
                            widget.settings.lyricsFontSize - 2,
                          ));
                          _scheduleControlsHide();
                        },
                        child: const Text('A−'),
                      ),
                      TextButton(
                        onPressed: () {
                          unawaited(widget.settings.setLyricsFontSize(
                            widget.settings.lyricsFontSize + 2,
                          ));
                          _scheduleControlsHide();
                        },
                        child: const Text('A+'),
                      ),
                      TextButton(
                        onPressed: () {
                          unawaited(widget.settings.setShowChords(
                            !widget.settings.showChords,
                          ));
                          _scheduleControlsHide();
                        },
                        child: AnimatedBuilder(
                          animation: widget.settings,
                          builder: (context, _) => Text(
                            widget.settings.showChords
                                ? 'Akkorde an'
                                : 'Akkorde aus',
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Beenden'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
