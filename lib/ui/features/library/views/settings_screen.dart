import 'package:material_ui/material_ui.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.viewModel});

  final SettingsViewModel viewModel;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _pipedController = TextEditingController();
  final TextEditingController _uaController = TextEditingController();
  bool _hydrated = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.load().then((_) {
      if (!mounted || _hydrated) return;
      _hydrated = true;
      _pipedController.text = widget.viewModel.pipedInstances.join('\n');
      _uaController.text = widget.viewModel.userAgent;
    });
  }

  @override
  void dispose() {
    _pipedController.dispose();
    _uaController.dispose();
    super.dispose();
  }

  String _quotaLabel(int bytes) {
    if (bytes == SettingsRepository.quota500Mb) return '500 MB';
    if (bytes == SettingsRepository.quota1Gb) return '1 GB';
    if (bytes == SettingsRepository.quota2Gb) return '2 GB';
    if (bytes == SettingsRepository.quota5Gb) return '5 GB';
    return '${(bytes / (1024 * 1024)).round()} MB';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListenableBuilder(
            listenable: widget.viewModel,
            builder: (context, _) {
              final vm = widget.viewModel;
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Kuota Smart Auto-Cache (LRU)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Lagu yang diputar >2 kali akan di-cache otomatis. Eviction LRU tidak pernah menghapus unduhan permanen.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: SettingsRepository.quotaOptions.map((quota) {
                      final selected = vm.cacheQuotaBytes == quota;
                      return ChoiceChip(
                        label: Text(_quotaLabel(quota)),
                        selected: selected,
                        onSelected: (_) => vm.updateCacheQuota(quota),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Daftar Instance Piped API (Fallback)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Satu URL per baris. Digunakan otomatis saat ekstraksi utama youtube_explode_dart gagal.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pipedController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'URL instance Piped API',
                      border: OutlineInputBorder(),
                      hintText: 'https://pipedapi.kavin.rocks',
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'User-Agent Kustom',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _uaController,
                    decoration: const InputDecoration(
                      labelText: 'User-Agent',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      final urls = _pipedController.text
                          .split(RegExp(r'\r?\n'))
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList();
                      await vm.updatePipedInstances(urls);
                      await vm.updateUserAgent(_uaController.text);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Konfigurasi fallback disimpan.'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Pengaturan Jaringan'),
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
