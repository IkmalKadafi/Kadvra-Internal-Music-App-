import 'dart:math' as math;
import 'package:drift/drift.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/domain/models/playlist.dart';
import 'package:kadvra/domain/models/track.dart';

class PlaylistRepository {
  PlaylistRepository(this._db);

  final AppDatabase _db;
  final math.Random _random = math.Random.secure();

  String _generateId() {
    final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final rand = _random.nextInt(0x7fffffff).toRadixString(16).padLeft(8, '0');
    return 'pl_${ts}_$rand';
  }

  Future<Playlist> createPlaylist(
    String name, {
    String description = '',
  }) async {
    final id = _generateId();
    final createdAt = DateTime.now().toUtc();
    await _db
        .into(_db.playlists)
        .insert(
          PlaylistsCompanion.insert(
            id: id,
            name: name.trim(),
            description: Value(description.trim()),
            createdAt: createdAt,
          ),
        );
    return Playlist(
      id: id,
      name: name.trim(),
      description: description.trim(),
      createdAt: createdAt,
      trackCount: 0,
    );
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _db.transaction(() async {
      await (_db.delete(
        _db.playlistTracks,
      )..where((pt) => pt.playlistId.equals(playlistId))).go();
      await (_db.delete(
        _db.playlists,
      )..where((p) => p.id.equals(playlistId))).go();
    });
  }

  Future<List<Playlist>> getAllPlaylists() async {
    final rows = await (_db.select(
      _db.playlists,
    )..orderBy([(p) => OrderingTerm.desc(p.createdAt)])).get();
    final results = <Playlist>[];
    for (final row in rows) {
      final items = await (_db.select(
        _db.playlistTracks,
      )..where((pt) => pt.playlistId.equals(row.id))).get();
      results.add(
        Playlist(
          id: row.id,
          name: row.name,
          description: row.description,
          createdAt: row.createdAt.toUtc(),
          trackCount: items.length,
        ),
      );
    }
    return results;
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    await _db.transaction(() async {
      final existing =
          await (_db.select(_db.playlistTracks)..where(
                (pt) =>
                    pt.playlistId.equals(playlistId) &
                    pt.trackId.equals(trackId),
              ))
              .getSingleOrNull();
      if (existing != null) return;

      final current =
          await (_db.select(_db.playlistTracks)
                ..where((pt) => pt.playlistId.equals(playlistId))
                ..orderBy([(pt) => OrderingTerm.desc(pt.position)])
                ..limit(1))
              .getSingleOrNull();
      final nextPosition = current == null ? 0 : current.position + 1;

      await _db
          .into(_db.playlistTracks)
          .insert(
            PlaylistTracksCompanion.insert(
              playlistId: playlistId,
              trackId: trackId,
              position: nextPosition,
            ),
          );
    });
  }

  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    await _db.transaction(() async {
      await (_db.delete(_db.playlistTracks)..where(
            (pt) =>
                pt.playlistId.equals(playlistId) & pt.trackId.equals(trackId),
          ))
          .go();
      await _normalizePositions(playlistId);
    });
  }

  Future<void> reorderTrack(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    await _db.transaction(() async {
      final rows =
          await (_db.select(_db.playlistTracks)
                ..where((pt) => pt.playlistId.equals(playlistId))
                ..orderBy([(pt) => OrderingTerm.asc(pt.position)]))
              .get();
      if (oldIndex < 0 ||
          oldIndex >= rows.length ||
          newIndex < 0 ||
          newIndex >= rows.length) {
        return;
      }
      final mutable = List<PlaylistTrackRow>.of(rows);
      final moved = mutable.removeAt(oldIndex);
      mutable.insert(newIndex, moved);

      for (var i = 0; i < mutable.length; i++) {
        await (_db.update(_db.playlistTracks)..where(
              (pt) =>
                  pt.playlistId.equals(playlistId) &
                  pt.trackId.equals(mutable[i].trackId),
            ))
            .write(PlaylistTracksCompanion(position: Value(i)));
      }
    });
  }

  Future<void> _normalizePositions(String playlistId) async {
    final rows =
        await (_db.select(_db.playlistTracks)
              ..where((pt) => pt.playlistId.equals(playlistId))
              ..orderBy([(pt) => OrderingTerm.asc(pt.position)]))
            .get();
    for (var i = 0; i < rows.length; i++) {
      await (_db.update(_db.playlistTracks)..where(
            (pt) =>
                pt.playlistId.equals(playlistId) &
                pt.trackId.equals(rows[i].trackId),
          ))
          .write(PlaylistTracksCompanion(position: Value(i)));
    }
  }

  Future<List<Track>> getPlaylistTracks(String playlistId) async {
    final joined =
        await (_db.select(_db.playlistTracks).join([
                innerJoin(
                  _db.tracks,
                  _db.tracks.id.equalsExp(_db.playlistTracks.trackId),
                ),
              ])
              ..where(_db.playlistTracks.playlistId.equals(playlistId))
              ..orderBy([OrderingTerm.asc(_db.playlistTracks.position)]))
            .get();

    return joined.map((row) {
      final t = row.readTable(_db.tracks);
      return Track(
        id: t.id,
        itunesId: t.itunesId,
        title: t.title,
        artist: t.artist,
        album: t.album,
        durationMs: t.durationMs,
        artworkUrl: t.artworkUrl,
        resolvedSourceId: t.resolvedSourceId,
        playCount: t.playCount,
        lastPlayedAt: t.lastPlayedAt?.toUtc(),
        localFilePath: t.localFilePath,
        isPermanentDownload: t.isPermanentDownload,
        cacheSizeBytes: t.cacheSizeBytes,
      );
    }).toList();
  }
}
