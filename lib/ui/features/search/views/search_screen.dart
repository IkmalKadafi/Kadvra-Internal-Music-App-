import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/views/playlist_import_sheet.dart';
import 'package:kadvra/ui/features/search/view_models/search_view_model.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.viewModel,
    required this.onPlayTrack,
    required this.onEnqueueTrack,
    required this.onDownloadTrack,
    this.importViewModel,
    this.onImportComplete,
  });

  final SearchViewModel viewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;
  final void Function(Track track) onEnqueueTrack;
  final void Function(Track track) onDownloadTrack;
  final PlaylistImportViewModel? importViewModel;
  final VoidCallback? onImportComplete;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();

  static const List<({String label, String query})> _browseVersions = [
    (label: 'Studio\nSessions', query: 'studio official audio'),
    (label: 'Live\nBootlegs', query: 'live session'),
    (label: 'Acoustic &\nUnplugged', query: 'acoustic unplugged'),
    (label: 'Slowed +\nReverb', query: 'slowed reverb'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes;
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _openImportSheet({String? prefill}) {
    final importVm = widget.importViewModel;
    if (importVm == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => PlaylistImportSheet(
        viewModel: importVm,
        initialInput: prefill,
        onImportComplete: widget.onImportComplete ?? () {},
      ),
    );
  }

  void _handleSubmit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    if (PlaylistImportViewModel.isYouTubePlaylistUrl(trimmed) &&
        widget.importViewModel != null) {
      _openImportSheet(prefill: trimmed);
      return;
    }
    widget.viewModel.search(trimmed);
  }

  void _runQuery(String q) {
    _controller.text = q;
    _controller.selection = TextSelection.collapsed(offset: q.length);
    widget.viewModel.search(q);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: KadvraTheme.obsidianBackground,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _handleSubmit,
                    decoration: InputDecoration(
                      labelText: 'Cari lagu',
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                      hintText: 'Search tracks, artists, or paste link...',
                      hintStyle: const TextStyle(
                        color: KadvraTheme.textMuted,
                        fontSize: 13.5,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: KadvraTheme.textMuted,
                      ),
                      suffixIcon: ListenableBuilder(
                        listenable: _controller,
                        builder: (context, _) {
                          if (_controller.text.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: () {
                              _controller.clear();
                              widget.viewModel.clearSearch();
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          );
                        },
                      ),
                      filled: true,
                      fillColor: KadvraTheme.surfaceCard,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: KadvraTheme.borderSubtle,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: KadvraTheme.acidLime,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: widget.viewModel,
                    builder: (context, _) {
                      final vm = widget.viewModel;
                      if (vm.isSearching) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (vm.errorMessage != null) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Semantics(
                              container: true,
                              liveRegion: true,
                              child: Text(
                                'Gagal mencari lagu: ${vm.errorMessage}',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: scheme.error),
                              ),
                            ),
                          ),
                        );
                      }

                      // Default mockup 02 — SEARCH & IMPORT layout
                      if (vm.lastQuery.isEmpty && vm.results.isEmpty) {
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          children: [
                            if (widget.importViewModel != null) ...[
                              Semantics(
                                header: true,
                                child: const Text(
                                  'IMPORT PLAYLIST',
                                  style: KadvraTheme.sectionHeaderStyle,
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 46,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF2B2F39),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      side: const BorderSide(
                                        color: Color(0xFF3A3F4B),
                                      ),
                                    ),
                                  ),
                                  onPressed: _openImportSheet,
                                  icon: const Icon(Icons.add_rounded, size: 19),
                                  label: const Text(
                                    'Import YouTube / Text Playlist',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                            ],
                            Semantics(
                              header: true,
                              child: const Text(
                                'BROWSE VERSIONS',
                                style: KadvraTheme.sectionHeaderStyle,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 2.0,
                              children: _browseVersions.map((item) {
                                return InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _runQuery(item.query),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    alignment: Alignment.centerLeft,
                                    decoration: BoxDecoration(
                                      color: KadvraTheme.surfaceCard,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: KadvraTheme.borderSubtle,
                                      ),
                                    ),
                                    child: Text(
                                      item.label,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        height: 1.25,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFF3F4F6),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            if (vm.recentSearches.isNotEmpty) ...[
                              const SizedBox(height: 24),
                              Semantics(
                                header: true,
                                child: const Text(
                                  'RECENT SEARCHES',
                                  style: KadvraTheme.sectionHeaderStyle,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ...List.generate(vm.recentSearches.length, (i) {
                                final q = vm.recentSearches[i];
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        q,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFFE5E7EB),
                                        ),
                                      ),
                                      trailing: const Icon(
                                        Icons.north_west_rounded,
                                        size: 16,
                                        color: KadvraTheme.textMuted,
                                      ),
                                      onTap: () => _runQuery(q),
                                    ),
                                    const Divider(),
                                  ],
                                );
                              }),
                            ],
                          ],
                        );
                      }

                      if (vm.results.isEmpty) {
                        return Center(
                          child: Text(
                            'Tidak ditemukan hasil untuk "${vm.lastQuery}".',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.only(bottom: 100),
                        itemCount: vm.results.length,
                        itemBuilder: (context, index) {
                          final track = vm.results[index];
                          return ListTile(
                            leading: TrackArtwork(
                              artworkUrl: track.artworkUrl,
                              size: 48,
                            ),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${track.artist} • ${_formatDuration(track.duration)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: KadvraTheme.textMuted,
                              ),
                            ),
                            onTap: () => widget.onPlayTrack(track, vm.results),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Opsi lagu ${track.title}',
                              onSelected: (value) {
                                if (value == 'queue') {
                                  widget.onEnqueueTrack(track);
                                } else if (value == 'download') {
                                  widget.onDownloadTrack(track);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'queue',
                                  child: Text('Tambah ke Antrean'),
                                ),
                                PopupMenuItem(
                                  value: 'download',
                                  child: Text('Unduh Permanen'),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
