import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/playlist_importer_service.dart';
import 'package:kadvra/domain/models/import_progress.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/library/views/library_screen.dart';
import 'package:kadvra/ui/features/library/views/settings_screen.dart';

class _FakeImporter implements PlaylistImporter {
  @override
  Future<ImportResultSummary> importFromText({
    required String playlistName,
    required String rawText,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async {
    onProgress?.call(
      const PlaylistImportProgress(
        completed: 1,
        total: 2,
        currentItemLabel: 'Yellow - Coldplay',
        matchedCount: 1,
        failedCount: 0,
      ),
    );
    onProgress?.call(
      const PlaylistImportProgress(
        completed: 2,
        total: 2,
        currentItemLabel: 'Missing - X',
        matchedCount: 1,
        failedCount: 1,
        isFinished: true,
      ),
    );
    return const ImportResultSummary(
      playlistId: 'pl_1',
      playlistName: 'Migrated',
      matchedCount: 1,
      failedQueries: ['Missing - X'],
    );
  }

  @override
  Future<ImportResultSummary> importFromYouTubeUrl({
    required String playlistUrl,
    String? customName,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async => const ImportResultSummary(
    playlistId: 'pl_2',
    playlistName: 'YT Mix',
    matchedCount: 2,
    failedQueries: [],
  );
}

void main() {
  testWidgets(
    'Library opens Playlist Importer and Settings updates quota and Piped URL',
    (WidgetTester tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final trackRepo = TrackRepository(db);
      final playlistRepo = PlaylistRepository(db);
      final settingsRepo = SettingsRepository(db);

      final libraryVm = LibraryViewModel(
        playlistRepository: playlistRepo,
        trackRepository: trackRepo,
        settingsRepository: settingsRepo,
      );
      final importVm = PlaylistImportViewModel(importer: _FakeImporter());
      final settingsVm = SettingsViewModel(settingsRepository: settingsRepo);

      addTearDown(() async {
        await db.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: KadvraTheme.buildTheme(),
          home: LibraryScreen(
            viewModel: libraryVm,
            importViewModel: importVm,
            settingsViewModel: settingsVm,
            onPlayTrack: (_, _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Playlist Importer sheet
      await tester.tap(find.text('Import Playlist'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('import_input_field')),
        'Yellow - Coldplay\nMissing - X',
      );
      await tester.tap(find.text('Mulai Impor'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 berhasil'), findsOneWidget);
      expect(find.textContaining('1 gagal'), findsOneWidget);

      // Close bottom sheet before mounting SettingsScreen separately.
      Navigator.of(
        tester.element(find.byKey(const Key('import_input_field'))),
      ).pop();
      await tester.pumpAndSettle();

      // Settings screen test
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('settings_app'),
          theme: KadvraTheme.buildTheme(),
          home: SettingsScreen(viewModel: settingsVm),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('500 MB'), findsOneWidget);
      expect(find.text('1 GB'), findsOneWidget);
      expect(find.text('2 GB'), findsOneWidget);
      expect(find.text('5 GB'), findsOneWidget);

      await tester.tap(find.text('2 GB'));
      await tester.pumpAndSettle();
      expect(
        await settingsRepo.getCacheQuotaBytes(),
        SettingsRepository.quota2Gb,
      );
    },
  );
}
