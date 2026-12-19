import 'package:material_ui/material_ui.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({
    super.key,
    required this.viewModel,
    required this.onTap,
  });

  final PlayerViewModel viewModel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final track = viewModel.currentTrack;
        if (track == null) return const SizedBox.shrink();

        final scheme = Theme.of(context).colorScheme;
        final totalMs = viewModel.duration.inMilliseconds;
        final progress = totalMs > 0
            ? (viewModel.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0;

        return Material(
          key: const Key('mini_player_bar'),
          color: const Color(0xFF171A23),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 2,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        label:
                            'Sedang diputar: ${track.title} oleh ${track.artist}. Ketuk untuk membuka pemutar penuh.',
                        child: InkWell(
                          onTap: onTap,
                          borderRadius: BorderRadius.circular(10),
                          child: ExcludeSemantics(
                            child: Row(
                              children: [
                                TrackArtwork(
                                  artworkUrl: track.artworkUrl,
                                  size: 44,
                                  borderRadius: 8,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      Text(
                                        track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: viewModel.isPlaying ? 'Jeda' : 'Putar',
                      onPressed: viewModel.togglePlayPause,
                      icon: Icon(
                        viewModel.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Lagu berikutnya',
                      onPressed: viewModel.skipToNext,
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
