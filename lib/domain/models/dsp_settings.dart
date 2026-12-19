import 'dart:math' as math;

class DspSettings {
  const DspSettings({
    this.tempo = 1.0,
    this.pitchSemitones = 0,
  });

  static const double minTempo = 0.75;
  static const double maxTempo = 1.50;
  static const double tempoStep = 0.05;
  static const int minPitchSemitones = -6;
  static const int maxPitchSemitones = 6;

  static const DspSettings flat = DspSettings();

  final double tempo;
  final int pitchSemitones;

  /// Converts semitone offset to playback pitch factor using 2^(semitones / 12).
  double get pitchFactor => math.pow(2.0, pitchSemitones / 12.0).toDouble();

  bool get isFlat => (tempo - 1.0).abs() < 0.001 && pitchSemitones == 0;

  static double normalizeTempo(double raw) {
    final clamped = raw.clamp(minTempo, maxTempo);
    final snapped = (clamped / tempoStep).round() * tempoStep;
    return double.parse(snapped.toStringAsFixed(2));
  }

  static int normalizePitch(int raw) =>
      raw.clamp(minPitchSemitones, maxPitchSemitones);

  DspSettings copyWith({
    double? tempo,
    int? pitchSemitones,
  }) {
    return DspSettings(
      tempo: tempo != null ? normalizeTempo(tempo) : this.tempo,
      pitchSemitones: pitchSemitones != null
          ? normalizePitch(pitchSemitones)
          : this.pitchSemitones,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DspSettings &&
            runtimeType == other.runtimeType &&
            (tempo - other.tempo).abs() < 0.0001 &&
            pitchSemitones == other.pitchSemitones;
  }

  @override
  int get hashCode => Object.hash(tempo.toStringAsFixed(2), pitchSemitones);
}
