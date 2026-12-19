import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart non-DRM audio metadata & cover art embedder for `.m4a` (ISO-BMFF)
/// and `.opus` (Ogg VorbisComment with multi-page packet continuation).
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
          final shifted = entryBd.getUint32(0, Endian.big) + delta;
          if (shifted < 0 || shifted > 0xFFFFFFFF) {
            throw RangeError('MP4 stco offset overflow: $shifted');
          }
          entryBd.setUint32(0, shifted, Endian.big);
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
    var moovHeaderLen = 8;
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
        moovHeaderLen = headerLen;
      } else if (type == 'mdat' && mdatStart == -1) {
        mdatStart = offset;
      }
      offset += size;
    }

    if (moovStart == -1 || moovSize <= moovHeaderLen) return audioBytes;

    // Strip any existing top-level udta inside moov to avoid duplicate tags.
    final moovInner = BytesBuilder(copy: false);
    var childOff = moovStart + moovHeaderLen;
    final moovEnd = moovStart + moovSize;
    while (childOff + 8 <= moovEnd) {
      final cBd = ByteData.sublistView(audioBytes, childOff, childOff + 8);
      var cSize = cBd.getUint32(0, Endian.big);
      final cType = String.fromCharCodes(
        audioBytes.sublist(childOff + 4, childOff + 8),
      );
      var cHeaderLen = 8;
      if (cSize == 1 && childOff + 16 <= moovEnd) {
        cSize = ByteData.sublistView(
          audioBytes,
          childOff + 8,
          childOff + 16,
        ).getUint64(0, Endian.big);
        cHeaderLen = 16;
      } else if (cSize == 0) {
        cSize = moovEnd - childOff;
      }
      if (cSize < cHeaderLen || childOff + cSize > moovEnd) break;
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
  // Ogg Opus VorbisComment + METADATA_BLOCK_PICTURE (multi-page safe)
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

  Uint8List _finalizeOggPage({
    required int headerType,
    required List<int> granuleBytes,
    required List<int> serialBytes,
    required int sequenceNumber,
    required List<int> segmentTable,
    required Uint8List bodyBytes,
  }) {
    final page = BytesBuilder(copy: false)
      ..add(utf8.encode('OggS'))
      ..addByte(0) // capture version
      ..addByte(headerType)
      ..add(granuleBytes)
      ..add(serialBytes)
      ..add(
        (ByteData(
          4,
        )..setUint32(0, sequenceNumber, Endian.little)).buffer.asUint8List(),
      )
      ..add(const [0, 0, 0, 0]) // CRC placeholder
      ..addByte(segmentTable.length)
      ..add(segmentTable)
      ..add(bodyBytes);

    final bytes = page.toBytes();
    final crc = _oggCrc32(bytes);
    ByteData.sublistView(bytes, 22, 26).setUint32(0, crc, Endian.little);
    return bytes;
  }

  /// Splits an Ogg packet of arbitrary size into valid pages (<= 255 segments
  /// / 65,025 bytes each) with continuation flags and contiguous sequence numbers.
  List<Uint8List> _buildOggPacketPages({
    required List<int> serialBytes,
    required int startSequence,
    required Uint8List packet,
  }) {
    final allSegments = <int>[];
    var remaining = packet.length;
    while (remaining >= 255) {
      allSegments.add(255);
      remaining -= 255;
    }
    allSegments.add(remaining);

    final pages = <Uint8List>[];
    var segOffset = 0;
    var byteOffset = 0;
    var seq = startSequence;

    while (segOffset < allSegments.length) {
      final isContinuation = pages.isNotEmpty;
      final segEnd = (segOffset + 255 < allSegments.length)
          ? segOffset + 255
          : allSegments.length;
      final pageSegs = allSegments.sublist(segOffset, segEnd);
      var chunkLen = 0;
      for (final s in pageSegs) {
        chunkLen += s;
      }
      final isLastPage = segEnd >= allSegments.length;
      final chunk = packet.sublist(byteOffset, byteOffset + chunkLen);

      pages.add(
        _finalizeOggPage(
          headerType: isContinuation ? 0x01 : 0x00,
          granuleBytes: isLastPage
              ? List<int>.filled(8, 0)
              : List<int>.filled(8, 0xFF),
          serialBytes: serialBytes,
          sequenceNumber: seq,
          segmentTable: pageSegs,
          bodyBytes: chunk,
        ),
      );

      segOffset = segEnd;
      byteOffset += chunkLen;
      seq++;
    }
    return pages;
  }

  Uint8List _renumberOggPage(Uint8List rawPage, int sequenceNumber) {
    final copy = Uint8List.fromList(rawPage);
    ByteData.sublistView(
      copy,
      18,
      22,
    ).setUint32(0, sequenceNumber, Endian.little);
    copy[22] = 0;
    copy[23] = 0;
    copy[24] = 0;
    copy[25] = 0;
    final crc = _oggCrc32(copy);
    ByteData.sublistView(copy, 22, 26).setUint32(0, crc, Endian.little);
    return copy;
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
    var skippingOldTagsContinuation = false;
    var nextSequence = 0;

    while (offset + 27 <= audioBytes.length) {
      if (String.fromCharCodes(audioBytes.sublist(offset, offset + 4)) !=
          'OggS') {
        return audioBytes;
      }
      final headerType = audioBytes[offset + 5];
      final segCount = audioBytes[offset + 26];
      final headerEnd = offset + 27 + segCount;
      if (headerEnd > audioBytes.length) return audioBytes;

      var bodyLen = 0;
      var endsPacket = false;
      for (var i = 0; i < segCount; i++) {
        final seg = audioBytes[offset + 27 + i];
        bodyLen += seg;
        if (i == segCount - 1 && seg < 255) endsPacket = true;
      }
      final pageEnd = headerEnd + bodyLen;
      if (pageEnd > audioBytes.length) return audioBytes;

      if (skippingOldTagsContinuation) {
        if ((headerType & 0x01) != 0) {
          if (endsPacket) skippingOldTagsContinuation = false;
          offset = pageEnd;
          continue;
        }
        skippingOldTagsContinuation = false;
      }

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

        final serialBytes = audioBytes.sublist(offset + 14, offset + 18);
        final tagPages = _buildOggPacketPages(
          serialBytes: serialBytes,
          startSequence: nextSequence,
          packet: payload.toBytes(),
        );
        for (final p in tagPages) {
          out.add(p);
        }
        nextSequence += tagPages.length;
        replaced = true;
        if (!endsPacket) skippingOldTagsContinuation = true;
      } else {
        final rawPage = audioBytes.sublist(offset, pageEnd);
        out.add(replaced ? _renumberOggPage(rawPage, nextSequence) : rawPage);
        nextSequence++;
      }

      offset = pageEnd;
    }

    return replaced ? out.toBytes() : audioBytes;
  }
}
