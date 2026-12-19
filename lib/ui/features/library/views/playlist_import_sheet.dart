import 'package:material_ui/material_ui.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';

class PlaylistImportSheet extends StatefulWidget {
  const PlaylistImportSheet({
    super.key,
    required this.viewModel,
    required this.onImportComplete,
    this.initialInput,
  });

  final PlaylistImportViewModel viewModel;
  final VoidCallback onImportComplete;
  final String? initialInput;

  @override
  State<PlaylistImportSheet> createState() => _PlaylistImportSheetState();
}

class _PlaylistImportSheetState extends State<PlaylistImportSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _inputController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initial = widget.initialInput;
    if (initial != null && initial.trim().isNotEmpty) {
      _inputController.text = initial.trim();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final vm = widget.viewModel;
            final progress = vm.progress;
            final summary = vm.lastSummary;

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Import Playlist',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tempel URL playlist publik YouTube atau daftar teks berformat "Judul - Artis" per baris.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Nama Playlist (opsional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('import_input_field'),
                    controller: _inputController,
                    maxLines: 5,
                    minLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Daftar lagu atau URL playlist YouTube',
                      hintText:
                          'Yellow - Coldplay\nFix You - Coldplay\natau https://www.youtube.com/playlist?list=...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (vm.isImporting && progress != null) ...[
                    LinearProgressIndicator(
                      value: progress.fraction,
                      semanticsLabel: 'Progres impor playlist',
                      semanticsValue: '${(progress.fraction * 100).round()}%',
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Text(
                        '${progress.completed}/${progress.total} • ${progress.currentItemLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (summary != null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              container: true,
                              liveRegion: true,
                              child: Text(
                                '${summary.matchedCount} berhasil, ${summary.failedQueries.length} gagal dicocokkan',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (summary.failedQueries.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Gagal: ${summary.failedQueries.join(', ')}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (vm.errorMessage != null) ...[
                    Text(
                      vm.errorMessage!,
                      style: TextStyle(color: scheme.error),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: vm.isImporting
                          ? null
                          : () async {
                              final result = await vm.startImport(
                                playlistName: _nameController.text,
                                rawInput: _inputController.text,
                              );
                              if (result != null) {
                                widget.onImportComplete();
                              }
                            },
                      child: Text(
                        vm.isImporting ? 'Mengimpor...' : 'Mulai Impor',
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
