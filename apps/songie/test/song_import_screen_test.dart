import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:songie/data/song.dart';
import 'package:songie/data/song_access.dart';
import 'package:songie/data/song_repository.dart';
import 'package:songie/screens/song_import_screen.dart';
import 'package:songie/settings/songie_settings.dart';

class _SongRepository implements SongRepository {
  String? savedTitle;
  String? savedArtist;
  String? savedSource;

  @override
  Future<void> createSong({
    required String title,
    required String artist,
    required String key,
    required String chordPro,
    required bool published,
    required SongVisibility visibility,
  }) async {
    savedTitle = title;
    savedArtist = artist;
    savedSource = chordPro;
  }

  @override
  Future<void> updateSong({
    required String id,
    required String title,
    required String artist,
    required SongVisibility visibility,
  }) async {
    throw UnimplementedError('updateSong is not used by this test.');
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
    throw UnimplementedError('deleteSong is not used by this test.');
  }

  @override
  Stream<List<SongieSong>> watchPublishedSongs({
    required SongCatalogAccess access,
  }) =>
      const Stream.empty();
}

void main() {
  testWidgets('previews and saves pasted lyrics on a phone', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final settings = await SongieSettings.load();
    final repository = _SongRepository();

    await tester.pumpWidget(MaterialApp(
      home: SongImportScreen(settings: settings, songRepository: repository),
    ));

    await tester.enterText(
        find.widgetWithText(TextField, 'Liedtitel'), 'My song');
    await tester.enterText(
        find.widgetWithText(TextField, 'Interpret'), 'My artist');
    final editor = find.widgetWithText(TextField, 'Liedtext');
    await tester.enterText(editor,
        'C      G\nHello there\nA longer line that should remain aligned when viewed on a phone');
    await tester.pump();
    expect(tester.widget<TextField>(editor).style?.fontFamily, 'monospace');
    expect(tester.getSize(editor).width, greaterThan(390));

    final previewButton = find.text('Vorschau');
    await tester.ensureVisible(previewButton);
    await tester.tap(previewButton);
    await tester.pumpAndSettle();
    expect(find.text('My song'), findsWidgets);
    expect(find.text('Hello there'), findsOneWidget);

    final titleField = find.widgetWithText(TextField, 'Liedtitel');
    await tester.ensureVisible(titleField);
    await tester.enterText(titleField, 'Updated song');
    await tester.pump();
    expect(find.byIcon(Icons.library_add_check), findsNothing);
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(previewButton);
    await tester.pumpAndSettle();
    await tester.tap(previewButton);
    await tester.pumpAndSettle();

    final saveButton = find.byIcon(Icons.library_add_check);
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(repository.savedTitle, 'Updated song');
    expect(repository.savedArtist, 'My artist');
    expect(repository.savedSource, contains('[C]Hello t[G]here'));
    expect(tester.takeException(), isNull);
  });
}
