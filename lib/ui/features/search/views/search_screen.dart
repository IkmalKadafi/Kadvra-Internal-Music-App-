import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/search/view_models/search_view_model.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.viewModel,
    required this.onPlayTrack,
    required this.onEnqueueTrack,
    required this.onDownloadTrack,
  });

  final SearchViewModel viewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;
  final void Function(Track track) onEnqueueTrack;
  final void Function(Track track) onDownloadTrack;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: widget.viewModel.search,
                  decoration: InputDecoration(
                    labelText: 'Cari lagu',
                    hintText: 'Cari judul, artis, atau album...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Cari',
                      onPressed: () =>
                          widget.viewModel.search(_controller.text),
                      icon: const Icon(Icons.arrow_forward_rounded),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF171920),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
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
                    if (vm.results.isEmpty) {
                      return Center(
                        child: Text(
                          vm.lastQuery.isEmpty
                              ? 'Ketik judul lagu atau artis untuk mulai mencari.'
                              : 'Tidak ditemukan hasil untuk "${vm.lastQuery}".',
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
                            style: TextStyle(color: scheme.onSurfaceVariant),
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
    );
  }
}
