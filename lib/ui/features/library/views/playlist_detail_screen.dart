import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/playlist.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.playlist,
    required this.viewModel,
    required this.onPlayTrack,
  });

  final Playlist playlist;
  final LibraryViewModel viewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  late Future<List<Track>> _tracksFuture;

  @override
  void initState() {
    super.initState();
    _tracksFuture = widget.viewModel.getPlaylistTracks(widget.playlist.id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.playlist.name)),
      body: FutureBuilder<List<Track>>(
        future: _tracksFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final tracks = snapshot.data ?? const [];
          if (tracks.isEmpty) {
            return Center(
              child: Text(
                'Belum ada lagu di playlist ini.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 100),
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              return ListTile(
                leading: TrackArtwork(artworkUrl: track.artworkUrl, size: 46),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => widget.onPlayTrack(track, tracks),
              );
            },
          );
        },
      ),
    );
  }
}
