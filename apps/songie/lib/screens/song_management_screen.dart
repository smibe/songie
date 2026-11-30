import 'package:flutter/material.dart';

import '../data/song.dart';
import '../data/song_access.dart';
import '../data/song_repository.dart';

class SongManagementScreen extends StatefulWidget {
  const SongManagementScreen({
    required this.songRepository,
    super.key,
  });

  final SongRepository songRepository;

  @override
  State<SongManagementScreen> createState() => _SongManagementScreenState();
}

class _SongManagementScreenState extends State<SongManagementScreen> {
  late final Stream<List<SongieSong>> _songsStream;
  final _searchController = TextEditingController();
  String _query = '';
  String? _busySongId;

  @override
  void initState() {
    super.initState();
    _songsStream = widget.songRepository.watchPublishedSongs(
      access: SongCatalogAccess.admin,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _visibilityLabel(SongVisibility visibility) {
    return switch (visibility) {
      SongVisibility.public => 'Alle',
      SongVisibility.friends => 'Freunde',
      SongVisibility.private => 'Privat (nur Admins)',
    };
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editSong(SongieSong song) async {
    final changes = await showDialog<_SongEdits>(
      context: context,
      builder: (context) => _SongEditDialog(song: song),
    );
    if (changes == null || !mounted) return;

    setState(() => _busySongId = song.id);
    try {
      await widget.songRepository.updateSong(
        id: song.id,
        title: changes.title,
        artist: changes.artist,
        visibility: changes.visibility,
      );
      _showMessage('„\${changes.title}“ wurde aktualisiert.');
    } catch (error) {
      _showMessage('Das Lied konnte nicht aktualisiert werden: $error');
    } finally {
      if (mounted) setState(() => _busySongId = null);
    }
  }

  Future<void> _deleteSong(SongieSong song) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lied löschen?'),
        content: Text(
          '„\${song.title}“ wird dauerhaft aus dem Katalog gelöscht. '
          'Dieser Vorgang kann nicht rückgängig gemacht werden.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busySongId = song.id);
    try {
      await widget.songRepository.deleteSong(id: song.id);
      _showMessage('„\${song.title}“ wurde gelöscht.');
    } catch (error) {
      _showMessage('Das Lied konnte nicht gelöscht werden: $error');
    } finally {
      if (mounted) setState(() => _busySongId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lieder verwalten')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value.trim()),
              decoration: InputDecoration(
                hintText: 'Nach Titel oder Interpret suchen',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Suche löschen',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<SongieSong>>(
              stream: _songsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Der Liederkatalog konnte nicht geladen werden: '
                        '\${snapshot.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final query = _query.toLowerCase();
                final songs = snapshot.data!.where((song) {
                  return query.isEmpty ||
                      song.title.toLowerCase().contains(query) ||
                      song.artist.toLowerCase().contains(query);
                }).toList(growable: false);

                if (snapshot.data!.isEmpty) {
                  return const Center(
                    child: Text('Im Liederkatalog sind noch keine Lieder.'),
                  );
                }
                if (songs.isEmpty) {
                  return const Center(
                    child: Text('Keine passenden Lieder gefunden.'),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                  itemCount: songs.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final song = songs[index];
                    final busy = _busySongId == song.id;
                    final details = [
                      if (song.artist.trim().isNotEmpty) song.artist.trim(),
                      _visibilityLabel(song.visibility),
                    ].join(' · ');

                    return Card(
                      child: ListTile(
                        title: Text(
                          song.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(details),
                        trailing: busy
                            ? const SizedBox(
                                width: 40,
                                height: 40,
                                child: Padding(
                                  padding: EdgeInsets.all(10),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : Wrap(
                                spacing: 0,
                                children: [
                                  IconButton(
                                    tooltip: 'Lied bearbeiten',
                                    onPressed: _busySongId == null
                                        ? () => _editSong(song)
                                        : null,
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Lied löschen',
                                    onPressed: _busySongId == null
                                        ? () => _deleteSong(song)
                                        : null,
                                    color: Theme.of(context).colorScheme.error,
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SongEditDialog extends StatefulWidget {
  const _SongEditDialog({required this.song});

  final SongieSong song;

  @override
  State<_SongEditDialog> createState() => _SongEditDialogState();
}

class _SongEditDialogState extends State<_SongEditDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late SongVisibility _visibility;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.song.title);
    _artistController = TextEditingController(text: widget.song.artist);
    _visibility = widget.song.visibility;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    super.dispose();
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorMessage = 'Bitte gib einen Titel ein.');
      return;
    }

    Navigator.of(context).pop(_SongEdits(
      title: title,
      artist: _artistController.text.trim(),
      visibility: _visibility,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Lied bearbeiten'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _titleController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Titel',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _artistController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Autor / Interpret',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<SongVisibility>(
                value: _visibility,
                decoration: const InputDecoration(
                  labelText: 'Sichtbarkeit',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: SongVisibility.public,
                    child: Text('Alle'),
                  ),
                  DropdownMenuItem(
                    value: SongVisibility.friends,
                    child: Text('Freunde'),
                  ),
                  DropdownMenuItem(
                    value: SongVisibility.private,
                    child: Text('Privat (nur Admins)'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _visibility = value);
                },
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Speichern'),
        ),
      ],
    );
  }
}

class _SongEdits {
  const _SongEdits({
    required this.title,
    required this.artist,
    required this.visibility,
  });

  final String title;
  final String artist;
  final SongVisibility visibility;
}
