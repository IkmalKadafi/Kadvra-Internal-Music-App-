import 'package:material_ui/material_ui.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';
import 'package:kadvra/ui/features/player/views/bilingual_lyrics_sheet.dart';
import 'package:kadvra/ui/features/player/views/dsp_controls_sheet.dart';
import 'package:kadvra/ui/features/player/views/queue_sheet.dart';
import 'package:kadvra/ui/features/player/views/versions_sheet.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key, required this.viewModel});

  final PlayerViewModel viewModel;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  ColorScheme? _dynamicScheme;
  String? _lastArtworkUrl;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_syncPalette);
    _syncPalette();
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_syncPalette);
    super.dispose();
  }

  void _syncPalette() {
    final url = widget.viewModel.currentTrack?.artworkUrl;
    if (url == _lastArtworkUrl) return;
    _lastArtworkUrl = url;
    KadvraTheme.extractDynamicScheme(url).then((scheme) {
      if (mounted) {
        setState(() => _dynamicScheme = scheme);
      }
    });
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final activeScheme = _dynamicScheme ?? baseTheme.colorScheme;

    return Theme(
      data: baseTheme.copyWith(colorScheme: activeScheme),
      child: Scaffold(
        key: const Key('now_playing_screen'),
        backgroundColor: KadvraTheme.obsidianBackground,
        appBar: AppBar(
          title: const Text('Now Playing'),
          actions: [
            IconButton(
              tooltip: 'Queue',
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                builder: (_) => QueueSheet(viewModel: widget.viewModel),
              ),
              icon: const Icon(Icons.queue_music_rounded),
            ),
          ],
        ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                activeScheme.primaryContainer.withValues(alpha: 0.28),
                KadvraTheme.obsidianBackground,
              ],
            ),
          ),
          child: SafeArea(
            child: ListenableBuilder(
              listenable: widget.viewModel,
              builder: (context, _) {
                final vm = widget.viewModel;
                final track = vm.currentTrack;
                if (track == null) {
                  return const Center(
                    child: Text('Belum ada lagu yang sedang diputar.'),
                  );
                }

                final totalMs = vm.duration.inMilliseconds.toDouble();
                final posMs = vm.position.inMilliseconds.toDouble().clamp(
                  0.0,
                  totalMs > 0 ? totalMs : 1.0,
                );

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final artByWidth = constraints.maxWidth * 0.56;
                    final artByHeight = constraints.maxHeight * 0.34;
                    final artSize =
                        (artByWidth < artByHeight ? artByWidth : artByHeight)
                            .clamp(112.0, 260.0);

                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          child: Column(
                            children: [
                              TrackArtwork(
                                artworkUrl: track.artworkUrl,
                                size: artSize,
                                borderRadius: 20,
                              ),
                              const SizedBox(height: 20),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          track.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: baseTheme
                                              .textTheme
                                              .headlineSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          vm.activeVersion != null
                                              ? '${track.artist} • ${vm.activeVersion!.versionType.label}'
                                              : track.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: baseTheme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: activeScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: vm.isDownloading
                                        ? 'Sedang mengunduh lagu'
                                        : (track.isPermanentDownload
                                              ? 'Sudah diunduh offline'
                                              : 'Unduh offline ke Music/Kadvra'),
                                    onPressed: vm.isDownloading
                                        ? null
                                        : () async {
                                            final path = await vm
                                                .downloadCurrentTrackPermanently();
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  path != null
                                                      ? 'Tersimpan di Music/Kadvra'
                                                      : 'Gagal mengunduh lagu',
                                                ),
                                              ),
                                            );
                                          },
                                    icon: vm.isDownloading
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Icon(
                                            track.isPermanentDownload
                                                ? Icons.download_done_rounded
                                                : Icons.download_rounded,
                                            color: track.isPermanentDownload
                                                ? activeScheme.primary
                                                : null,
                                          ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Semantics(
                                label: 'Posisi putar',
                                child: Slider(
                                  value: totalMs > 0 ? posMs : 0.0,
                                  max: totalMs > 0 ? totalMs : 1.0,
                                  semanticFormatterCallback: (val) =>
                                      '${_formatDuration(Duration(milliseconds: val.round()))} dari ${_formatDuration(vm.duration)}',
                                  onChanged: (val) => vm.seek(
                                    Duration(milliseconds: val.round()),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(_formatDuration(vm.position)),
                                    Text(_formatDuration(vm.duration)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Semantics(
                                    toggled: vm.shuffleEnabled,
                                    child: IconButton(
                                      tooltip: vm.shuffleEnabled
                                          ? 'Acak: Aktif'
                                          : 'Acak: Mati',
                                      onPressed: vm.toggleShuffle,
                                      icon: Icon(
                                        Icons.shuffle_rounded,
                                        color: vm.shuffleEnabled
                                            ? activeScheme.primary
                                            : activeScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Skip Previous',
                                    iconSize: 34,
                                    onPressed: vm.skipToPrevious,
                                    icon: const Icon(
                                      Icons.skip_previous_rounded,
                                    ),
                                  ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      shape: const CircleBorder(),
                                      padding: const EdgeInsets.all(18),
                                    ),
                                    onPressed: vm.togglePlayPause,
                                    child: Icon(
                                      vm.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 32,
                                      semanticLabel: vm.isPlaying
                                          ? 'Pause'
                                          : 'Play',
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Skip Next',
                                    iconSize: 34,
                                    onPressed: vm.skipToNext,
                                    icon: const Icon(Icons.skip_next_rounded),
                                  ),
                                  IconButton(
                                    tooltip: switch (vm.repeatMode) {
                                      KadvraRepeatMode.off => 'Ulangi: Mati',
                                      KadvraRepeatMode.all => 'Ulangi: Semua',
                                      KadvraRepeatMode.one =>
                                        'Ulangi: Satu lagu',
                                    },
                                    onPressed: vm.cycleRepeatMode,
                                    icon: Icon(
                                      vm.repeatMode == KadvraRepeatMode.one
                                          ? Icons.repeat_one_rounded
                                          : Icons.repeat_rounded,
                                      color:
                                          vm.repeatMode != KadvraRepeatMode.off
                                          ? activeScheme.primary
                                          : activeScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  OutlinedButton(
                                    onPressed: vm.setLoopA,
                                    child: Text(
                                      vm.abLoop.pointA != null
                                          ? 'A: ${_formatDuration(vm.abLoop.pointA!)}'
                                          : 'Set A',
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: vm.setLoopB,
                                    child: Text(
                                      vm.abLoop.pointB != null
                                          ? 'B: ${_formatDuration(vm.abLoop.pointB!)}'
                                          : 'Set B',
                                    ),
                                  ),
                                  if (vm.abLoop.pointA != null ||
                                      vm.abLoop.pointB != null)
                                    TextButton(
                                      onPressed: vm.clearLoop,
                                      child: const Text('Clear Loop'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: () {
                                      vm.loadVersionsForCurrentTrack();
                                      showModalBottomSheet<void>(
                                        context: context,
                                        showDragHandle: true,
                                        isScrollControlled: true,
                                        builder: (_) =>
                                            VersionsSheet(viewModel: vm),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.layers_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Versions'),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed: () => showModalBottomSheet<void>(
                                      context: context,
                                      showDragHandle: true,
                                      isScrollControlled: true,
                                      builder: (_) =>
                                          DspControlsSheet(viewModel: vm),
                                    ),
                                    icon: const Icon(
                                      Icons.tune_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('DSP'),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed: () => showModalBottomSheet<void>(
                                      context: context,
                                      showDragHandle: true,
                                      isScrollControlled: true,
                                      builder: (_) =>
                                          BilingualLyricsSheet(viewModel: vm),
                                    ),
                                    icon: const Icon(
                                      Icons.lyrics_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Lyrics'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
