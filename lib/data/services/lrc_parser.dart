import 'package:kadvra/domain/models/synced_lyrics.dart';

class LrcParser {
  const LrcParser._();

  static final RegExp _timestampPattern = RegExp(
    r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]',
  );

  static List<LrcLine> parse(String rawLrc) {
    final parsed = <LrcLine>[];
    final rows = rawLrc.split(RegExp(r'\r?\n'));

    for (final row in rows) {
      final matches = _timestampPattern.allMatches(row).toList();
      if (matches.isEmpty) continue;

      final text = row.replaceAll(_timestampPattern, '').trim();
      for (final m in matches) {
        final min = int.parse(m.group(1)!);
        final sec = int.parse(m.group(2)!);
        final fracRaw = m.group(3);
        var millis = 0;
        if (fracRaw != null) {
          millis = int.parse(fracRaw.padRight(3, '0').substring(0, 3));
        }
        parsed.add(
          LrcLine(
            timestamp: Duration(
              minutes: min,
              seconds: sec,
              milliseconds: millis,
            ),
            text: text,
          ),
        );
      }
    }

    parsed.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return parsed;
  }

  static int findActiveIndex(List<LrcLine> lines, Duration position) {
    if (lines.isEmpty) return -1;
    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].timestamp <= position) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  static String format(List<LrcLine> lines) {
    final buf = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final minutes = line.timestamp.inMinutes.toString().padLeft(2, '0');
      final seconds = (line.timestamp.inSeconds % 60).toString().padLeft(
        2,
        '0',
      );
      final centis = ((line.timestamp.inMilliseconds % 1000) ~/ 10)
          .toString()
          .padLeft(2, '0');
      if (i > 0) buf.writeln();
      buf.write('[$minutes:$seconds.$centis]${line.text}');
    }
    return buf.toString();
  }
}
