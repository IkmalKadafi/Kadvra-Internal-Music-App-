import 'package:material_ui/material_ui.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/data/services/lrc_parser.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/core/widgets/kadvra_brand_logo.dart';
import 'package:kadvra/ui/core/widgets/track_artwork.dart';
import 'package:kadvra/ui/core/widgets/waveform_seek_bar.dart';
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

  static const List<(String, VersionType)> _versionSegments = [
    ('Studio', VersionType.studio),
    ('Live', VersionType.live),
    ('Acoustic', VersionType.acoustic),
    ('Slowed', VersionType.remixCover),
  ];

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
      if (mounted && _lastArtworkUrl == url) {
        setState(() => _dynamicScheme = scheme);
      }
    });
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _openVersions() {
    widget.viewModel.loadVersionsForCurrentTrack();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => VersionsSheet(viewModel: widget.viewModel),
    );
  }

  void _openDsp() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DspControlsSheet(viewModel: widget.viewModel),
    );
  }

  void _openLyrics() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => BilingualLyricsSheet(viewModel: widget.viewModel),
    );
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
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                activeScheme.primaryContainer.withValues(alpha: 0.22),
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

                final activeVersionType =
                    vm.activeVersion?.versionType ?? VersionType.studio;
                final lyrics = vm.lyrics;
                final activeIdx = lyrics != null
                    ? LrcParser.findActiveIndex(
                        lyrics.originalLines,
                        vm.position,
                      )
                    : -1;
                final previewIdx = activeIdx >= 0 ? activeIdx : 0;
                final previewOrig =
                    (lyrics != null && lyrics.originalLines.isNotEmpty)
                    ? lyrics.originalLines[previewIdx].text
                    : null;
                final previewTrans =
                    (lyrics != null &&
                        previewIdx < lyrics.translatedLines.length &&
                        lyrics.translatedLines[previewIdx].text.isNotEmpty)
                    ? lyrics.translatedLines[previewIdx].text
                    : null;

                final isCachedOrSaved =
                    track.isPermanentDownload || track.hasLocalFile;
                final formatBadge =
                    (track.localFilePath != null &&
                        track.localFilePath!.toLowerCase().endsWith('.opus'))
                    ? '.opus'
                    : '.m4a';

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final artByWidth = constraints.maxWidth * 0.48;
                    final artByHeight = constraints.maxHeight * 0.24;
                    final artSize =
                        (artByWidth < artByHeight ? artByWidth : artByHeight)
                            .clamp(92.0, 210.0);

                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                          child: Column(
                            children: [
                              // Top Header
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Tutup pemutar',
                                    onPressed: () =>
                                        Navigator.of(context).maybePop(),
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const KadvraBrandLogo(
                                          label: 'NOW PLAYING',
                                          compact: true,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          isCachedOrSaved
                                              ? 'OFFLINE • CACHED'
                                              : 'STREAM • JIT',
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            letterSpacing: 1.2,
                                            fontWeight: FontWeight.w600,
                                            color: KadvraTheme.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Queue',
                                    onPressed: () => showModalBottomSheet<void>(
                                      context: context,
                                      showDragHandle: true,
                                      isScrollControlled: true,
                                      builder: (_) => QueueSheet(viewModel: vm),
                                    ),
                                    icon: const Icon(Icons.more_vert_rounded),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Artwork
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.45,
                                      ),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: TrackArtwork(
                                  artworkUrl: track.artworkUrl,
                                  size: artSize,
                                  borderRadius: 14,
                                ),
                              ),
                              const SizedBox(height: 14),

                              // Title + Artist + Format/Versions trigger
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
                                          style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFFF3F4F6),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          vm.activeVersion != null
                                              ? '${track.artist} • ${vm.activeVersion!.versionType.label}'
                                              : track.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: KadvraTheme.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: _openVersions,
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            formatBadge,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: KadvraTheme.textMuted,
                                            ),
                                          ),
                                          const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 16,
                                            color: KadvraTheme.textMuted,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // 4-Segment Version Bar + compact Versions button
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: KadvraTheme.surfaceCard,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: KadvraTheme.borderSubtle,
                                  ),
                                ),
                                child: Row(
                                  children: _versionSegments.map((entry) {
                                    final selected =
                                        activeVersionType == entry.$2;
                                    return Expanded(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: _openVersions,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? const Color(0xFF2B2F3A)
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            entry.$1,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: selected
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                              color: selected
                                                  ? Colors.white
                                                  : KadvraTheme.textMuted,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Waveform Seek Bar
                              WaveformSeekBar(
                                trackId: track.id,
                                position: vm.position,
                                duration: vm.duration,
                                loopStart: vm.abLoop.pointA,
                                loopEnd: vm.abLoop.pointB,
                                height: 34,
                                onSeek: vm.seek,
                              ),
                              const SizedBox(height: 6),

                              // Time + [A⇄B] LOOP Controls
                              Row(
                                children: [
                                  Text(
                                    '${_formatDuration(vm.position)} / ${_formatDuration(vm.duration)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: KadvraTheme.textMuted,
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      foregroundColor: vm.abLoop.pointA != null
                                          ? KadvraTheme.acidLime
                                          : KadvraTheme.textMuted,
                                    ),
                                    onPressed: vm.setLoopA,
                                    child: Text(
                                      vm.abLoop.pointA != null
                                          ? 'A ${_formatDuration(vm.abLoop.pointA!)}'
                                          : 'Set A',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      foregroundColor: vm.abLoop.pointB != null
                                          ? KadvraTheme.acidLime
                                          : KadvraTheme.textMuted,
                                    ),
                                    onPressed: () {
                                      final ok = vm.setLoopB();
                                      if (!ok && context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Atur Titik A terlebih dahulu dan pastikan Titik B setelah A',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    child: Text(
                                      vm.abLoop.pointB != null
                                          ? 'B ${_formatDuration(vm.abLoop.pointB!)}'
                                          : 'Set B',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (vm.abLoop.pointA != null ||
                                      vm.abLoop.pointB != null)
                                    IconButton(
                                      tooltip: 'Clear Loop',
                                      visualDensity: VisualDensity.compact,
                                      iconSize: 16,
                                      onPressed: vm.clearLoop,
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        color: KadvraTheme.acidLime,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Dual DSP Pill Row (Tempo / Pitch) + Quick Triggers
                              Row(
                                children: [
                                  Expanded(
                                    child: _DspPillButton(
                                      icon: Icons.speed_rounded,
                                      label:
                                          'Tempo: ${vm.dspSettings.tempo.toStringAsFixed(2)}x',
                                      onTap: _openDsp,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _DspPillButton(
                                      icon: Icons.graphic_eq_rounded,
                                      label:
                                          'Pitch: ${vm.dspSettings.pitchSemitones}st',
                                      onTap: _openDsp,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Compact Action Labels Row keeping Versions / DSP / Lyrics discoverable
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      foregroundColor: const Color(0xFFD1D5DB),
                                    ),
                                    onPressed: _openVersions,
                                    icon: const Icon(
                                      Icons.layers_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Versions',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      foregroundColor: const Color(0xFFD1D5DB),
                                    ),
                                    onPressed: _openDsp,
                                    icon: const Icon(
                                      Icons.tune_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'DSP',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      foregroundColor: KadvraTheme.acidLime,
                                    ),
                                    onPressed: _openLyrics,
                                    icon: const Icon(
                                      Icons.lyrics_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Lyrics',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Inline Bilingual Lyrics Preview Card
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: _openLyrics,
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: KadvraTheme.surfaceCard,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: KadvraTheme.borderSubtle,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'LYRICS (${(lyrics?.sourceLang ?? 'EN').toUpperCase()} • ID)',
                                        style: KadvraTheme.sectionHeaderStyle
                                            .copyWith(fontSize: 10),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        previewOrig ??
                                            'Ketuk untuk memuat lirik sinkron dwibahasa (LRCLIB + ML Kit)',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xFFE5E7EB),
                                        ),
                                      ),
                                      if (previewTrans != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          previewTrans,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color: KadvraTheme.acidLime,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Transport Controls (White Circular Play/Pause)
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
                                            ? KadvraTheme.acidLime
                                            : KadvraTheme.textMuted,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Skip Previous',
                                    iconSize: 30,
                                    onPressed: vm.skipToPrevious,
                                    icon: const Icon(
                                      Icons.skip_previous_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor:
                                          KadvraTheme.obsidianBackground,
                                      shape: const CircleBorder(),
                                      padding: const EdgeInsets.all(15),
                                    ),
                                    onPressed: vm.togglePlayPause,
                                    child: Icon(
                                      vm.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 28,
                                      semanticLabel: vm.isPlaying
                                          ? 'Pause'
                                          : 'Play',
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Skip Next',
                                    iconSize: 30,
                                    onPressed: vm.skipToNext,
                                    icon: const Icon(
                                      Icons.skip_next_rounded,
                                      color: Colors.white,
                                    ),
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
                                          ? KadvraTheme.acidLime
                                          : KadvraTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Bottom Offline Footer CTA
                              TextButton.icon(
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
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Icon(
                                        track.isPermanentDownload
                                            ? Icons.check_rounded
                                            : Icons.download_rounded,
                                        size: 16,
                                        color: KadvraTheme.acidLime,
                                      ),
                                label: Text(
                                  track.isPermanentDownload
                                      ? 'Cached Offline • Save Open File'
                                      : 'Save Open File ($formatBadge)',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: KadvraTheme.textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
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

class _DspPillButton extends StatelessWidget {
  const _DspPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: KadvraTheme.surfaceCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: KadvraTheme.borderSubtle),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: KadvraTheme.textMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFE5E7EB),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
