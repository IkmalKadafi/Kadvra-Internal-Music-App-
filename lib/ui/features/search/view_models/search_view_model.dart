import 'package:flutter/foundation.dart';
import 'package:kadvra/data/services/itunes_catalog_service.dart';
import 'package:kadvra/domain/models/track.dart';

class SearchViewModel extends ChangeNotifier {
  SearchViewModel({required ItunesCatalog catalog}) : _catalog = catalog;

  final ItunesCatalog _catalog;

  List<Track> _results = const [];
  List<Track> get results => List.unmodifiable(_results);

  List<String> _recentSearches = const [];
  List<String> get recentSearches => List.unmodifiable(_recentSearches);

  bool _isSearching = false;
  bool get isSearching => _isSearching;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String _lastQuery = '';
  String get lastQuery => _lastQuery;

  Future<void> search(String query) async {
    final trimmed = query.trim();
    _lastQuery = trimmed;
    if (trimmed.isEmpty) {
      _results = const [];
      _errorMessage = null;
      notifyListeners();
      return;
    }

    _recentSearches = [
      trimmed,
      ..._recentSearches.where((q) => q.toLowerCase() != trimmed.toLowerCase()),
    ].take(8).toList();

    _isSearching = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _results = await _catalog.searchTracks(trimmed);
    } catch (e) {
      _errorMessage = e.toString();
      _results = const [];
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  void clearSearch() {
    _lastQuery = '';
    _results = const [];
    _errorMessage = null;
    notifyListeners();
  }
}
