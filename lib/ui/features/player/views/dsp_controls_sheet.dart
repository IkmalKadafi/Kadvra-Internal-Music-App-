import 'package:material_ui/material_ui.dart';
import 'package:kadvra/domain/models/dsp_settings.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';

class DspControlsSheet extends StatelessWidget {
  const DspControlsSheet({super.key, required this.viewModel});

  final PlayerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) {
            final dsp = viewModel.dspSettings;
            final pitchLabel = dsp.pitchSemitones > 0
                ? '+${dsp.pitchSemitones} st'
                : '${dsp.pitchSemitones} st';

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Tempo & Pitch',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: viewModel.resetDsp,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tempo'),
                    Text(
                      '${dsp.tempo.toStringAsFixed(2)}x',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Semantics(
                  label: 'Tempo pemutaran',
                  child: Slider(
                    value: dsp.tempo,
                    min: DspSettings.minTempo,
                    max: DspSettings.maxTempo,
                    divisions: 15, // (1.50 - 0.75) / 0.05 = 15
                    label: '${dsp.tempo.toStringAsFixed(2)}x',
                    semanticFormatterCallback: (val) =>
                        '${val.toStringAsFixed(2)}x',
                    onChanged: viewModel.setTempo,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Pitch'),
                    Text(
                      pitchLabel,
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Semantics(
                  label: 'Nada (pitch)',
                  child: Slider(
                    value: dsp.pitchSemitones.toDouble(),
                    min: DspSettings.minPitchSemitones.toDouble(),
                    max: DspSettings.maxPitchSemitones.toDouble(),
                    divisions: 12,
                    label: pitchLabel,
                    semanticFormatterCallback: (val) {
                      final r = val.round();
                      return r > 0 ? '+$r semitone' : '$r semitone';
                    },
                    onChanged: (v) => viewModel.setPitchSemitones(v.round()),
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
