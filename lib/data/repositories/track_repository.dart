import 'package:drift/drift.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/domain/models/track.dart';

class TrackRepository {
  TrackRepository(this._db);

  final AppDatabase _db;

  Track _mapRow(TrackRow row) {
    return Track(
      id: row.id,
      itunesId: row.itunesId,
      title: row.title,
      artist: row.artist,
      album: row.album,
      durationMs: row.durationMs,
      artworkUrl: row.artworkUrl,
      resolvedSourceId: row.resolvedSourceId,
      playCount: row.playCount,
      lastPlayedAt: row.lastPlayedAt?.toUtc(),
      localFilePath: row.localFilePath,
      isPermanentDownload: row.isPermanentDownload,
      cacheSizeBytes: row.cacheSizeBytes,
    );
  }

  String _validateResolvedSourceId(String sourceId) {
    final normalized = sourceId.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(sourceId, 'sourceId', 'Cannot be empty');
    }
    final lower = normalized.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      throw ArgumentError.value(
        sourceId,
        'sourceId',
        'Raw expiring stream URLs must never be persisted to SQLite',
      );
    }
    return normalized;
  }

  Future<void> upsertTrack(Track track) async {
    final validatedSourceId = track.resolvedSourceId != null
        ? _validateResolvedSourceId(track.resolvedSourceId!)
        : null;
    final existing = await getTrackById(track.id);
    await _db
        .into(_db.tracks)
        .insertOnConflictUpdate(
          TracksCompanion(
            id: Value(track.id),
            itunesId: Value(track.itunesId ?? existing?.itunesId),
            title: Value(track.title),
            artist: Value(track.artist),
            album: Value(track.album),
            durationMs: Value(track.durationMs),
            artworkUrl: Value(track.artworkUrl ?? existing?.artworkUrl),
            resolvedSourceId: Value(
              validatedSourceId ?? existing?.resolvedSourceId,
            ),
            playCount: Value(existing?.playCount ?? track.playCount),
            lastPlayedAt: Value(existing?.lastPlayedAt ?? track.lastPlayedAt),
            localFilePath: Value(
              existing?.localFilePath ?? track.localFilePath,
            ),
            isPermanentDownload: Value(
              existing?.isPermanentDownload ?? track.isPermanentDownload,
            ),
            cacheSizeBytes: Value(
              existing?.cacheSizeBytes ?? track.cacheSizeBytes,
            ),
          ),
        );
  }

  Future<Track?> getTrackById(String id) async {
    final row = await (_db.select(
      _db.tracks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  Future<void> updateResolvedSourceId(String trackId, String sourceId) async {
    final normalized = _validateResolvedSourceId(sourceId);

    await (_db.update(_db.tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(resolvedSourceId: Value(normalized)),
    );
  }

  Future<int> recordPlay(String trackId, {DateTime? playedAt}) async {
    final timestamp = (playedAt ?? DateTime.now()).toUtc();
    return _db.transaction(() async {
      final row = await (_db.select(
        _db.tracks,
      )..where((t) => t.id.equals(trackId))).getSingleOrNull();
      if (row == null) {
        return 0;
      }
      final nextCount = row.playCount + 1;
      await (_db.update(_db.tracks)..where((t) => t.id.equals(trackId))).write(
        TracksCompanion(
          playCount: Value(nextCount),
          lastPlayedAt: Value(timestamp),
        ),
      );
      return nextCount;
    });
  }

  Future<void> updateLocalStorage(
    String trackId, {
    String? localFilePath,
    required bool isPermanentDownload,
    required int cacheSizeBytes,
  }) async {
    await (_db.update(_db.tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(
        localFilePath: Value(localFilePath),
        isPermanentDownload: Value(isPermanentDownload),
        cacheSizeBytes: Value(cacheSizeBytes),
      ),
    );
  }

  Future<void> clearCachedFile(String trackId) async {
    await (_db.update(_db.tracks)..where(
          (t) => t.id.equals(trackId) & t.isPermanentDownload.equals(false),
        ))
        .write(
          const TracksCompanion(
            localFilePath: Value(null),
            cacheSizeBytes: Value(0),
          ),
        );
  }

  Future<List<Track>> getEvictableCachedTracksLru() async {
    final rows =
        await (_db.select(_db.tracks)
              ..where(
                (t) =>
                    t.isPermanentDownload.equals(false) &
                    t.localFilePath.isNotNull(),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.lastPlayedAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return rows.map(_mapRow).toList();
  }

  Future<int> getTotalCacheBytes() async {
    final rows =
        await (_db.select(_db.tracks)..where(
              (t) =>
                  t.isPermanentDownload.equals(false) &
                  t.localFilePath.isNotNull(),
            ))
            .get();
    var total = 0;
    for (final row in rows) {
      total += row.cacheSizeBytes;
    }
    return total;
  }

  Future<List<Track>> getRecentlyPlayed({int limit = 20}) async {
    final rows =
        await (_db.select(_db.tracks)
              ..where((t) => t.lastPlayedAt.isNotNull())
              ..orderBy([(t) => OrderingTerm.desc(t.lastPlayedAt)])
              ..limit(limit))
            .get();
    return rows.map(_mapRow).toList();
  }

  Future<List<Track>> getMostPlayed({int limit = 20}) async {
    final rows =
        await (_db.select(_db.tracks)
              ..where((t) => t.playCount.isBiggerThanValue(0))
              ..orderBy([
                (t) => OrderingTerm.desc(t.playCount),
                (t) => OrderingTerm.desc(t.lastPlayedAt),
              ])
              ..limit(limit))
            .get();
    return rows.map(_mapRow).toList();
  }

  Future<List<Track>> getOfflineTracks({bool? permanentOnly}) async {
    final query = _db.select(_db.tracks)
      ..where((t) {
        if (permanentOnly == true) {
          return t.localFilePath.isNotNull() &
              t.isPermanentDownload.equals(true);
        }
        if (permanentOnly == false) {
          return t.localFilePath.isNotNull() &
              t.isPermanentDownload.equals(false);
        }
        return t.localFilePath.isNotNull();
      })
      ..orderBy([(t) => OrderingTerm.desc(t.lastPlayedAt)]);
    final rows = await query.get();
    return rows.map(_mapRow).toList();
  }
}
