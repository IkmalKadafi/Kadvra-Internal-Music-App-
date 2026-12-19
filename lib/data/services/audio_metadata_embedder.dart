import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart non-DRM audio metadata & cover art embedder for `.m4a` (ISO-BMFF)
/// and `.opus` (Ogg VorbisComment / WebM fallback).
class AudioMetadataEmbedder {
  const AudioMetadataEmbedder();

  Uint8List embedMetadata({
    required Uint8List audioBytes,
    required String container,
    required String title,
    required String artist,
    required String album,
    Uint8List? coverArtBytes,
    String coverArtMime = 'image/jpeg',
  }) {
    if (audioBytes.isEmpty) return audioBytes;
    final lower = container.toLowerCase();
    if (lower == 'm4a' || lower == 'mp4' || lower == 'aac') {
      return _embedMp4Metadata(
        audioBytes: audioBytes,
        title: title,
        artist: artist,
        album: album,
        coverArtBytes: coverArtBytes,
        coverArtMime: coverArtMime,
      );
    }
    if (lower == 'opus' || lower == 'ogg') {
      return _embedOggOpusMetadata(
        audioBytes: audioBytes,
        title: title,
        artist: artist,
        album: album,
        coverArtBytes: coverArtBytes,
        coverArtMime: coverArtMime,
      );
    }
    return audioBytes;
  }

  // ---------------------------------------------------------------------------
  // MP4 / M4A (ISO-BMFF) iTunes metadata atoms (moov -> udta -> meta -> ilst)
  // ---------------------------------------------------------------------------

  Uint8List _mp4Box(String type, List<int> payload) {
    final total = 8 + payload.length;
    final out = BytesBuilder(copy: false);
    final header = ByteData(8)
      ..setUint32(0, total, Endian.big)
      ..setUint8(4, type.codeUnitAt(0))
      ..setUint8(5, type.codeUnitAt(1))
      ..setUint8(6, type.codeUnitAt(2))
      ..setUint8(7, type.codeUnitAt(3));
    out.add(header.buffer.asUint8List());
    out.add(payload);
    return out.toBytes();
  }

  Uint8List _textAtom(List<int> atomTypeBytes, String value) {
    final utf8Bytes = utf8.encode(value);
    final dataPayload = BytesBuilder(copy: false)
      ..add(const [0, 0, 0, 1]) // UTF-8 flag
      ..add(const [0, 0, 0, 0]) // locale
      ..add(utf8Bytes);
    final dataBox = _mp4Box('data', dataPayload.toBytes());
    final total = 8 + dataBox.length;
    final header = ByteData(8)
      ..setUint32(0, total, Endian.big)
      ..setUint8(4, atomTypeBytes[0])
      ..setUint8(5, atomTypeBytes[1])
      ..setUint8(6, atomTypeBytes[2])
      ..setUint8(7, atomTypeBytes[3]);
    return (BytesBuilder(copy: false)
          ..add(header.buffer.asUint8List())
          ..add(dataBox))
        .toBytes();
  }

  Uint8List _coverAtom(Uint8List imageBytes, String mime) {
    final flag = mime.toLowerCase().contains('png') ? 14 : 13;
    final dataPayload = BytesBuilder(copy: false)
      ..add([0, 0, 0, flag])
      ..add(const [0, 0, 0, 0])
      ..add(imageBytes);
    return _mp4Box('covr', _mp4Box('data', dataPayload.toBytes()));
  }

  Uint8List _buildUdtaBox({
    required String title,
    required String artist,
    required String album,
    Uint8List? coverArtBytes,
    required String coverArtMime,
  }) {
    final hdlrPayload = BytesBuilder(copy: false)
      ..add(const [0, 0, 0, 0]) // version+flags
      ..add(const [0, 0, 0, 0]) // pre_defined
      ..add(utf8.encode('mdir')) // handler_type
      ..add(utf8.encode('appl')) // reserved[0]
      ..add(List<int>.filled(8, 0)) // reserved[1..2]
      ..addByte(0); // empty name
    final hdlr = _mp4Box('hdlr', hdlrPayload.toBytes());

    final ilstPayload = BytesBuilder(copy: false)
      ..add(_textAtom(const [0xA9, 0x6E, 0x61, 0x6D], title)) // ©nam
      ..add(_textAtom(const [0xA9, 0x41, 0x52, 0x54], artist)) // ©ART
      ..add(_textAtom(const [0xA9, 0x61, 0x6C, 0x62], album)); // ©alb

    if (coverArtBytes != null && coverArtBytes.isNotEmpty) {
      ilstPayload.add(_coverAtom(coverArtBytes, coverArtMime));
    }
    final ilst = _mp4Box('ilst', ilstPayload.toBytes());

    final metaPayload = BytesBuilder(copy: false)
      ..add(const [0, 0, 0, 0]) // fullbox version + flags
      ..add(hdlr)
      ..add(ilst);
    final meta = _mp4Box('meta', metaPayload.toBytes());
    return _mp4Box('udta', meta);
  }

