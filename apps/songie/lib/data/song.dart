import 'package:chordpro/chordpro.dart';

import 'song_access.dart';

/// A song in the shared Songie catalog.
class SongieSong {
  const SongieSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.key,
    required this.source,
    required this.document,
    this.visibility = SongVisibility.friends,
  });

  factory SongieSong.fromChordPro({
    required String id,
    required String source,
  }) {
    final document = const ChordProParser().parse(source);
    return SongieSong(
      id: id,
      title: document.title ?? 'Ohne Titel',
      artist: document.artist ?? '',
      key: document.key ?? '',
      source: source,
      document: document,
    );
  }

  factory SongieSong.fromFirestore({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final source = data['chordPro'];
    if (source is! String || source.trim().isEmpty) {
      throw FormatException('Das Lied $id enthält keine gültige ChordPro-Quelle.');
    }

    final parsed = const ChordProParser().parse(source);
    final title = data['title'];
    final artist = data['artist'];
    final key = data['key'];

    return SongieSong(
      id: id,
      title: title is String && title.trim().isNotEmpty
          ? title.trim()
          : parsed.title ?? 'Untitled song',
      artist: artist is String ? artist : parsed.artist ?? '',
      key: key is String ? key : parsed.key ?? '',
      source: source,
      document: parsed,
      visibility: SongVisibility.fromValue(data['visibility']),
    );
  }

  final String id;
  final String title;
  final String artist;
  final String key;
  final SongVisibility visibility;

  /// Original ChordPro source; never rewrite it just to change display settings.
  final String source;

  /// Parsed representation consumed by the song reader.
  final ChordProSong document;
}
