import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../providers/download_queue_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../widgets/artwork_scheme.dart';
import '../../widgets/sync_sheet.dart';
import '../downloads_sheet.dart';
import 'desktop_ambience.dart';
import 'desktop_navigation.dart';
import 'desktop_pages.dart';
import 'desktop_player_bar.dart';
import 'desktop_side_panel.dart';
import 'desktop_sidebar.dart';
import 'desktop_theme.dart';

/// The desktop window: search on top, library on the left, page in the
/// middle, what plays on the right and the player along the bottom.
class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key, required this.navigator});
  final DesktopNavigator navigator;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  static const _gap = 8.0;

  final _searchFocus = FocusNode();
  final _scrollPositions = PageStorageBucket();

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final artwork = context.select<PlayerProvider, String?>(
        (player) => player.current?.artworkUri);
    return ChangeNotifierProvider.value(
      value: widget.navigator,
      child: ArtworkScheme(
        artworkUri: artwork,
        faithful: true,
        builder: (context, scheme) => Theme(
          data: desktopTheme(context, cover: scheme),
          child: DesktopShortcuts(
            navigator: widget.navigator,
            searchFocus: _searchFocus,
            child: Listener(
              // The mouse's own back and forward buttons.
              onPointerDown: (event) {
                if (event.buttons & kBackMouseButton != 0) {
                  widget.navigator.back();
                } else if (event.buttons & kForwardMouseButton != 0) {
                  widget.navigator.forward();
                }
              },
              child: Stack(children: [
                Positioned.fill(child: DesktopRoom(artworkUri: artwork)),
                Builder(builder: _window),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _window(BuildContext context) {
    final navigator = context.watch<DesktopNavigator>();
    final playing = context
        .select<PlayerProvider, bool>((player) => player.current != null);
    final width = MediaQuery.sizeOf(context).width;
    final panel = playing ? navigator.panelFor(wide: width >= 1280) : null;
    // Below this the page would be squeezed: the panel floats over it.
    final floating = panel != null && width < 1000;
    final roomy = width >= (panel != null && !floating ? 1160 : 960);
    final expanded = roomy && navigator.sidebarExpanded;
    final page = navigator.page;
    return Scaffold(
      // Notices float above the player instead of covering it.
      bottomNavigationBar: DesktopPlayerBar(panel: panel),
      body: Column(children: [
        _TopBar(searchFocus: _searchFocus),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _gap),
            child: Stack(children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: expanded ? 296 : 72,
                    child: _Panel(
                      child: DesktopSidebar(
                        expanded: expanded,
                        canExpand: roomy,
                      ),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  Expanded(
                    child: _Panel(
                      child: PageStorage(
                        bucket: _scrollPositions,
                        child: KeyedSubtree(
                          // A table's sort and selection belong to its page.
                          key: ValueKey(page),
                          child: DesktopPageView(page: page),
                        ),
                      ),
                    ),
                  ),
                  if (panel != null && !floating) ...[
                    const SizedBox(width: _gap),
                    SizedBox(
                      width: 328,
                      child: _Panel(child: DesktopSidePanel(panel: panel)),
                    ),
                  ],
                ],
              ),
              if (floating)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: 328,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(boxShadow: [
                      BoxShadow(color: Color(0x80000000), blurRadius: 24),
                    ]),
                    child: _Panel(
                      floating: true,
                      child: DesktopSidePanel(panel: panel),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.floating = false});
  final Widget child;

  /// Over a page, which must not show through.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    return Material(
      color: floating ? colors.panel : colors.glass,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.searchFocus});
  final FocusNode searchFocus;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = DesktopColors.of(context);
    final navigator = context.watch<DesktopNavigator>();
    final downloads =
        context.select<DownloadQueueProvider, int>((d) => d.activeCount);
    final view = navigator.page.view;
    Widget go(DesktopView target, IconData icon, IconData selected,
            String tooltip) =>
        IconButton(
          tooltip: tooltip,
          isSelected: view == target,
          color: view == target ? colors.accent : colors.text,
          onPressed: () => navigator.go(DesktopPage(target)),
          icon: Icon(view == target ? selected : icon),
        );
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Expanded(
            child: Row(children: [
              IconButton(
                tooltip: l10n.navBack,
                color: colors.text,
                onPressed: navigator.canGoBack ? navigator.back : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 28),
              ),
              IconButton(
                tooltip: l10n.navForward,
                color: colors.text,
                onPressed: navigator.canGoForward ? navigator.forward : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 28),
              ),
            ]),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Row(children: [
                  IconButton(
                    tooltip: l10n.navHome,
                    isSelected: view == DesktopView.home,
                    style: IconButton.styleFrom(
                      backgroundColor: colors.fill,
                      fixedSize: const Size.square(48),
                    ),
                    color:
                        view == DesktopView.home ? colors.accent : colors.text,
                    onPressed: () =>
                        navigator.go(const DesktopPage(DesktopView.home)),
                    icon: Icon(view == DesktopView.home
                        ? Icons.home_rounded
                        : Icons.home_outlined),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _SearchField(focus: searchFocus)),
                ]),
              ),
            ),
          ),
          Expanded(
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              SyncNowButton(color: colors.text),
              IconButton(
                tooltip: l10n.downloads,
                color: colors.text,
                onPressed: () => showDownloadQueue(context),
                icon: Badge(
                  isLabelVisible: downloads > 0,
                  label: Text('$downloads'),
                  child: const Icon(Icons.download_for_offline_outlined),
                ),
              ),
              go(DesktopView.servers, Icons.cloud_outlined, Icons.cloud_rounded,
                  l10n.navServers),
              go(DesktopView.settings, Icons.settings_outlined,
                  Icons.settings_rounded, l10n.navSettings),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.focus});
  final FocusNode focus;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final _navigator = context.read<DesktopNavigator>();
  late final _controller = TextEditingController(text: _navigator.query);

  @override
  void initState() {
    super.initState();
    _navigator.addListener(_sync);
  }

  /// Follows searches started elsewhere, such as a recent one.
  void _sync() {
    if (_controller.text == _navigator.query) return;
    _controller.value = TextEditingValue(
      text: _navigator.query,
      selection: TextSelection.collapsed(offset: _navigator.query.length),
    );
  }

  @override
  void dispose() {
    _navigator.removeListener(_sync);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = DesktopColors.of(context);
    final l10n = context.l10n;
    final query = context
        .select<DesktopNavigator, String>((navigator) => navigator.query);
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      controller: _controller,
      focusNode: widget.focus,
      onChanged: _navigator.search,
      onTap: () => _navigator.go(const DesktopPage(DesktopView.search)),
      onSubmitted: context.read<LibraryProvider>().rememberSearch,
      onTapOutside: (_) => widget.focus.unfocus(),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: colors.fill,
        hoverColor: colors.hover,
        hintText: l10n.searchHint,
        hintMaxLines: 1,
        hintStyle: TextStyle(color: colors.text.withValues(alpha: .75)),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: Icon(Icons.search_rounded, color: colors.text),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                tooltip: l10n.clearSearch,
                onPressed: () {
                  _navigator.search('');
                  widget.focus.requestFocus();
                },
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
        enabledBorder: border(Colors.transparent, 1),
        focusedBorder: border(colors.accent, 2),
      ),
    );
  }
}

