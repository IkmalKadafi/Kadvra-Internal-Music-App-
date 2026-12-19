import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';

class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key, required this.viewModel});

  final PlayerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) {
            final queue = viewModel.queue;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Antrean Putar (${queue.length})',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (queue.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Antrean kosong.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ReorderableListView.builder(
                      shrinkWrap: true,
                      itemCount: queue.length,
                      onReorderItem: viewModel.reorderQueue,
                      itemBuilder: (context, index) {
                        final track = queue[index];
                        final isCurrent = index == viewModel.currentIndex;
                        return ListTile(
                          key: ValueKey('queue_${track.id}_$index'),
                          selected: isCurrent,
                          leading: TrackArtwork(
                            artworkUrl: track.artworkUrl,
                            size: 40,
                            borderRadius: 6,
                          ),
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
                          trailing: Semantics(
                            label: 'Geser untuk mengurutkan ${track.title}',
                            customSemanticsActions: {
                              if (index > 0)
                                const CustomSemanticsAction(
                                  label: 'Geser ke atas',
                                ): () =>
                                    viewModel.reorderQueue(index, index - 1),
                              if (index < queue.length - 1)
                                const CustomSemanticsAction(
                                  label: 'Geser ke bawah',
                                ): () =>
                                    viewModel.reorderQueue(index, index + 1),
                            },
                            child: ReorderableDragStartListener(
                              index: index,
                              child: const SizedBox(
                                width: 48,
                                height: 48,
                                child: Center(
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                            ),
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            viewModel.playTrack(track, queue: queue);
                          },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
