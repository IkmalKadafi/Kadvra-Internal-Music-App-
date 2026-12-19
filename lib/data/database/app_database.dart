import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

@DataClassName('TrackRow')
class Tracks extends Table {
  TextColumn get id => text()();
  IntColumn get itunesId => integer().nullable()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get album => text().withDefault(const Constant(''))();
  IntColumn get durationMs => integer()();
  TextColumn get artworkUrl => text().nullable()();
  TextColumn get resolvedSourceId => text().nullable()();
  IntColumn get playCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastPlayedAt => dateTime().nullable()();
  TextColumn get localFilePath => text().nullable()();
  BoolColumn get isPermanentDownload =>
      boolean().withDefault(const Constant(false))();
  IntColumn get cacheSizeBytes => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PlaylistRow')
class Playlists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PlaylistTrackRow')
class PlaylistTracks extends Table {
  TextColumn get playlistId => text().references(Playlists, #id)();
  TextColumn get trackId => text().references(Tracks, #id)();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {playlistId, trackId};
}

@DataClassName('LyricsCacheRow')
class LyricsCache extends Table {
  TextColumn get trackId => text().references(Tracks, #id)();
  TextColumn get originalLrc => text()();
  TextColumn get translatedLrc => text().nullable()();
  TextColumn get sourceLang => text()();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

@DataClassName('AppConfigRow')
class AppConfig extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [Tracks, Playlists, PlaylistTracks, LyricsCache, AppConfig],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'kadvra_music');
  }

  Future<void> upsertLyricsCache({
    required String trackId,
    required String originalLrc,
    String? translatedLrc,
    required String sourceLang,
  }) async {
    await into(lyricsCache).insertOnConflictUpdate(
      LyricsCacheCompanion.insert(
        trackId: trackId,
        originalLrc: originalLrc,
        translatedLrc: Value(translatedLrc),
        sourceLang: sourceLang,
      ),
    );
  }

  Future<LyricsCacheRow?> getLyricsCache(String trackId) {
    return (select(
      lyricsCache,
    )..where((tbl) => tbl.trackId.equals(trackId))).getSingleOrNull();
  }

  Future<String?> getConfigValue(String key) async {
    final row = await (select(
      appConfig,
    )..where((tbl) => tbl.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setConfigValue(String key, String value) async {
    await into(
      appConfig,
    ).insertOnConflictUpdate(AppConfigCompanion.insert(key: key, value: value));
  }
}
