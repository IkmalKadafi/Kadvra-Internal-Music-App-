import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.viewModel,
    required this.onPlayTrack,
    required this.onOpenSearch,
  });

  final HomeViewModel viewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;
  final VoidCallback onOpenSearch;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Kadvra',
          style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.4),
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.viewModel,
        builder: (context, _) {
          final vm = widget.viewModel;
          if (vm.isLoading && vm.recentlyPlayed.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (vm.recentlyPlayed.isEmpty &&
              vm.mostPlayed.isEmpty &&
              vm.offlineTracks.isEmpty) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: 56,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Mulai Putar Musik Pribadi Anda',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tanpa server, tanpa langganan (Rp 0). Cari lagu lewat iTunes Catalog dan dengarkan secara offline maupun streaming JIT.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: widget.onOpenSearch,
                        icon: const Icon(Icons.search_rounded),
                        label: const Text('Cari Lagu'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    if (vm.recentlyPlayed.isNotEmpty) ...[
                      _SectionTitle('Baru Diputar'),
                      const SizedBox(height: 8),
                      ...vm.recentlyPlayed.map(
                        (t) => _TrackRowTile(
                          track: t,
                          onTap: () => widget.onPlayTrack(t, vm.recentlyPlayed),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (vm.mostPlayed.isNotEmpty) ...[
                      _SectionTitle('Sering Diputar'),
                      const SizedBox(height: 8),
                      ...vm.mostPlayed.map(
                        (t) => _TrackRowTile(
                          track: t,
                          trailingLabel: '${t.playCount}x',
                          onTap: () => widget.onPlayTrack(t, vm.mostPlayed),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (vm.offlineTracks.isNotEmpty) ...[
                      _SectionTitle('Tersedia Offline'),
                      const SizedBox(height: 8),
                      ...vm.offlineTracks.map(
                        (t) => _TrackRowTile(
                          track: t,
                          trailingIcon: t.isPermanentDownload
                              ? Icons.download_done_rounded
                              : Icons.bolt_rounded,
                          onTap: () => widget.onPlayTrack(t, vm.offlineTracks),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _TrackRowTile extends StatelessWidget {
  const _TrackRowTile({
    required this.track,
    required this.onTap,
    this.trailingLabel,
    this.trailingIcon,
  });

  final Track track;
  final VoidCallback onTap;
  final String? trailingLabel;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: TrackArtwork(artworkUrl: track.artworkUrl, size: 48),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        track.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: trailingIcon != null
          ? Icon(trailingIcon, size: 18, color: scheme.primary)
          : (trailingLabel != null
                ? Text(
                    trailingLabel!,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  )
                : null),
      onTap: onTap,
    );
  }
}
