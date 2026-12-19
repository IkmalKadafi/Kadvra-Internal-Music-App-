import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/core/widgets/kadvra_brand_logo.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.viewModel,
    required this.onPlayTrack,
    required this.onOpenSearch,
    this.onSelectCategory,
  });

  final HomeViewModel viewModel;
  final void Function(Track track, List<Track> queue) onPlayTrack;
  final VoidCallback onOpenSearch;
  final ValueChanged<String>? onSelectCategory;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const List<String> _quickCategories = [
    'Studio',
    'Live',
    'Acoustic',
    'Slowed',
  ];

  @override
  void initState() {
    super.initState();
    widget.viewModel.refresh();
  }

  String _formatGb(int bytes) {
    final gb = bytes / (1024 * 1024 * 1024);
    return '${gb.toStringAsFixed(1)} GB';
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
                final ratio = vm.cacheQuotaBytes > 0
                    ? (vm.totalCacheBytes / vm.cacheQuotaBytes).clamp(0.0, 1.0)
                    : 0.0;
                final topList = vm.offlineTracks.isNotEmpty
                    ? vm.offlineTracks
                    : vm.mostPlayed;

                return RefreshIndicator(
                  onRefresh: vm.refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
                    children: [
                      // Brand Header + Compact Cache Meter
                      Row(
                        children: [
                          const KadvraBrandLogo(),
                          const Spacer(),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${_formatGb(vm.totalCacheBytes)} / ${_formatGb(vm.cacheQuotaBytes)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: KadvraTheme.textMuted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 5),
                              SizedBox(
                                width: 88,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 3,
                                    backgroundColor: const Color(0xFF282C36),
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                          KadvraTheme.acidLime,
                                        ),
                                    semanticsLabel: 'Penggunaan cache LRU',
                                    semanticsValue: '${(ratio * 100).round()}%',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // RECENTLY PLAYED
                      const _SectionHeader('RECENTLY PLAYED'),
                      const SizedBox(height: 12),
                      if (vm.isLoading && vm.recentlyPlayed.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (vm.recentlyPlayed.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: KadvraTheme.surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: KadvraTheme.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Belum ada riwayat putar',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFF3F4F6),
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Arsitektur on-device tanpa biaya server (Rp 0). Cari lagu dan putar instan atau simpan offline.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: KadvraTheme.textMuted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: widget.onOpenSearch,
                                icon: const Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                ),
                                label: const Text('Cari Lagu'),
                              ),
                            ],
                          ),
                        )
                      else
                        SizedBox(
                          height: 146,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: vm.recentlyPlayed.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final track = vm.recentlyPlayed[index];
                              return Semantics(
                                button: true,
                                label:
                                    'Putar ${track.title} oleh ${track.artist}',
                                child: InkWell(
                                  onTap: () => widget.onPlayTrack(
                                    track,
                                    vm.recentlyPlayed,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 100,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TrackArtwork(
                                          artworkUrl: track.artworkUrl,
                                          size: 100,
                                          borderRadius: 10,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          track.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            height: 1.2,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFFE5E7EB),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 22),

                      // TOP CACHED (OFFLINE)
                      if (topList.isNotEmpty) ...[
                        _SectionHeader(
                          vm.offlineTracks.isNotEmpty
                              ? 'TOP CACHED (OFFLINE)'
                              : 'SERING DIPUTAR',
                        ),
                        const SizedBox(height: 10),
                        ...List.generate(topList.take(5).length, (index) {
                          final track = topList[index];
                          return _RankedTrackTile(
                            rank: index + 1,
                            track: track,
                            onTap: () => widget.onPlayTrack(track, topList),
                          );
                        }),
                        const SizedBox(height: 22),
                      ],

                      // QUICK CATEGORIES
                      const _SectionHeader('QUICK CATEGORIES'),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _quickCategories.map((cat) {
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              if (widget.onSelectCategory != null) {
                                widget.onSelectCategory!(cat);
                              } else {
                                widget.onOpenSearch();
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: KadvraTheme.surfaceCard,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: KadvraTheme.borderSubtle,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFFE5E7EB),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(text, style: KadvraTheme.sectionHeaderStyle),
    );
  }
}

class _RankedTrackTile extends StatelessWidget {
  const _RankedTrackTile({
    required this.rank,
    required this.track,
    required this.onTap,
  });

  final int rank;
  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$rank',
                style: const TextStyle(
                  fontSize: 13,
                  color: KadvraTheme.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            TrackArtwork(
              artworkUrl: track.artworkUrl,
              size: 46,
              borderRadius: 8,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFF3F4F6),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: KadvraTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: KadvraTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: KadvraTheme.borderSubtle),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (track.hasLocalFile) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: KadvraTheme.acidLime,
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Offline',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFD1D5DB),
                      ),
                    ),
                  ] else
                    Text(
                      '${track.playCount}x',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: KadvraTheme.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
