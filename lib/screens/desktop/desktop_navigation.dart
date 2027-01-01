import 'package:flutter/foundation.dart';

enum DesktopView {
  home,
  search,
  tracks,
  favorites,
  history,
  albums,
  artists,
  genres,
  playlists,
  audiobooks,
  album,
  artist,
  genre,
  playlist,
  audiobook,
  servers,
  settings,
}

/// One place in the desktop window. [id] names the album, artist, genre or
/// playlist shown by the views that need one.
@immutable
class DesktopPage {
  const DesktopPage(this.view, [this.id = '']);

  final DesktopView view;
  final String id;

  @override
  bool operator ==(Object other) =>
      other is DesktopPage && other.view == view && other.id == id;

  @override
  int get hashCode => Object.hash(view, id);
}

enum DesktopPanel { nowPlaying, queue, lyrics, guide }

/// Page history, search text and panels of the desktop window. It outlives
/// the window's layout, so shrinking and widening it returns to the same
/// page.
class DesktopNavigator extends ChangeNotifier {
  static const _home = DesktopPage(DesktopView.home);
  static const _maxHistory = 50;

  final List<DesktopPage> _pages = [_home];
  int _index = 0;
  String _query = '';
  DesktopPanel? _panel;
  bool _panelChosen = false;
  bool _sidebarExpanded = true;

  DesktopPage get page => _pages[_index];
  bool get canGoBack => _index > 0;
  bool get canGoForward => _index < _pages.length - 1;
  String get query => _query;
  bool get sidebarExpanded => _sidebarExpanded;

  void go(DesktopPage page) {
    if (page == this.page) return;
    _pages
      ..removeRange(_index + 1, _pages.length)
      ..add(page);
    if (_pages.length > _maxHistory) _pages.removeAt(0);
    _index = _pages.length - 1;
    notifyListeners();
  }

  void back() {
    if (!canGoBack) return;
    _index--;
    notifyListeners();
  }

  void forward() {
    if (!canGoForward) return;
    _index++;
    notifyListeners();
  }

  /// Drops [page] from the history, for a playlist that was just deleted.
  void forget(DesktopPage page) {
    final kept = <DesktopPage>[];
    var index = 0;
    for (var i = 0; i < _pages.length; i++) {
      final item = _pages[i];
      // Also merges the neighbours that dropping the page brings together.
      if (item != page && (kept.isEmpty || kept.last != item)) kept.add(item);
      if (i == _index) index = kept.length - 1;
    }
    if (kept.isEmpty) kept.add(_home);
    _pages
      ..clear()
      ..addAll(kept);
    _index = index.clamp(0, _pages.length - 1);
    notifyListeners();
  }

  void search(String value) {
    _query = value;
    if (value.trim().isNotEmpty && page.view != DesktopView.search) {
      go(const DesktopPage(DesktopView.search));
    } else {
      notifyListeners();
    }
  }

  /// The open side panel. Until the user picks one, a [wide] window shows
  /// what is playing.
  DesktopPanel? panelFor({required bool wide}) =>
      _panelChosen ? _panel : (wide ? DesktopPanel.nowPlaying : null);

  void showPanel(DesktopPanel? panel) {
    _panelChosen = true;
    _panel = panel;
    notifyListeners();
  }

  void toggleSidebar() {
    _sidebarExpanded = !_sidebarExpanded;
    notifyListeners();
  }
}
