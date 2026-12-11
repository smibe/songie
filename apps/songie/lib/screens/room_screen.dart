import 'package:chordpro/chordpro.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/firestore_room_repository.dart';
import '../data/song.dart';
import '../data/song_access.dart';
import '../data/song_repository.dart';
import '../data/songie_room.dart';
import '../settings/songie_settings.dart';
import 'song_screen.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({
    required this.roomCode,
    required this.roomRepository,
    required this.songRepository,
    required this.settings,
    required this.uid,
    required this.displayName,
    required this.email,
    super.key,
  });

  final String roomCode;
  final FirestoreRoomRepository roomRepository;
  final SongRepository songRepository;
  final SongieSettings settings;
  final String uid;
  final String displayName;
  final String email;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late final Stream<SongieRoom?> _roomStream;
  late final Stream<List<SongieRoomParticipant>> _participantsStream;
  late final Stream<List<SongieRoomQueueEntry>> _queueStream;
  late final Stream<List<SongieSong>> _songsStream;
  bool _busy = false;
  int? _lastObservedTransposition;
  String? _lastObservedSongId;

  @override
  void initState() {
    super.initState();
    _roomStream = widget.roomRepository.watchRoom(widget.roomCode);
    _participantsStream =
        widget.roomRepository.watchParticipants(widget.roomCode);
    _queueStream = widget.roomRepository.watchQueue(widget.roomCode);
    // All room participants can read published public and friend-circle songs.
    // Admin-only/private songs must never be suggested to a mixed group.
    _songsStream = widget.songRepository.watchPublishedSongs(
      access: SongCatalogAccess.friend,
    );
  }

  String _invitationUrl(String roomCode) => Uri(
        scheme: 'https',
        host: 'songie-prod.web.app',
        queryParameters: {'room': roomCode},
      ).toString();

  Future<void> _showInvitation(SongieRoom room) async {
    final invitationUrl = _invitationUrl(room.id);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Personen einladen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: invitationUrl,
              version: QrVersions.auto,
              size: 220,
              backgroundColor: Colors.white,
              semanticsLabel: 'QR-Code zur Einladung in den Raum ${room.name}',
            ),
            const SizedBox(height: 12),
            const Text('Scanne den QR-Code oder gib diesen Raumcode ein:'),
            const SizedBox(height: 8),
            SelectableText(
              room.id,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    letterSpacing: 4,
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Nur angemeldete Songie-Freunde und Admins können beitreten.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: room.id));
              if (!mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(this.context).showSnackBar(
                const SnackBar(content: Text('Raumcode kopiert.')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('Code kopieren'),
          ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: invitationUrl));
              if (!mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(this.context).showSnackBar(
                const SnackBar(content: Text('Einladungslink kopiert.')),
              );
            },
            icon: const Icon(Icons.link),
            label: const Text('Link kopieren'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
  }

  Future<SongieSong?> _pickSong(List<SongieSong> songs, String title) async {
    final searchController = TextEditingController();
    var query = '';
    final selectedSong = await showDialog<SongieSong>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final viewport = MediaQuery.sizeOf(context);
          final dialogWidth = viewport.width * 0.78;
          final dialogHeight =
              (viewport.height * 0.55).clamp(240.0, 480.0).toDouble();
          final filteredSongs = songs.where((song) {
            final searchText = '${song.title} ${song.artist}'.toLowerCase();
            return searchText.contains(query.trim().toLowerCase());
          }).toList(growable: false);

          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: dialogWidth,
              height: dialogHeight,
              child: Column(
                children: [
                  TextField(
                    controller: searchController,
                    autofocus: true,
                    onChanged: (value) => setDialogState(() => query = value),
                    decoration: const InputDecoration(
                      hintText: 'Titel oder Interpret suchen',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filteredSongs.isEmpty
                        ? const Center(child: Text('Keine Lieder gefunden.'))
                        : ListView.separated(
                            itemCount: filteredSongs.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final song = filteredSongs[index];
                              return ListTile(
                                title: Text(song.title),
                                subtitle: song.artist.isEmpty
                                    ? null
                                    : Text(song.artist),
                                onTap: () =>
                                    Navigator.of(dialogContext).pop(song),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Abbrechen'),
              ),
            ],
          );
        },
      ),
    );
    searchController.dispose();
    return selectedSong;
  }

  Future<void> _selectSong(SongieRoom room, List<SongieSong> songs) async {
    if (!room.canManage(widget.uid) || _busy) return;
    final selectedSong = await _pickSong(songs, 'Lied auswählen');
    if (selectedSong == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.roomRepository.selectSong(
        room: room,
        song: selectedSong,
        uid: widget.uid,
        displayName: widget.displayName,
      );
    } catch (error) {
      _showError('Das Lied konnte nicht vorgeschlagen werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addQueueSong(List<SongieSong> songs) async {
    if (_busy) return;
    final song = await _pickSong(songs, 'Zur Warteliste hinzufügen');
    if (song == null || !mounted) return;
    await _runQueueAction(
      () => widget.roomRepository.addToQueue(
        roomCode: widget.roomCode,
        song: song,
        uid: widget.uid,
        displayName: widget.displayName,
      ),
    );
  }

  Future<void> _runQueueAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      _showError('Die Warteliste konnte nicht aktualisiert werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildQueue(SongieRoom room, List<SongieSong> songs) {
    final songsById = {for (final song in songs) song.id: song};
    final canManage = room.canManage(widget.uid);
    return StreamBuilder<List<SongieRoomQueueEntry>>(
      stream: _queueStream,
      builder: (context, snapshot) {
        final entries = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Warteliste',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _addQueueSong(songs),
                  icon: const Icon(Icons.add),
                  label: const Text('Lied hinzufügen'),
                ),
              ],
            ),
            if (snapshot.hasError)
              const Text('Die Warteliste konnte nicht geladen werden.')
            else if (entries == null)
              const Center(child: CircularProgressIndicator())
            else if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Die Warteliste ist leer.'),
              )
            else
              for (var index = 0; index < entries.length; index++) ...[
                const Divider(height: 1),
                Builder(builder: (context) {
                  final entry = entries[index];
                  final song = songsById[entry.songId];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song?.title ?? 'Lied nicht verfügbar',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (song?.artist.isNotEmpty == true) Text(song!.artist),
                        Text(
                          'Hinzugefügt von ${entry.requestedByName}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Tooltip(
                              message: entry.hasVoted(widget.uid)
                                  ? 'Stimme zurückziehen'
                                  : 'Für dieses Lied stimmen',
                              child: TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _runQueueAction(
                                          () => widget.roomRepository
                                              .setQueueVote(
                                            roomCode: room.id,
                                            entry: entry,
                                            uid: widget.uid,
                                          ),
                                        ),
                                icon: Icon(entry.hasVoted(widget.uid)
                                    ? Icons.thumb_up
                                    : Icons.thumb_up_outlined),
                                label: Text('${entry.voterUids.length}'),
                              ),
                            ),
                            if (canManage) ...[
                              IconButton(
                                tooltip: 'Nach oben',
                                onPressed: _busy || index == 0
                                    ? null
                                    : () => _runQueueAction(
                                          () => widget.roomRepository
                                              .swapQueueEntries(
                                            roomCode: room.id,
                                            first: entry,
                                            second: entries[index - 1],
                                          ),
                                        ),
                                icon: const Icon(Icons.arrow_upward),
                              ),
                              IconButton(
                                tooltip: 'Nach unten',
                                onPressed: _busy || index == entries.length - 1
                                    ? null
                                    : () => _runQueueAction(
                                          () => widget.roomRepository
                                              .swapQueueEntries(
                                            roomCode: room.id,
                                            first: entry,
                                            second: entries[index + 1],
                                          ),
                                        ),
                                icon: const Icon(Icons.arrow_downward),
                              ),
                              IconButton(
                                tooltip: 'Lied auswählen',
                                onPressed: _busy || song == null
                                    ? null
                                    : () => _runQueueAction(
                                          () => widget.roomRepository
                                              .selectQueuedSong(
                                            room: room,
                                            song: song,
                                            uid: widget.uid,
                                            displayName: widget.displayName,
                                          ),
                                        ),
                                icon: const Icon(Icons.play_arrow),
                              ),
                              IconButton(
                                tooltip: 'Aus Warteliste entfernen',
                                onPressed: _busy
                                    ? null
                                    : () => _runQueueAction(
                                          () => widget.roomRepository
                                              .removeFromQueue(
                                                  room.id, entry.songId),
                                        ),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
          ],
        );
      },
    );
  }

  Future<void> _changeRoomTransposition(
    SongieRoom room,
    int semitones,
  ) async {
    if (!room.canManage(widget.uid) || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.roomRepository.setRoomTransposition(
        room: room,
        uid: widget.uid,
        semitones: semitones,
      );
    } catch (error) {
      _showError('Die Tonart konnte nicht geändert werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSuggestedSong(
    SongieRoom room,
    List<SongieSong> songs,
  ) async {
    final songId = room.currentSongId;
    if (songId == null) return;

    SongieSong? song;
    for (final candidate in songs) {
      if (candidate.id == songId) {
        song = candidate;
        break;
      }
    }
    if (song == null) {
      _showError(
        'Dieses Lied ist nicht mehr für alle Mitglieder des Raums verfügbar.',
      );
      return;
    }
    final selectedSong = song;

    setState(() => _busy = true);
    try {
      await widget.roomRepository.markSongOpened(
        roomCode: room.id,
        uid: widget.uid,
        songId: songId,
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => SongScreen(
            song: selectedSong,
            settings: widget.settings,
            songRepository: widget.songRepository,
            userId: widget.uid,
            roomTranspositionSemitones: room.transpositionSemitones,
            roomStream: _roomStream,
          ),
        ),
      );
    } catch (error) {
      _showError('Das Lied konnte nicht geöffnet werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleRoomAdmin(
    SongieRoom room,
    SongieRoomParticipant participant,
  ) async {
    if (!room.isOwner(widget.uid) ||
        _busy ||
        participant.uid == room.ownerUid) {
      return;
    }
    final makeAdmin = !room.isAdmin(participant.uid);
    setState(() => _busy = true);
    try {
      await widget.roomRepository.setRoomAdmin(
        room: room,
        ownerUid: widget.uid,
        participantUid: participant.uid,
        isAdmin: makeAdmin,
      );
    } catch (error) {
      _showError('Die Raumrolle konnte nicht geändert werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leaveRoom(SongieRoom room) async {
    if (room.isOwner(widget.uid)) {
      _showError('Als Raumbesitzer kannst du den Raum nicht verlassen. Schließe ihn stattdessen.');
      return;
    }

    final confirmed = await _confirm(
      title: 'Raum verlassen?',
      message: 'Du verlässt „${room.name}“.',
      action: 'Verlassen',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.roomRepository.leaveRoom(room: room, uid: widget.uid);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      _showError('Der Raum konnte nicht verlassen werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _closeRoom(SongieRoom room) async {
    final confirmed = await _confirm(
      title: 'Raum schließen?',
      message:
          'Damit wird „${room.name}“ für alle beendet. Die Teilnehmer können den Raum danach nicht mehr öffnen.',
      action: 'Raum schließen',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.roomRepository.closeRoom(room, widget.uid);
    } catch (error) {
      _showError('Der Raum konnte nicht geschlossen werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String action,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SongieRoom?>(
      stream: _roomStream,
      builder: (context, roomSnapshot) {
        if (roomSnapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Raum')),
            body: Center(
                child: Text('Der Raum konnte nicht geladen werden: ${roomSnapshot.error}')),
          );
        }
        if (!roomSnapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('Raum')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final room = roomSnapshot.data;
        if (room == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Raum')),
            body: const Center(child: Text('Diesen Raum gibt es nicht mehr.')),
          );
        }

        if (!room.isActive) {
          return Scaffold(
            appBar: AppBar(title: Text(room.name)),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.meeting_room_outlined, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      'Dieser Raum wurde geschlossen.',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Zurück zu den Räumen'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(room.name),
            actions: [
              IconButton(
                tooltip: 'Personen einladen',
                onPressed: () => _showInvitation(room),
                icon: const Icon(Icons.qr_code_2),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: StreamBuilder<List<SongieRoomParticipant>>(
            stream: _participantsStream,
            builder: (context, participantSnapshot) {
              if (participantSnapshot.hasError) {
                return Center(
                  child: Text(
                    'Die Teilnehmer konnten nicht geladen werden: ${participantSnapshot.error}',
                  ),
                );
              }
              if (!participantSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final participants = participantSnapshot.data!;
              return StreamBuilder<List<SongieSong>>(
                stream: _songsStream,
                builder: (context, songSnapshot) {
                  if (songSnapshot.hasError) {
                    return Center(
                      child:
                          Text('Die Lieder konnten nicht geladen werden: ${songSnapshot.error}'),
                    );
                  }
                  if (!songSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final songs = songSnapshot.data!;
                  SongieSong? currentSong;
                  for (final song in songs) {
                    if (song.id == room.currentSongId) {
                      currentSong = song;
                      break;
                    }
                  }
                  if (_lastObservedSongId == room.currentSongId &&
                      _lastObservedTransposition != null &&
                      _lastObservedTransposition !=
                          room.transpositionSemitones &&
                      widget.settings.showChords) {
                    final next = room.transpositionSemitones;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              'Der Raumbesitzer hat die Transponierung auf '
                              '${next > 0 ? '+' : ''}$next Halbtöne geändert.',
                            ),
                          ),
                        );
                    });
                  }
                  _lastObservedSongId = room.currentSongId;
                  _lastObservedTransposition = room.transpositionSemitones;

                  final displayedRoomKey = currentSong == null ||
                          currentSong.key.isEmpty
                      ? 'unbekannt'
                      : transposeChordSymbol(
                          currentSong.key,
                          room.transpositionSemitones,
                        );
                  final roomTranspositionLabel =
                      room.transpositionSemitones == 0
                          ? ''
                          : ' (${room.transpositionSemitones > 0 ? '+' : ''}${room.transpositionSemitones})';
                  final openedCount = participants
                      .where(
                        (participant) => participant.hasOpened(
                          room.currentSongId,
                          room.selectedAt,
                        ),
                      )
                      .length;

                  return ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.vpn_key_outlined),
                                  const SizedBox(width: 8),
                                  const Text('Raumcode'),
                                  const Spacer(),
                                  TextButton.icon(
                                    onPressed: () => _showInvitation(room),
                                    icon: const Icon(Icons.qr_code_2),
                                    label: const Text('Einladen'),
                                  ),
                                ],
                              ),
                              SelectableText(
                                room.id,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                      letterSpacing: 4,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Raumbesitzer: ${room.ownerName}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            'Aktuelles Lied',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          if (room.canManage(widget.uid))
                            TextButton.icon(
                              onPressed:
                                  _busy ? null : () => _selectSong(room, songs),
                              icon: const Icon(Icons.library_music_outlined),
                              label: Text(
                                room.currentSongId == null
                                    ? 'Lied auswählen'
                                    : 'Lied ändern',
                              ),
                            ),
                        ],
                      ),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: currentSong == null
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.music_note, size: 32),
                                    const SizedBox(height: 8),
                                    Text(
                                      room.currentSongId == null
                                          ? 'Noch kein Lied ausgewählt'
                                          : (room.currentSongTitle ??
                                              'Lied nicht verfügbar'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      room.canManage(widget.uid)
                                          ? 'Wähle ein Lied aus dem gemeinsamen Katalog aus, das allen im Raum zur Verfügung steht.'
                                          : 'Der Raumbesitzer hat noch kein Lied ausgewählt.',
                                    ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      currentSong.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    if (currentSong.artist.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(currentSong.artist),
                                    ],
                                    if (room.canManage(widget.uid) ||
                                        widget.settings.showChords) ...[
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Tonart: $displayedRoomKey$roomTranspositionLabel',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium,
                                            ),
                                          ),
                                          if (room.canManage(widget.uid)) ...[
                                            IconButton(
                                              tooltip: 'Einen Halbton tiefer',
                                              onPressed:
                                                  _busy || room.transpositionSemitones <= -11
                                                  ? null
                                                  : () => _changeRoomTransposition(
                                                        room,
                                                        room.transpositionSemitones - 1,
                                                      ),
                                              icon: const Icon(
                                                Icons.remove_circle_outline,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Einen Halbton höher',
                                              onPressed:
                                                  _busy || room.transpositionSemitones >= 11
                                                  ? null
                                                  : () => _changeRoomTransposition(
                                                        room,
                                                        room.transpositionSemitones + 1,
                                                      ),
                                              icon: const Icon(
                                                Icons.add_circle_outline,
                                              ),
                                            ),
                                            if (room.transpositionSemitones != 0)
                                              IconButton(
                                                tooltip: 'Originaltonart',
                                                onPressed: _busy
                                                    ? null
                                                    : () =>
                                                        _changeRoomTransposition(
                                                          room,
                                                          0,
                                                        ),
                                                icon: const Icon(
                                                  Icons.restart_alt,
                                                ),
                                              ),
                                          ],
                                        ],
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Text(
                                      'Vorgeschlagen von ${room.selectedByName ?? room.ownerName}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () =>
                                              _openSuggestedSong(room, songs),
                                      icon: const Icon(Icons.open_in_new),
                                      label: const Text('Lied öffnen'),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '$openedCount von ${participants.length} '
                                      'Teilnehmern haben dieses Lied geöffnet',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      _buildQueue(room, songs),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            'Teilnehmer',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${participants.length}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Card(
                        child: Column(
                          children: [
                            for (var index = 0;
                                index < participants.length;
                                index++) ...[
                              if (index > 0) const Divider(height: 1),
                              _ParticipantTile(
                                participant: participants[index],
                                currentSongId: room.currentSongId,
                                selectedAt: room.selectedAt,
                                isOwner:
                                    room.ownerUid == participants[index].uid,
                                isAdmin:
                                    room.isAdmin(participants[index].uid),
                                canManageAdmins: room.isOwner(widget.uid) &&
                                    participants[index].uid != room.ownerUid,
                                onToggleAdmin: () => _toggleRoomAdmin(
                                  room,
                                  participants[index],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_busy) const LinearProgressIndicator(),
                      if (room.isOwner(widget.uid))
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _closeRoom(room),
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: const Text('Raum für alle schließen'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                Theme.of(context).colorScheme.error,
                          ),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _leaveRoom(room),
                          icon: const Icon(Icons.exit_to_app),
                          label: const Text('Raum verlassen'),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _ParticipantTile extends StatelessWidget {
  const _ParticipantTile({
    required this.participant,
    required this.currentSongId,
    required this.selectedAt,
    required this.isOwner,
    required this.isAdmin,
    required this.canManageAdmins,
    required this.onToggleAdmin,
  });

  final SongieRoomParticipant participant;
  final String? currentSongId;
  final DateTime? selectedAt;
  final bool isOwner;
  final bool isAdmin;
  final bool canManageAdmins;
  final VoidCallback onToggleAdmin;

  @override
  Widget build(BuildContext context) {
    final opened = participant.hasOpened(currentSongId, selectedAt);
    final name = participant.displayName.trim().isEmpty
        ? participant.email
        : participant.displayName;

    return ListTile(
      leading: CircleAvatar(
        child: Text(
          name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
        ),
      ),
      title: Text(name),
      subtitle: Text(
        isOwner ? 'Raumbesitzer' : (isAdmin ? 'Raum-Admin' : 'Mitglied'),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (currentSongId != null) ...[
            Icon(
              opened ? Icons.check_circle : Icons.schedule,
              size: 18,
              color: opened ? Colors.green : Colors.grey,
            ),
            const SizedBox(width: 6),
            Text(opened ? 'Geöffnet' : 'Noch nicht geöffnet'),
          ],
          if (canManageAdmins)
            IconButton(
              tooltip: isAdmin
                  ? 'Admin-Rechte entziehen'
                  : 'Zum Raum-Admin ernennen',
              onPressed: onToggleAdmin,
              icon: Icon(
                isAdmin ? Icons.admin_panel_settings : Icons.shield_outlined,
              ),
            ),
        ],
      ),
    );
  }
}
