import 'package:material_ui/material_ui.dart';
import 'package:kadvra/data/services/lrc_parser.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';

class BilingualLyricsSheet extends StatefulWidget {
  const BilingualLyricsSheet({super.key, required this.viewModel});

  final PlayerViewModel viewModel;

  @override
  State<BilingualLyricsSheet> createState() => _BilingualLyricsSheetState();
}

class _BilingualLyricsSheetState extends State<BilingualLyricsSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.viewModel.lyrics == null) {
        widget.viewModel.loadLyricsForCurrentTrack(
          confirmModelDownload: _showDownloadModelDialog,
        );
      }
    });
  }

  Future<bool> _showDownloadModelDialog(String sourceLang) async {
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Unduh Paket Terjemahan?'),
        content: Text(
          'Lirik terdeteksi dalam bahasa "$sourceLang". Untuk menerjemahkan lirik ke Bahasa Indonesia secara offline (on-device), Kadvra perlu mengunduh model bahasa ML Kit sekitar 30 MB.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Lirik Asli Saja'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Unduh & Terjemahkan'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  String _fmt(Duration? d) {
    if (d == null) return '--:--';
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: ListenableBuilder(
            listenable: widget.viewModel,
            builder: (context, _) {
              final vm = widget.viewModel;
              final lyrics = vm.lyrics;
              final activeIdx = lyrics != null
                  ? LrcParser.findActiveIndex(lyrics.originalLines, vm.position)
                  : -1;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lirik Dwibahasa',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (lyrics != null && lyrics.isFromCache)
                        const Chip(
                          label: Text('Offline'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.flag_outlined, size: 16),
                        label: Text('A: ${_fmt(vm.abLoop.pointA)}'),
                        onPressed: vm.setLoopA,
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.flag_rounded, size: 16),
                        label: Text('B: ${_fmt(vm.abLoop.pointB)}'),
                        onPressed: vm.setLoopB,
                      ),
                      if (vm.abLoop.pointA != null || vm.abLoop.pointB != null)
                        ActionChip(
                          avatar: const Icon(Icons.clear_rounded, size: 16),
                          label: const Text('Clear Loop'),
                          onPressed: vm.clearLoop,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: vm.isLoadingLyrics
                        ? const Center(child: CircularProgressIndicator())
                        : (lyrics == null || lyrics.originalLines.isEmpty)
                        ? Center(
                            child: Text(
                              'Lirik tersinkronisasi belum ditemukan di LRCLIB.',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          )
                        : ListView.builder(
                            itemCount: lyrics.originalLines.length,
                            itemBuilder: (context, index) {
                              final line = lyrics.originalLines[index];
                              final translated =
                                  index < lyrics.translatedLines.length
                                  ? lyrics.translatedLines[index].text
                                  : null;
                              final isCurrent = index == activeIdx;

                              return MergeSemantics(
                                child: Semantics(
                                  button: true,
                                  selected: isCurrent,
                                  hint: 'Ketuk untuk lompat ke lirik ini',
                                  child: InkWell(
                                    onTap: () => vm.seek(line.timestamp),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                        horizontal: 8,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            line.text,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: isCurrent
                                                      ? FontWeight.w700
                                                      : FontWeight.w400,
                                                  color: isCurrent
                                                      ? scheme.primary
                                                      : scheme.onSurface,
                                                ),
                                          ),
                                          if (translated != null &&
                                              translated.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              translated,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    color: isCurrent
                                                        ? scheme.onSurface
                                                        : scheme
                                                              .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
