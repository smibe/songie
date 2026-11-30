import 'dart:convert';

import 'package:chordpro/chordpro.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/song.dart';
import '../data/song_access.dart';
import '../data/song_repository.dart';
import '../settings/songie_settings.dart';
import 'song_reader_content.dart';

class SongImportScreen extends StatefulWidget {
  const SongImportScreen({
    required this.settings,
    required this.songRepository,
    super.key,
  });

  final SongieSettings settings;
  final SongRepository songRepository;

  @override
  State<SongImportScreen> createState() => _SongImportScreenState();
}

class _SongImportScreenState extends State<SongImportScreen> {
  static const _maximumSourceBytes = 900000;

  final _textController = TextEditingController();
  final _titleController = TextEditingController();
  final _artistController = TextEditingController();
  SongieSong? _previewSong;
  SongSourceImportResult? _importResult;
  String? _selectedFileName;
  String? _errorMessage;
  bool _isPickingFile = false;
  bool _isSaving = false;
  bool _publishImmediately = true;
  SongSichtbarkeit _visibility = SongSichtbarkeit.friends;

  @override
  void dispose() {
    _textController.dispose();
    _titleController.dispose();
    _artistController.dispose();
    super.dispose();
  }

  void _onMetadataChanged(String _) {
    setState(() {
      _previewSong = null;
      _importResult = null;
      _errorMessage = null;
    });
  }

  void _onTextChanged(String _) {
    setState(() {
      _previewSong = null;
      _importResult = null;
      _errorMessage = null;
      _selectedFileName = null;
    });
  }

  Future<void> _pickFile() async {
    setState(() {
      _isPickingFile = true;
      _errorMessage = null;
    });

    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pro', 'chopro', 'chordpro', 'cho', 'txt'],
        allowMultiple: false,
        withData: true,
      );
      if (!mounted) return;

