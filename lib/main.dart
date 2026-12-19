import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kadvra/app.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/bilingual_lyrics_repository.dart';
import 'package:kadvra/data/repositories/offline_storage_repository.dart';
import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/audio_metadata_embedder.dart';
import 'package:kadvra/data/services/itunes_catalog_service.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/data/services/lrclib_service.dart';
import 'package:kadvra/data/services/mlkit_translation_gateway.dart';
import 'package:kadvra/data/services/piped_api_service.dart';
import 'package:kadvra/data/services/playlist_importer_service.dart';
import 'package:kadvra/data/services/public_music_storage_service.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/data/services/version_finder_service.dart';
import 'package:kadvra/data/services/youtube_stream_source.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';
import 'package:kadvra/ui/features/search/view_models/search_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = AppDatabase();
  final trackRepository = TrackRepository(database);
  final playlistRepository = PlaylistRepository(database);
  final settingsRepository = SettingsRepository(database);

  final itunesCatalog = ItunesCatalogService();
  final youtubeSource = YoutubeExplodeStreamSource();
  final pipedService = PipedApiService();
  final streamResolver = StreamResolverService(
    youtubeSource: youtubeSource,
    pipedService: pipedService,
    settingsRepository: settingsRepository,
    trackRepository: trackRepository,
  );
  final versionFinder = VersionFinderService(youtubeSource: youtubeSource);

  final offlineStorage = OfflineStorageRepository(
    trackRepository: trackRepository,
    settingsRepository: settingsRepository,
    streamResolver: streamResolver,
    metadataEmbedder: const AudioMetadataEmbedder(),
    publicStorageService: AndroidMediaStoreStorageService(),
  );

  final lyricsRepository = BilingualLyricsRepository(
    database: database,
    lrclibService: LrclibService(),
    translationGateway: MlKitLanguageTranslationGateway(),
  );

  final playlistImporter = PlaylistImporterService(
    itunesCatalog: itunesCatalog,
    playlistSource: YoutubeExplodePlaylistSource(),
    trackRepository: trackRepository,
    playlistRepository: playlistRepository,
  );

  final audioHandler = await AudioService.init(
    builder: KadvraAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.kadvra.kadvra.channel.audio',
      androidNotificationChannelName: 'Kadvra Audio Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  final playerViewModel = PlayerViewModel(
    audioEngine: KadvraAudioEngine(audioHandler),
    trackRepository: trackRepository,
    streamResolver: streamResolver,
    offlineHook: offlineStorage,
    versionLookup: versionFinder,
    lyricsLoader: lyricsRepository,
  );
  audioHandler.onSkipToNext = playerViewModel.skipToNext;
  audioHandler.onSkipToPrevious = playerViewModel.skipToPrevious;

  final homeViewModel = HomeViewModel(
    trackRepository: trackRepository,
    settingsRepository: settingsRepository,
  );
  final searchViewModel = SearchViewModel(catalog: itunesCatalog);
  final libraryViewModel = LibraryViewModel(
    playlistRepository: playlistRepository,
    trackRepository: trackRepository,
    settingsRepository: settingsRepository,
  );
  final importViewModel = PlaylistImportViewModel(importer: playlistImporter);
  final settingsViewModel = SettingsViewModel(
    settingsRepository: settingsRepository,
    onQuotaChanged: offlineStorage.enforceCacheQuota,
  );

  runApp(
    KadvraApp(
      playerViewModel: playerViewModel,
      homeViewModel: homeViewModel,
      searchViewModel: searchViewModel,
      libraryViewModel: libraryViewModel,
      importViewModel: importViewModel,
      settingsViewModel: settingsViewModel,
      onDownloadTrack: (track) async {
        try {
          return await offlineStorage.downloadPermanently(track);
        } catch (_) {
          return null;
        }
      },
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    AndroidMediaStoreStorageService.requestRuntimePermissions();
  });
}
