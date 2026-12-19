import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/widgets/mini_player_bar.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';
import 'package:kadvra/ui/features/home/views/home_screen.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/library/views/library_screen.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';
import 'package:kadvra/ui/features/player/views/now_playing_screen.dart';
import 'package:kadvra/ui/features/search/view_models/search_view_model.dart';
import 'package:kadvra/ui/features/search/views/search_screen.dart';

class AppShellScreen extends StatefulWidget {
  const AppShellScreen({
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
  State<AppShellScreen> createState() => _AppShellScreenState();
}

class _AppShellScreenState extends State<AppShellScreen> {
  int _selectedIndex = 0;

  void _playTrack(Track track, List<Track> queue) {
    widget.playerViewModel.playTrack(track, queue: queue).then((_) {
      widget.homeViewModel.refresh();
    });
  }

  void _openNowPlaying() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NowPlayingScreen(viewModel: widget.playerViewModel),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            viewModel: widget.homeViewModel,
            onPlayTrack: _playTrack,
            onOpenSearch: () => setState(() => _selectedIndex = 1),
          ),
          SearchScreen(
            viewModel: widget.searchViewModel,
            onPlayTrack: _playTrack,
            onEnqueueTrack: widget.playerViewModel.addToQueue,
            onDownloadTrack: (track) async {
              String? saved;
              if (widget.onDownloadTrack != null) {
                saved = await widget.onDownloadTrack!(track);
              }
              await widget.libraryViewModel.refresh();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    saved != null
                        ? 'Tersimpan di Music/Kadvra'
                        : 'Gagal mengunduh lagu',
                  ),
                ),
              );
            },
          ),
          LibraryScreen(
            viewModel: widget.libraryViewModel,
            importViewModel: widget.importViewModel,
            settingsViewModel: widget.settingsViewModel,
            onPlayTrack: _playTrack,
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayerBar(
            viewModel: widget.playerViewModel,
            onTap: _openNowPlaying,
          ),
          NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) {
              setState(() => _selectedIndex = idx);
              if (idx == 0) widget.homeViewModel.refresh();
              if (idx == 2) widget.libraryViewModel.refresh();
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_outlined),
                selectedIcon: Icon(Icons.search_rounded),
                label: 'Search',
              ),
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music_rounded),
                label: 'Library',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
