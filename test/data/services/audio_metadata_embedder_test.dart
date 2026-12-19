import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/services/audio_metadata_embedder.dart';

Uint8List _mp4Box(String type, List<int> payload) {
  final total = 8 + payload.length;
  final out = BytesBuilder(copy: false);
  final hdr = ByteData(8)
    ..setUint32(0, total, Endian.big)
    ..setUint8(4, type.codeUnitAt(0))
    ..setUint8(5, type.codeUnitAt(1))
    ..setUint8(6, type.codeUnitAt(2))
    ..setUint8(7, type.codeUnitAt(3));
  out.add(hdr.buffer.asUint8List());
  out.add(payload);
  return out.toBytes();
}

Uint8List _buildMinimalM4aWithStco({required List<int> mdatPayload}) {
  final ftyp = _mp4Box('ftyp', utf8.encode('M4A \x00\x00\x00\x00isom'));
  // Placeholder stco with 1 chunk offset we'll patch once moov size is known.
  List<int> buildMoov(int chunkOffset) {
    final stcoData = ByteData(12)
      ..setUint32(0, 0, Endian.big) // version+flags
      ..setUint32(4, 1, Endian.big) // entry_count = 1
      ..setUint32(8, chunkOffset, Endian.big);
    final stco = _mp4Box('stco', stcoData.buffer.asUint8List());
    final stbl = _mp4Box('stbl', stco);
    final minf = _mp4Box('minf', stbl);
    final mdia = _mp4Box('mdia', minf);
    final trak = _mp4Box('trak', mdia);
    return _mp4Box('moov', trak);
  }

  final roughMoov = buildMoov(0);
  final mdatDataOffset = ftyp.length + roughMoov.length + 8;
  final moov = buildMoov(mdatDataOffset);
  final mdat = _mp4Box('mdat', mdatPayload);

  return (BytesBuilder(copy: false)
        ..add(ftyp)
        ..add(moov)
        ..add(mdat))
      .toBytes();
}

int? _findFirstStcoOffset(Uint8List bytes) {
  for (var i = 0; i <= bytes.length - 16; i++) {
    if (bytes[i] == 0x73 &&
        bytes[i + 1] == 0x74 &&
        bytes[i + 2] == 0x63 &&
        bytes[i + 3] == 0x6f) {
      return ByteData.sublistView(
        bytes,
        i + 12,
        i + 16,
      ).getUint32(0, Endian.big);
    }
  }
  return null;
}

int _indexOfBytes(Uint8List haystack, List<int> needle) {
  outer:
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}

void main() {
  const embedder = AudioMetadataEmbedder();

  group('AudioMetadataEmbedder', () {
    test(
      'embeds title, artist, album, and JPEG cover art into .m4a and shifts stco offsets',
      () {
        final originalMdat = List<int>.generate(32, (i) => i + 1);
        final input = _buildMinimalM4aWithStco(mdatPayload: originalMdat);
        final oldOffset = _findFirstStcoOffset(input)!;
        final fakeJpeg = Uint8List.fromList([
          0xFF,
          0xD8,
          0xFF,
          0xE0,
          0x11,
          0x22,
          0xFF,
          0xD9,
        ]);

        final output = embedder.embedMetadata(
          audioBytes: input,
          container: 'm4a',
          title: 'Nectar',
          artist: 'Joji',
          album: 'Nectar LP',
          coverArtBytes: fakeJpeg,
          coverArtMime: 'image/jpeg',
        );

        final growth = output.length - input.length;
        expect(growth, greaterThan(0));

        // Verify stco chunk offset was adjusted by exact moov growth.
        final newOffset = _findFirstStcoOffset(output)!;
        expect(newOffset, oldOffset + growth);
        expect(
          output.sublist(newOffset, newOffset + originalMdat.length),
          originalMdat,
        );

        // Verify embedded metadata strings and cover art exist inside output.
        expect(_indexOfBytes(output, utf8.encode('udta')), greaterThan(0));
        expect(_indexOfBytes(output, utf8.encode('ilst')), greaterThan(0));
        expect(_indexOfBytes(output, utf8.encode('Nectar')), greaterThan(0));
        expect(_indexOfBytes(output, utf8.encode('Joji')), greaterThan(0));
        expect(_indexOfBytes(output, utf8.encode('Nectar LP')), greaterThan(0));
        expect(_indexOfBytes(output, fakeJpeg), greaterThan(0));
      },
    );

    test(
      'embeds VorbisComment tags and cover art picture into Ogg Opus stream',
      () {
        // Minimal two-page Ogg Opus stream: page 0 = OpusHead, page 1 = OpusTags
        Uint8List oggPage(int seq, List<int> body) {
          final hdr = BytesBuilder(copy: false)
            ..add(utf8.encode('OggS'))
            ..addByte(0) // version
            ..addByte(seq == 0 ? 0x02 : 0x00) // BOS on first page
            ..add(List<int>.filled(8, 0)) // granule
            ..add([1, 2, 3, 4]) // serial
            ..add(
              (ByteData(
                4,
              )..setUint32(0, seq, Endian.little)).buffer.asUint8List(),
            )
            ..add([0, 0, 0, 0]) // CRC placeholder
            ..addByte(1) // 1 segment
            ..addByte(body.length)
            ..add(body);
          return hdr.toBytes();
        }

        final opusHead = utf8.encode('OpusHead') + List<int>.filled(11, 0);
        final vendor = utf8.encode('kadvra-test');
        final opusTagsBody =
            (BytesBuilder(copy: false)
                  ..add(utf8.encode('OpusTags'))
                  ..add(
                    (ByteData(4)..setUint32(0, vendor.length, Endian.little))
                        .buffer
                        .asUint8List(),
                  )
                  ..add(vendor)
                  ..add(List<int>.filled(4, 0))) // 0 comments
                .toBytes();
        final audioPage = oggPage(2, List<int>.filled(16, 0xAA));
        final input =
            (BytesBuilder(copy: false)
                  ..add(oggPage(0, opusHead))
                  ..add(oggPage(1, opusTagsBody))
                  ..add(audioPage))
                .toBytes();

        final cover = Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]);
        final output = embedder.embedMetadata(
          audioBytes: input,
          container: 'opus',
          title: 'Sanctuary',
          artist: 'Joji',
          album: 'BALLADS',
          coverArtBytes: cover,
          coverArtMime: 'image/png',
        );

        expect(
          _indexOfBytes(output, utf8.encode('TITLE=Sanctuary')),
          greaterThan(0),
        );
        expect(
          _indexOfBytes(output, utf8.encode('ARTIST=Joji')),
          greaterThan(0),
        );
        expect(
          _indexOfBytes(output, utf8.encode('ALBUM=BALLADS')),
          greaterThan(0),
        );
        expect(
          _indexOfBytes(output, utf8.encode('METADATA_BLOCK_PICTURE=')),
          greaterThan(0),
        );
        // Audio payload page remains intact at end.
        expect(output.sublist(output.length - 16), List<int>.filled(16, 0xAA));
      },
    );
  });
}
