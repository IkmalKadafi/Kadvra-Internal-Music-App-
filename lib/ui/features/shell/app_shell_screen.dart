import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/core/widgets/mini_player_bar.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';
import 'package:kadvra/ui/features/home/views/home_screen.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/library/views/library_screen.dart';
import 'package:kadvra/ui/features/library/views/settings_screen.dart';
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

  void _selectTab(int idx) {
    setState(() => _selectedIndex = idx);
    if (idx == 0) widget.homeViewModel.refresh();
    if (idx == 2) widget.libraryViewModel.refresh();
    if (idx == 3) widget.settingsViewModel.load();
  }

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
      backgroundColor: KadvraTheme.obsidianBackground,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            viewModel: widget.homeViewModel,
            onPlayTrack: _playTrack,
            onOpenSearch: () => _selectTab(1),
            onSelectCategory: (category) {
              _selectTab(1);
              widget.searchViewModel.search(category);
            },
          ),
          SearchScreen(
            viewModel: widget.searchViewModel,
            importViewModel: widget.importViewModel,
            onImportComplete: () => widget.libraryViewModel.refresh(),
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
            onOpenSettings: () => _selectTab(3),
          ),
          SettingsScreen(viewModel: widget.settingsViewModel),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayerBar(
            viewModel: widget.playerViewModel,
            onTap: _openNowPlaying,
          ),
          _KadvraBottomNavBar(
            selectedIndex: _selectedIndex,
            onSelect: _selectTab,
          ),
        ],
      ),
    );
  }
}

class _KadvraBottomNavBar extends StatelessWidget {
  const _KadvraBottomNavBar({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const List<({String label, IconData icon, IconData activeIcon})>
  _items = [
    (label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home_rounded),
    (
      label: 'Search',
      icon: Icons.search_outlined,
      activeIcon: Icons.search_rounded,
    ),
    (
      label: 'Library',
      icon: Icons.library_music_outlined,
      activeIcon: Icons.library_music_rounded,
    ),
    (
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: KadvraTheme.navBackground,
        border: Border(top: BorderSide(color: Color(0xFF1F222A))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: List.generate(_items.length, (i) {
              final item = _items[i];
              final selected = i == selectedIndex;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: item.label,
                  child: InkWell(
                    onTap: () => onSelect(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          selected ? item.activeIcon : item.icon,
                          size: 22,
                          color: selected
                              ? Colors.white
                              : KadvraTheme.textMuted,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: selected
                                ? Colors.white
                                : KadvraTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected
                                ? KadvraTheme.acidLime
                                : Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