/// Plays or pauses with the space bar wherever the listener is: pages, sheets,
/// dialogs, full-screen pictures. Wraps the whole app, since these open above
/// any page. Only a text field being typed in keeps its spaces.
class SpaceToPlay extends StatefulWidget {
  const SpaceToPlay({super.key, this.enabled = true, required this.child});

  /// Off on phones, where a keyboard is rather an accessibility device.
  final bool enabled;
  final Widget child;

  @override
  State<SpaceToPlay> createState() => _SpaceToPlayState();
}

class _SpaceToPlayState extends State<SpaceToPlay> {
  @override
  void initState() {
    super.initState();
    // Before the focused button, which space would press instead.
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    super.dispose();
  }

  KeyEventResult _onKey(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (!widget.enabled ||
        event is KeyUpEvent ||
        event.logicalKey != LogicalKeyboardKey.space ||
        keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed ||
        DesktopShortcuts._typing()) {
      return KeyEventResult.ignored;
    }
    final player = context.read<PlayerProvider>();
    if (player.current == null) return KeyEventResult.ignored;
    // Holding the key down must not flicker between play and pause.
    if (event is! KeyRepeatEvent) unawaited(player.toggle());
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Keyboard control of a desktop window, besides [SpaceToPlay]: the arrows
/// seek by 10 seconds, Ctrl+arrows change track. With the desktop shell,
/// Ctrl+K or Ctrl+F searches and Alt+arrows move through the pages.
class DesktopShortcuts extends StatelessWidget {
  const DesktopShortcuts({
    super.key,
    required this.child,
    this.navigator,
    this.searchFocus,
  });
  final Widget child;
  final DesktopNavigator? navigator;
  final FocusNode? searchFocus;

  /// A key reported as handled never reaches the text field being typed in,
  /// so the field's own keys are left alone.
  static bool _typing() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  KeyEventResult _onKey(PlayerProvider player, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final control = keys.isControlPressed || keys.isMetaPressed;
    final key = event.logicalKey;
    VoidCallback? action;
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      action = player.toggle;
    } else if (key == LogicalKeyboardKey.mediaTrackNext) {
      action = player.next;
    } else if (key == LogicalKeyboardKey.mediaTrackPrevious) {
      action = player.previous;
    } else if (control &&
        (key == LogicalKeyboardKey.keyK || key == LogicalKeyboardKey.keyF)) {
      final focus = searchFocus;
      if (focus != null) {
        action = () {
          navigator?.go(const DesktopPage(DesktopView.search));
          focus.requestFocus();
        };
      }
    } else if (!_typing()) {
      final left = key == LogicalKeyboardKey.arrowLeft;
      final right = key == LogicalKeyboardKey.arrowRight;
      if (keys.isAltPressed) {
        if (left) action = navigator?.back;
        if (right) action = navigator?.forward;
      } else if (control) {
        if (left) action = player.previous;
        if (right) action = player.next;
      } else if (left || right) {
        final target = player.position + Duration(seconds: left ? -10 : 10);
        action =
            () => player.seek(target < Duration.zero ? Duration.zero : target);
      }
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) => _onKey(player, event),
      // Leaving a text field hands the focus to its nearest scope. Without
      // one here it would land above this handler, which would go deaf.
      child: FocusScope(autofocus: true, child: child),
    );
  }
}
