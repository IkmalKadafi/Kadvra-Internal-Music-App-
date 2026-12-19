import 'package:material_ui/material_ui.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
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

        final totalMs = viewModel.duration.inMilliseconds;
        final progress = totalMs > 0
            ? (viewModel.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0;

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Container(
            key: const Key('mini_player_bar'),
            decoration: BoxDecoration(
              color: const Color(0xFF181A20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: KadvraTheme.borderSubtle),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 2,
                    backgroundColor: const Color(0xFF282C36),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      KadvraTheme.acidLime,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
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
                            borderRadius: BorderRadius.circular(8),
                            child: ExcludeSemantics(
                              child: Row(
                                children: [
                                  TrackArtwork(
                                    artworkUrl: track.artworkUrl,
                                    size: 38,
                                    borderRadius: 6,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: track.title,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFFF3F4F6),
                                            ),
                                          ),
                                          TextSpan(
                                            text: '  •  ${track.artist}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: KadvraTheme.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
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
                        visualDensity: VisualDensity.compact,
                        onPressed: viewModel.togglePlayPause,
                        icon: Icon(
                          viewModel.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Lagu berikutnya',
                        visualDensity: VisualDensity.compact,
                        onPressed: viewModel.skipToNext,
                        icon: const Icon(
                          Icons.skip_next_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
