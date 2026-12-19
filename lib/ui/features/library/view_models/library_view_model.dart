import 'package:flutter/foundation.dart';
import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/domain/models/playlist.dart';
import 'package:kadvra/domain/models/track.dart';

class LibraryViewModel extends ChangeNotifier {
  LibraryViewModel({
    required PlaylistRepository playlistRepository,
    required TrackRepository trackRepository,
    required SettingsRepository settingsRepository,
  }) : _playlistRepository = playlistRepository,
       _trackRepository = trackRepository,
       _settingsRepository = settingsRepository;

  final PlaylistRepository _playlistRepository;
  final TrackRepository _trackRepository;
  final SettingsRepository _settingsRepository;

  List<Playlist> _playlists = const [];
  List<Playlist> get playlists => List.unmodifiable(_playlists);

  List<Track> _permanentDownloads = const [];
  List<Track> get permanentDownloads => List.unmodifiable(_permanentDownloads);

  List<Track> _cachedTracks = const [];
  List<Track> get cachedTracks => List.unmodifiable(_cachedTracks);

  int _totalCacheBytes = 0;
  int get totalCacheBytes => _totalCacheBytes;

  int _cacheQuotaBytes = SettingsRepository.quota1Gb;
  int get cacheQuotaBytes => _cacheQuotaBytes;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      _playlists = await _playlistRepository.getAllPlaylists();
      _permanentDownloads = await _trackRepository.getOfflineTracks(
        permanentOnly: true,
      );
      _cachedTracks = await _trackRepository.getOfflineTracks(
        permanentOnly: false,
      );
      _totalCacheBytes = await _trackRepository.getTotalCacheBytes();
      _cacheQuotaBytes = await _settingsRepository.getCacheQuotaBytes();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Track>> getPlaylistTracks(String playlistId) {
    return _playlistRepository.getPlaylistTracks(playlistId);
  }

  Future<void> createPlaylist(String name) async {
    if (name.trim().isEmpty) return;
    await _playlistRepository.createPlaylist(name.trim());
    await refresh();
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRepository.deletePlaylist(playlistId);
    await refresh();
  }
}
