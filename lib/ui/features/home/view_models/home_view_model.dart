import 'package:flutter/foundation.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/domain/models/track.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel({required TrackRepository trackRepository})
    : _trackRepository = trackRepository;

  final TrackRepository _trackRepository;

  List<Track> _recentlyPlayed = const [];
  List<Track> get recentlyPlayed => List.unmodifiable(_recentlyPlayed);

  List<Track> _mostPlayed = const [];
  List<Track> get mostPlayed => List.unmodifiable(_mostPlayed);

  List<Track> _offlineTracks = const [];
  List<Track> get offlineTracks => List.unmodifiable(_offlineTracks);

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      _recentlyPlayed = await _trackRepository.getRecentlyPlayed(limit: 12);
      _mostPlayed = await _trackRepository.getMostPlayed(limit: 12);
      _offlineTracks = await _trackRepository.getOfflineTracks();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