  void _shiftChunkOffsets(Uint8List bytes, int start, int end, int delta) {
    const containers = {'moov', 'trak', 'mdia', 'minf', 'stbl'};
    var offset = start;
    while (offset + 8 <= end) {
      final bd = ByteData.sublistView(bytes, offset, offset + 8);
      var size = bd.getUint32(0, Endian.big);
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      var headerLen = 8;
      if (size == 1 && offset + 16 <= end) {
        size = ByteData.sublistView(
          bytes,
          offset + 8,
          offset + 16,
        ).getUint64(0, Endian.big);
        headerLen = 16;
      } else if (size == 0) {
        size = end - offset;
      }
      if (size < headerLen || offset + size > end) break;

      final payloadStart = offset + headerLen;
      final payloadEnd = offset + size;

      if (type == 'stco' && payloadStart + 8 <= payloadEnd) {
        final count = ByteData.sublistView(
          bytes,
          payloadStart + 4,
          payloadStart + 8,
        ).getUint32(0, Endian.big);
        var entryOff = payloadStart + 8;
        for (var i = 0; i < count && entryOff + 4 <= payloadEnd; i++) {
          final entryBd = ByteData.sublistView(bytes, entryOff, entryOff + 4);
          entryBd.setUint32(
            0,
            entryBd.getUint32(0, Endian.big) + delta,
            Endian.big,
          );
          entryOff += 4;
        }
      } else if (type == 'co64' && payloadStart + 8 <= payloadEnd) {
        final count = ByteData.sublistView(
          bytes,
          payloadStart + 4,
          payloadStart + 8,
        ).getUint32(0, Endian.big);
        var entryOff = payloadStart + 8;
        for (var i = 0; i < count && entryOff + 8 <= payloadEnd; i++) {
          final entryBd = ByteData.sublistView(bytes, entryOff, entryOff + 8);
          entryBd.setUint64(
            0,
            entryBd.getUint64(0, Endian.big) + delta,
            Endian.big,
          );
          entryOff += 8;
        }
      } else if (containers.contains(type)) {
        _shiftChunkOffsets(bytes, payloadStart, payloadEnd, delta);
      }
      offset += size;
    }
  }

  Uint8List _embedMp4Metadata({
    required Uint8List audioBytes,
    required String title,
    required String artist,
    required String album,
    Uint8List? coverArtBytes,
    required String coverArtMime,
  }) {
    var moovStart = -1;
    var moovSize = -1;
    var mdatStart = -1;
    var offset = 0;

    while (offset + 8 <= audioBytes.length) {
      final bd = ByteData.sublistView(audioBytes, offset, offset + 8);
      var size = bd.getUint32(0, Endian.big);
      final type = String.fromCharCodes(
        audioBytes.sublist(offset + 4, offset + 8),
      );
      var headerLen = 8;
      if (size == 1 && offset + 16 <= audioBytes.length) {
        size = ByteData.sublistView(
          audioBytes,
          offset + 8,
          offset + 16,
        ).getUint64(0, Endian.big);
        headerLen = 16;
      } else if (size == 0) {
        size = audioBytes.length - offset;
      }
      if (size < headerLen || offset + size > audioBytes.length) break;

      if (type == 'moov') {
        moovStart = offset;
        moovSize = size;
      } else if (type == 'mdat' && mdatStart == -1) {
        mdatStart = offset;
      }
      offset += size;
    }

    if (moovStart == -1 || moovSize <= 8) return audioBytes;

    // Strip any existing top-level udta inside moov to avoid duplicate tags.
    final moovInner = BytesBuilder(copy: false);
    var childOff = moovStart + 8;
    final moovEnd = moovStart + moovSize;
    while (childOff + 8 <= moovEnd) {
      final cBd = ByteData.sublistView(audioBytes, childOff, childOff + 8);
      var cSize = cBd.getUint32(0, Endian.big);
      final cType = String.fromCharCodes(
        audioBytes.sublist(childOff + 4, childOff + 8),
      );
      if (cSize == 0) cSize = moovEnd - childOff;
      if (cSize < 8 || childOff + cSize > moovEnd) break;
      if (cType != 'udta') {
        moovInner.add(audioBytes.sublist(childOff, childOff + cSize));
      }
      childOff += cSize;
    }

    final udta = _buildUdtaBox(
      title: title,
      artist: artist,
      album: album,
      coverArtBytes: coverArtBytes,
      coverArtMime: coverArtMime,
    );
    moovInner.add(udta);

    final newMoov = _mp4Box('moov', moovInner.toBytes());
    final delta = newMoov.length - moovSize;

    // Shift stco/co64 chunk offsets if moov sits before mdat (non-fragmented).
    final moovPrecedesMdat = mdatStart != -1 && moovStart < mdatStart;
    if (moovPrecedesMdat && delta != 0) {
      _shiftChunkOffsets(newMoov, 8, newMoov.length, delta);
    }

    return (BytesBuilder(copy: false)
          ..add(audioBytes.sublist(0, moovStart))
          ..add(newMoov)
          ..add(audioBytes.sublist(moovEnd)))
        .toBytes();
  }

