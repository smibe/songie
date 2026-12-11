import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songie/data/song.dart';
import 'package:songie/data/song_access.dart';
import 'package:songie/data/song_repository.dart';
import 'package:songie/screens/song_management_screen.dart';

void main() {
  testWidgets(
    'admins can edit a song and change its visibility',
    (tester) async {
    final song = SongieSong.fromChordPro(
      id: 'song-1',
      source: '{title: Alter Titel}\n{artist: Alter Autor}\n[C]Liedtext\n',
    );
    final repository = _FakeSongRepository([song]);

    await tester.pumpWidget(
      MaterialApp(
        home: SongManagementScreen(songRepository: repository),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.requestedAccess, SongCatalogAccess.admin);
    expect(find.text('Alter Titel'), findsOneWidget);
    expect(find.text('Alter Autor · Freunde'), findsOneWidget);

    await tester.tap(find.byTooltip('Lied bearbeiten'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'Neuer Titel');
    await tester.enterText(fields.at(2), 'Neuer Autor');

    await tester.tap(find.byType(DropdownButtonFormField<SongVisibility>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alle').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(repository.updatedId, 'song-1');
    expect(repository.updatedTitle, 'Neuer Titel');
    expect(repository.updatedArtist, 'Neuer Autor');
    expect(repository.updatedVisibility, SongVisibility.public);
  });

  testWidgets('admins can delete a song after confirmation', (tester) async {
    final song = SongieSong.fromChordPro(
      id: 'song-2',
      source: '{title: Zu löschen}\n{artist: Interpret}\n[C]Liedtext\n',
    );
    final repository = _FakeSongRepository([song]);

    await tester.pumpWidget(
      MaterialApp(
        home: SongManagementScreen(songRepository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Lied löschen'));
    await tester.pumpAndSettle();
    expect(find.text('Lied löschen?'), findsOneWidget);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    expect(repository.deletedId, 'song-2');
  });
}

class _FakeSongRepository implements SongRepository {
  _FakeSongRepository(this.songs);

  final List<SongieSong> songs;
  SongCatalogAccess? requestedAccess;
  String? updatedId;
  String? updatedTitle;
  String? updatedArtist;
  SongVisibility? updatedVisibility;
  String? deletedId;

  @override
  Stream<List<SongieSong>> watchPublishedSongs({
    required SongCatalogAccess access,
  }) {
    requestedAccess = access;
    return Stream.value(songs);
  }

  @override
  Future<void> createSong({
    required String title,
    required String artist,
    required String key,
    required String chordPro,
    required bool published,
    required SongVisibility visibility,
  }) async {}

  @override
  Future<void> updateSong({
    required String id,
    required String title,
    required String artist,
    required SongVisibility visibility,
  }) async {
    updatedId = id;
    updatedTitle = title;
    updatedArtist = artist;
    updatedVisibility = visibility;
  }

  @override
  Stream<Map<String, SongPreference>> watchMySongPreferences({
    required String uid,
  }) =>
      Stream.value(const {});

  @override
  Future<void> setMySongRating({
    required String uid,
    required String songId,
    required int? rating,
  }) async {}

  @override
  Future<void> setMySongTransposition({
    required String uid,
    required String songId,
    required int semitones,
  }) async {}

  @override
  Future<void> setMySongHidden({
    required String uid,
    required String songId,
    required bool hidden,
  }) async {}

  @override
  Future<void> deleteSong({required String id}) async {
    deletedId = id;
  }
}
