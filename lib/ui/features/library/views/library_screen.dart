import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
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
  });

  final LibraryViewModel viewModel;
  final PlaylistImportViewModel importViewModel;
  final SettingsViewModel settingsViewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.refresh();
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: 'Pengaturan',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SettingsScreen(viewModel: widget.settingsViewModel),
              ),
            ),
            icon: const Icon(Icons.settings_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: ListenableBuilder(
            listenable: widget.viewModel,
            builder: (context, _) {
              final vm = widget.viewModel;
              final usedRatio = vm.cacheQuotaBytes > 0
                  ? (vm.totalCacheBytes / vm.cacheQuotaBytes).clamp(0.0, 1.0)
                  : 0.0;

              return RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Smart Auto-Cache (LRU)',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: usedRatio,
                              semanticsLabel: 'Penggunaan cache LRU',
                              semanticsValue: '${(usedRatio * 100).round()}%',
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_formatBytes(vm.totalCacheBytes)} dari ${_formatBytes(vm.cacheQuotaBytes)} terpakai',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        isScrollControlled: true,
                        builder: (_) => PlaylistImportSheet(
                          viewModel: widget.importViewModel,
                          onImportComplete: vm.refresh,
                        ),
                      ),
                      icon: const Icon(Icons.playlist_add_rounded),
                      label: const Text('Import Playlist'),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Playlists (${vm.playlists.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (vm.playlists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Belum ada playlist lokal. Gunakan Import Playlist untuk memigrasikan daftar lagu.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    else
                      ...vm.playlists.map(
                        (pl) => ListTile(
                          leading: const Icon(Icons.queue_music_rounded),
                          title: Text(pl.name),
                          subtitle: Text('${pl.trackCount} lagu'),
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
                      ),
                    const SizedBox(height: 20),
                    Text(
                      'Unduhan Permanen (${vm.permanentDownloads.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (vm.permanentDownloads.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'File permanen disimpan non-DRM ke folder Music/Kadvra.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    else
                      ...vm.permanentDownloads.map(
                        (t) => ListTile(
                          leading: TrackArtwork(
                            artworkUrl: t.artworkUrl,
                            size: 46,
                          ),
                          title: Text(t.title),
                          subtitle: Text(t.artist),
                          trailing: Icon(
                            Icons.download_done_rounded,
                            color: scheme.primary,
                          ),
                          onTap: () =>
                              widget.onPlayTrack(t, vm.permanentDownloads),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