  // ---------------------------------------------------------------------------
  // Ogg Opus VorbisComment + METADATA_BLOCK_PICTURE
  // ---------------------------------------------------------------------------

  Uint8List _encodePictureBlock(Uint8List imageBytes, String mime) {
    final mimeBytes = utf8.encode(mime);
    final out = BytesBuilder(copy: false);
    final u32 = ByteData(4);

    u32.setUint32(0, 3, Endian.big); // Cover (front)
    out.add(u32.buffer.asUint8List());
    u32.setUint32(0, mimeBytes.length, Endian.big);
    out.add(u32.buffer.asUint8List());
    out.add(mimeBytes);
    u32.setUint32(0, 0, Endian.big); // description length
    out.add(u32.buffer.asUint8List());
    out.add(List<int>.filled(16, 0)); // width, height, depth, indexed colors
    u32.setUint32(0, imageBytes.length, Endian.big);
    out.add(u32.buffer.asUint8List());
    out.add(imageBytes);
    return out.toBytes();
  }

  Uint8List _buildOggPage(Uint8List headerTemplate, Uint8List payload) {
    final lacing = <int>[];
    var remaining = payload.length;
    while (remaining >= 255) {
      lacing.add(255);
      remaining -= 255;
    }
    lacing.add(remaining);

    final page = BytesBuilder(copy: false)
      ..add(headerTemplate.sublist(0, 22))
      ..add(const [0, 0, 0, 0]) // CRC zeroed before computation
      ..addByte(lacing.length)
      ..add(lacing)
      ..add(payload);

    final bytes = page.toBytes();
    final crc = _oggCrc32(bytes);
    ByteData.sublistView(bytes, 22, 26).setUint32(0, crc, Endian.little);
    return bytes;
  }

  int _oggCrc32(Uint8List data) {
    var crc = 0;
    for (final byte in data) {
      crc ^= byte << 24;
      for (var i = 0; i < 8; i++) {
        if ((crc & 0x80000000) != 0) {
          crc = ((crc << 1) ^ 0x04C11DB7) & 0xFFFFFFFF;
        } else {
          crc = (crc << 1) & 0xFFFFFFFF;
        }
      }
    }
    return crc;
  }

  Uint8List _embedOggOpusMetadata({
    required Uint8List audioBytes,
    required String title,
    required String artist,
    required String album,
    Uint8List? coverArtBytes,
    required String coverArtMime,
  }) {
    // Check OggS magic bytes. If it is WebM/Matroska instead of Ogg, leave intact.
    if (audioBytes.length < 28 ||
        String.fromCharCodes(audioBytes.sublist(0, 4)) != 'OggS') {
      return audioBytes;
    }

    var offset = 0;
    final out = BytesBuilder(copy: false);
    var replaced = false;

    while (offset + 27 <= audioBytes.length) {
      if (String.fromCharCodes(audioBytes.sublist(offset, offset + 4)) !=
          'OggS') {
        return audioBytes;
      }
      final segCount = audioBytes[offset + 26];
      final headerEnd = offset + 27 + segCount;
      if (headerEnd > audioBytes.length) return audioBytes;

      var bodyLen = 0;
      for (var i = 0; i < segCount; i++) {
        bodyLen += audioBytes[offset + 27 + i];
      }
      final pageEnd = headerEnd + bodyLen;
      if (pageEnd > audioBytes.length) return audioBytes;

      final body = audioBytes.sublist(headerEnd, pageEnd);
      if (!replaced &&
          body.length >= 8 &&
          String.fromCharCodes(body.sublist(0, 8)) == 'OpusTags') {
        final vendor = utf8.encode('Kadvra 1.0');
        final comments = <String>[
          'TITLE=$title',
          'ARTIST=$artist',
          'ALBUM=$album',
        ];
        if (coverArtBytes != null && coverArtBytes.isNotEmpty) {
          final pic = _encodePictureBlock(coverArtBytes, coverArtMime);
          comments.add('METADATA_BLOCK_PICTURE=${base64Encode(pic)}');
        }

        final payload = BytesBuilder(copy: false)
          ..add(utf8.encode('OpusTags'))
          ..add(
            (ByteData(
              4,
            )..setUint32(0, vendor.length, Endian.little)).buffer.asUint8List(),
          )
          ..add(vendor)
          ..add(
            (ByteData(4)..setUint32(0, comments.length, Endian.little)).buffer
                .asUint8List(),
          );
        for (final comment in comments) {
          final encoded = utf8.encode(comment);
          payload.add(
            (ByteData(4)..setUint32(0, encoded.length, Endian.little)).buffer
                .asUint8List(),
          );
          payload.add(encoded);
        }

        out.add(
          _buildOggPage(
            audioBytes.sublist(offset, offset + 26),
            payload.toBytes(),
          ),
        );
        replaced = true;
      } else {
        out.add(audioBytes.sublist(offset, pageEnd));
      }

      offset = pageEnd;
    }

    return replaced ? out.toBytes() : audioBytes;
  }
}
