import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/library/views/playlist_detail_screen.dart';
import 'package:kadvra/ui/features/library/views/playlist_import_sheet.dart';
import 'package:kadvra/ui/features/library/views/settings_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.viewModel,
    required this.importViewModel,
    required this.settingsViewModel,
    required this.onPlayTrack,
    this.onOpenSettings,
  });

  final LibraryViewModel viewModel;
  final PlaylistImportViewModel importViewModel;
  final SettingsViewModel settingsViewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;
  final VoidCallback? onOpenSettings;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _selectedSegment = 0; // 0 = All, 1 = Offline Only, 2 = Playlists

  static const List<String> _segments = ['All', 'Offline Only', 'Playlists'];

  @override
  void initState() {
    super.initState();
    widget.viewModel.refresh();
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _openManageSettings() {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(viewModel: widget.settingsViewModel),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KadvraTheme.obsidianBackground,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: ListenableBuilder(
              listenable: widget.viewModel,
              builder: (context, _) {
                final vm = widget.viewModel;
                final allOffline = [
                  ...vm.permanentDownloads,
                  ...vm.cachedTracks,
                ];
                final usedRatio = vm.cacheQuotaBytes > 0
                    ? (vm.totalCacheBytes / vm.cacheQuotaBytes).clamp(0.0, 1.0)
                    : 0.0;

                return RefreshIndicator(
                  onRefresh: vm.refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
                    children: [
                      // Header
                      Row(
                        children: [
                          const Text(
                            'LIBRARY',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                              color: Color(0xFFF3F4F6),
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              showDragHandle: true,
                              isScrollControlled: true,
                              builder: (_) => PlaylistImportSheet(
                                viewModel: widget.importViewModel,
                                onImportComplete: vm.refresh,
                              ),
                            ),
                            icon: const Icon(
                              Icons.playlist_add_rounded,
                              size: 18,
                            ),
                            label: const Text('Import Playlist'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // 3-Segment Filter Pill
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: KadvraTheme.surfaceCard,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: KadvraTheme.borderSubtle),
                        ),
                        child: Row(
                          children: List.generate(_segments.length, (i) {
                            final selected = _selectedSegment == i;
                            return Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedSegment = i),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFF2B2F3A)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _segments[i],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: selected
                                          ? Colors.white
                                          : KadvraTheme.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // MY PLAYLISTS
                      if (_selectedSegment == 0 || _selectedSegment == 2) ...[
                        Semantics(
                          header: true,
                          child: const Text(
                            'MY PLAYLISTS',
                            style: KadvraTheme.sectionHeaderStyle,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Material(
                          color: KadvraTheme.surfaceCard,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(
                              color: KadvraTheme.borderSubtle,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              _LibraryCollectionTile(
                                icon: Icons.music_note_rounded,
                                title: 'Saved Tracks',
                                subtitle:
                                    '${allOffline.length} tracks • Offline',
                                onTap: () =>
                                    setState(() => _selectedSegment = 1),
                              ),
                              ...vm.playlists.map((pl) {
                                final isYt =
                                    pl.name.toLowerCase().contains('youtube') ||
                                    pl.name.toLowerCase().contains('yt');
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Divider(indent: 68),
                                    _LibraryCollectionTile(
                                      icon: isYt
                                          ? Icons.play_arrow_rounded
                                          : Icons.queue_music_rounded,
                                      title: pl.name,
                                      subtitle: '${pl.trackCount} tracks',
                                      onTap: () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => PlaylistDetailScreen(
                                            playlist: pl,
                                            viewModel: vm,
                                            onPlayTrack: widget.onPlayTrack,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                      ],

                      // OFFLINE CACHE
                      if (_selectedSegment == 0 || _selectedSegment == 1) ...[
                        Semantics(
                          header: true,
                          child: const Text(
                            'OFFLINE CACHE',
                            style: KadvraTheme.sectionHeaderStyle,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: KadvraTheme.surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: KadvraTheme.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Smart Auto-Cache: ${_formatBytes(vm.totalCacheBytes)}',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFF3F4F6),
                                      ),
                                    ),
                                  ),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      side: const BorderSide(
                                        color: KadvraTheme.borderSubtle,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                    ),
                                    onPressed: _openManageSettings,
                                    child: const Text(
                                      'Manage',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: usedRatio,
                                  minHeight: 4,
                                  backgroundColor: const Color(0xFF282C36),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        KadvraTheme.acidLime,
                                      ),
                                  semanticsLabel: 'Penggunaan cache LRU',
                                  semanticsValue:
                                      '${(usedRatio * 100).round()}%',
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(),
                              ),
                              const Text(
                                'Exported Files (.m4a)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFF3F4F6),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${vm.permanentDownloads.length} downloaded files • Music/Kadvra',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: KadvraTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (allOffline.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          ...allOffline.map(
                            (t) => ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              leading: TrackArtwork(
                                artworkUrl: t.artworkUrl,
                                size: 46,
                                borderRadius: 8,
                              ),
                              title: Text(
                                t.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                t.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: KadvraTheme.textMuted,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.check_circle_rounded,
                                size: 18,
                                color: KadvraTheme.acidLime,
                              ),
                              onTap: () => widget.onPlayTrack(t, allOffline),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryCollectionTile extends StatelessWidget {
  const _LibraryCollectionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF23262F),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 20, color: const Color(0xFFD1D5DB)),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Color(0xFFF3F4F6),
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: KadvraTheme.textMuted),
      ),
      onTap: onTap,
    );
  }
}
