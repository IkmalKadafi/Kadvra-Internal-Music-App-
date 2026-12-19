import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';
import 'package:kadvra/ui/features/search/view_models/search_view_model.dart';
import 'package:kadvra/ui/features/shell/app_shell_screen.dart';

class KadvraApp extends StatelessWidget {
  const KadvraApp({
    super.key,
    required this.playerViewModel,
    required this.homeViewModel,
    required this.searchViewModel,
    required this.libraryViewModel,
    required this.importViewModel,
    required this.settingsViewModel,
    this.onDownloadTrack,
  });

  final PlayerViewModel playerViewModel;
  final HomeViewModel homeViewModel;
  final SearchViewModel searchViewModel;
  final LibraryViewModel libraryViewModel;
  final PlaylistImportViewModel importViewModel;
  final SettingsViewModel settingsViewModel;
  final Future<String?> Function(Track track)? onDownloadTrack;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kadvra',
      debugShowCheckedModeBanner: false,
      theme: KadvraTheme.buildTheme(),
      home: AppShellScreen(
        playerViewModel: playerViewModel,
        homeViewModel: homeViewModel,
        searchViewModel: searchViewModel,
        libraryViewModel: libraryViewModel,
        importViewModel: importViewModel,
        settingsViewModel: settingsViewModel,
        onDownloadTrack: onDownloadTrack,
      ),
    );
  }
}