      if (result == null || result.files.isEmpty) {
        setState(() => _isPickingFile = false);
        return;
      }

      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        throw const FormatException(
          'Die ausgewählte Datei konnte nicht gelesen werden. Bitte versuche es mit einer anderen Datei.',
        );
      }
      if (bytes.length > _maximumSourceBytes) {
        throw const FormatException(
          'Die ausgewählte Datei ist größer als das Importlimit von 900 KB.',
        );
      }

      String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        // Some downloaded chord sheets are saved using a Windows code page.
        // Latin-1 preserves common German characters in those files.
        text = latin1.decode(bytes);
      }
      setState(() {
        _textController.text = text;
        _selectedFileName = file.name;
        _previewSong = null;
        _importResult = null;
        _errorMessage = null;
        _isPickingFile = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isPickingFile = false;
        _errorMessage = 'Die Datei konnte nicht gelesen werden: $error';
      });
    }
  }

  void _createVorschau() {
    FocusScope.of(context).unfocus();

    try {
      if (utf8.encode(_textController.text).length > _maximumSourceBytes) {
        throw const FormatException(
          'Der eingefügte Liedtext ist größer als das Importlimit von 900 KB.',
        );
      }
      final result = SongSourceImporter().importSource(
        _textController.text,
        title: _titleController.text,
        artist: _artistController.text,
      );
      if (utf8.encode(result.source).length > _maximumSourceBytes) {
        throw const FormatException(
          'Das umgewandelte Lied ist größer als das Firestore-Limit von 900 KB.',
        );
      }

      final song = SongieSong.fromChordPro(
        id: 'song-import-preview',
        source: result.source,
      );
      if (song.title.trim().isEmpty || song.title == 'Ohne Titel') {
        throw const FormatException(
          'Es wurde kein Liedtitel gefunden. Bitte prüfe den Titel oder die erste Zeile.',
        );
      }
      if (song.document.sections.isEmpty) {
        throw const FormatException(
          'Im importierten Text wurden weder Liedabschnitte noch Liedtext gefunden.',
        );
      }

      setState(() {
        _importResult = result;
        _previewSong = song;
        _errorMessage = null;
      });
    } catch (error) {
      setState(() {
        _previewSong = null;
        _importResult = null;
        _errorMessage = error.toString().replaceFirst('FormatException: ', '');
      });
    }
  }

  Future<void> _saveSong() async {
    final song = _previewSong;
    if (song == null || _isSaving) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await widget.songRepository.createSong(
        title: song.title,
        artist: song.artist,
        key: song.key,
        chordPro: song.source,
        published: _publishImmediately,
        visibility: _visibility,
      );
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('„${song.title}“ wurde erfolgreich importiert.'),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = _friendlySaveError(error);
      });
    }
  }

  String _friendlySaveError(Object error) {
    final message = error.toString();
    if (message.contains('already exists') ||
        message.contains('already-exists') ||
        message.contains('ALREADY_EXISTS')) {
      return 'Ein Lied mit diesem Titel gibt es bereits. Benenne das Lied um, bevor du es erneut importierst.';
    }
    if (message.contains('permission-denied') ||
        message.contains('PERMISSION_DENIED')) {
      return 'Firestore hat den Import abgelehnt. Prüfe, ob du mit einem aktiven Administratorkonto angemeldet bist.';
    }
    return 'Das Lied konnte nicht gespeichert werden: $message';
  }

  String get _formatLabel {
    return switch (_importResult?.format) {
      SongSourceFormat.chordPro => 'ChordPro',
      SongSourceFormat.alignedText => 'Akkordblatt im Textformat',
      null => '',
    };
  }

  Widget _buildSourceEditor() {
    return TextField(
      controller: _textController,
      minLines: 12,
      maxLines: 22,
      keyboardType: TextInputType.multiline,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
      autocorrect: false,
      enableSuggestions: false,
      readOnly: _isSaving || _isPickingFile,
      onChanged: _onTextChanged,
      decoration: InputDecoration(
        labelText: 'Liedtext',
        hintText: '{title: Mein Lied}\n{artist: Interpret}\n\n'
            'Oder füge ein Text-Akkordblatt mit Akkorden über dem Liedtext ein …',
        alignLabelWithHint: true,
        border: const OutlineInputBorder(),
        suffixIcon: _textController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Text löschen',
                onPressed: _isSaving
                    ? null
                    : () {
                        _textController.clear();
                        setState(() {
                          _selectedFileName = null;
                          _previewSong = null;
                          _importResult = null;
                          _errorMessage = null;
                        });
                      },
                icon: const Icon(Icons.clear),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewSong = _previewSong;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lied importieren'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Füge einen Liedtext ein oder wähle eine Datei aus. Songie erkennt ChordPro '
                      'und unterstützte Textformate mit Akkorden über dem Liedtext automatisch.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Importiere nur Lieder, die du mit der gewählten Sichtbarkeit speichern und teilen darfst.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _titleController,
                      readOnly: _isSaving || _isPickingFile,
                      onChanged: _onMetadataChanged,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Liedtitel',
                        hintText: 'Optional, wenn der Titel nicht im Liedtext steht',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _artistController,
                      readOnly: _isSaving || _isPickingFile,
                      onChanged: _onMetadataChanged,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Interpret',
                        hintText: 'Optional',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, editorConstraints) {
                        final longestLine = _textController.text
                            .split('\n')
                            .map((line) => line.replaceAll('\t', '    ').length)
                            .fold<int>(
                                0,
                                (length, lineLength) =>
                                    lineLength > length ? lineLength : length);
                        final character = TextPainter(
                          text: const TextSpan(
                            text: 'M',
                            style: TextStyle(
                                fontFamily: 'monospace', fontSize: 14),
                          ),
                          textDirection: Directionality.of(context),
                          textScaler: MediaQuery.textScalerOf(context),
                        )..layout();
                        final editorWidth = (longestLine * character.width + 90)
                            .clamp(editorConstraints.maxWidth, 20000.0);
                        character.dispose();
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: editorWidth,
                            child: _buildSourceEditor(),
                          ),
                        );
                      },
                    ),
                    if (_selectedFileName != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.insert_drive_file_outlined,
                              size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedFileName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        OutlinedButton.icon(
                          onPressed:
                              _isPickingFile || _isSaving ? null : _pickFile,
                          icon: _isPickingFile
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.attach_file),
                          label: const Text('Datei auswählen'),
                        ),
                        FilledButton.icon(
                          onPressed: _textController.text.trim().isEmpty ||
                                  _isSaving ||
                                  _isPickingFile
                              ? null
                              : _createVorschau,
                          icon: const Icon(Icons.preview_outlined),
                          label: const Text('Vorschau'),
                        ),
                      ],
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      _ImportMessage(
                        message: _errorMessage!,
                        isError: true,
                      ),
                    ],
                    if (previewSong != null) ...[
                      const SizedBox(height: 28),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Vorschau',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Chip(label: Text(_formatLabel)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: SizedBox(
                          height: constraints.maxWidth < 620 ? 360 : 440,
                          child: SongReaderContent(
                            song: previewSong,
                            settings: widget.settings,
                          ),
                        ),
                      ),
                      if (previewSong.document.warnings.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _ImportMessage(
                          message: previewSong.document.warnings.join('\n'),
                          isError: false,
                        ),
                      ],
                      const SizedBox(height: 20),
                      Text(
                        'Importeinstellungen',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<SongSichtbarkeit>(
                        value: _visibility,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Sichtbarkeit',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: SongSichtbarkeit.friends,
                            child: Text('Freunde'),
                          ),
                          DropdownMenuItem(
                            value: SongSichtbarkeit.public,
                            child: Text('Alle'),
                          ),
                          DropdownMenuItem(
                            value: SongSichtbarkeit.private,
                            child: Text('Privat (nur für Admins)'),
                          ),
                        ],
                        onChanged: _isSaving
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() => _visibility = value);
                                }
                              },
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Sofort veröffentlichen'),
                        subtitle: const Text(
                          'Deaktiviere diese Option, um das Lied als unveröffentlichten Entwurf zu speichern.',
                        ),
                        value: _publishImmediately,
                        onChanged: _isSaving
                            ? null
                            : (value) => setState(
                                  () => _publishImmediately = value,
                                ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _saveSong,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.library_add_check),
                        label: Text(
                          _isSaving ? 'Wird importiert …' : 'Lied importieren',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ImportMessage extends StatelessWidget {
  const _ImportMessage({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError
        ? Theme.of(context).colorScheme.errorContainer
        : Theme.of(context).colorScheme.surfaceContainerHighest;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(message),
    );
  }
}
