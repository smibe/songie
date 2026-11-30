import 'dart:async';

import 'package:flutter/material.dart';

import '../data/firestore_room_repository.dart';
import '../data/song_repository.dart';
import '../data/songie_room.dart';
import '../settings/songie_settings.dart';
import 'room_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({
    required this.roomRepository,
    required this.songRepository,
    required this.settings,
    required this.uid,
    required this.displayName,
    required this.email,
    this.initialJoinCode,
    this.onInvitationJoined,
    super.key,
  });

  final FirestoreRoomRepository roomRepository;
  final SongRepository songRepository;
  final SongieSettings settings;
  final String uid;
  final String displayName;
  final String email;
  final String? initialJoinCode;
  final Future<void> Function()? onInvitationJoined;

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  late final Stream<List<SongieRoom>> _roomsStream;
  bool _busy = false;
  bool _initialCodeHandled = false;

  @override
  void initState() {
    super.initState();
    _roomsStream = widget.roomRepository.watchMyRooms(widget.uid);
    final code = widget.initialJoinCode?.trim();
    if (code != null && code.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _initialCodeHandled) return;
        _initialCodeHandled = true;
        unawaited(_joinRoom(code));
      });
    }
  }

  Future<void> _createRoom() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Raum erstellen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Raumname',
            hintText: 'z. B. Lagerfeuerlieder',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) =>
              Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Erstellen'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;

    setState(() => _busy = true);
    try {
      final code = await widget.roomRepository.createRoom(
        name: name,
        uid: widget.uid,
        displayName: widget.displayName,
        email: widget.email,
      );
      if (!mounted) return;
      await _openRoom(code);
    } catch (error) {
      _showError('Der Raum konnte nicht erstellt werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showJoinDialog() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Einem Raum beitreten'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 8,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Einladungscode',
            hintText: '8 Zeichen',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Beitreten'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null || !mounted) return;
    await _joinRoom(code);
  }

  Future<void> _joinRoom(String code) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.roomRepository.joinRoom(
        roomCode: code,
        uid: widget.uid,
        displayName: widget.displayName,
        email: widget.email,
      );
      try {
        await widget.onInvitationJoined?.call();
      } catch (error) {
        // Joining the room succeeded. A local preference cleanup failure
        // must not prevent the user from entering it.
        debugPrint('Could not clear saved room invitation: $error');
      }
      if (!mounted) return;
      final normalizedCode = code
          .trim()
          .toUpperCase()
          .replaceAll(RegExp(r'[^A-Z0-9]'), '');
      await _openRoom(normalizedCode);
    } catch (error) {
      _showError('Der Raum konnte nicht betreten werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRoom(String code) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RoomScreen(
          roomCode: code,
          roomRepository: widget.roomRepository,
          songRepository: widget.songRepository,
          settings: widget.settings,
          uid: widget.uid,
          displayName: widget.displayName,
          email: widget.email,
        ),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Singräume')),
      body: StreamBuilder<List<SongieRoom>>(
        stream: _roomsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Die Räume konnten nicht geladen werden: ${snapshot.error}'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final rooms = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Gemeinsam singen',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Erstelle einen Raum für eure Gruppe oder tritt einem Raum mit Einladungscode bei. Der Raumbesitzer wählt das nächste Lied aus. Jeder öffnet es auf dem eigenen Gerät.',
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy ? null : _createRoom,
                icon: const Icon(Icons.add),
                label: const Text('Raum erstellen'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy ? null : _showJoinDialog,
                icon: const Icon(Icons.login),
                label: const Text('Mit Code beitreten'),
              ),
              if (_busy) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 28),
              Text(
                'Meine Räume',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (rooms.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Du bist noch in keinem aktiven Raum.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final room in rooms)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.groups_outlined),
                      ),
                      title: Text(room.name),
                      subtitle: Text(
                        '${room.participantUids.length} Teilnehmer'
                        '${room.currentSongTitle == null ? '' : ' · ${room.currentSongTitle}'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openRoom(room.id),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
