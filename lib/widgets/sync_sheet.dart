import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import 'device_pairing_ui.dart';
import '../providers/sync_provider.dart';
import '../services/sync/device_pairing.dart';
import '../services/sync/sync_account.dart';
import '../services/sync/sync_crypto.dart';
import '../services/sync/sync_remote.dart';
import '../services/sync/sync_payload.dart';

Future<void> showSyncSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _SyncSheet(),
    );

/// Syncs right away from outside the sheet; the outcome shows in a snack bar.
Future<void> syncNowWithFeedback(BuildContext context) async {
  final sync = context.read<SyncProvider>();
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  String message;
  try {
    await sync.syncNow();
    message = l10n.syncDone;
  } catch (error) {
    debugPrint('Sync failed: ${_describe(error)}');
    message = _syncErrorMessage(l10n, error);
  }
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Shortcut to [syncNowWithFeedback], or to the setup while sync is off.
class SyncNowButton extends StatelessWidget {
  const SyncNowButton({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider?>();
    if (sync == null) return const SizedBox.shrink();
    if (!sync.enabled) {
      return IconButton(
        tooltip: context.l10n.encryptedSync,
        color: color,
        onPressed: () => showSyncSheet(context),
        icon: const Icon(Icons.sync_disabled_rounded),
      );
    }
    return IconButton(
      tooltip: '${context.l10n.syncNow}\n${syncStatusText(context, sync)}',
      color: color,
      onPressed: sync.busy ? null : () => syncNowWithFeedback(context),
      icon: sync.busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync_rounded),
    );
  }
}

String _syncErrorMessage(AppLocalizations l10n, Object error) =>
    switch (error) {
      SyncPassphraseException() => l10n.syncWrongPassphrase,
      SyncPassphraseChangedException() => l10n.syncPassphraseChanged,
      SyncConflictException() => l10n.syncConflict,
      _ => '${l10n.syncFailed} (${_describe(error)})',
    };

/// A short cause without data or credentials: backend code or type.
String _describe(Object error) =>
    error is FirebaseException ? error.code : error.runtimeType.toString();

/// Localized date and time of the last sync, or a "never" label.
String syncStatusText(BuildContext context, SyncProvider sync) {
  final last = sync.settings?.lastSyncAt?.toLocal();
  if (last == null) return context.l10n.syncNever;
  final material = MaterialLocalizations.of(context);
  return context.l10n.syncLastRun(
    '${material.formatShortDate(last)} '
    '${material.formatTimeOfDay(TimeOfDay.fromDateTime(last))}',
  );
}

class _SyncHistoryTile extends StatelessWidget {
  const _SyncHistoryTile({required this.entry});

  final SyncHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final local = entry.at.toLocal();
    final date = '${material.formatShortDate(local)} · '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.history_rounded),
      title: Text(entry.device.isEmpty ? date : '$date · ${entry.device}'),
      subtitle: Text(entry.changes.map((change) {
        final position = _clock(change.positionMs ?? 0);
        return switch (change.kind) {
          SyncHistoryChangeKind.positionUploaded =>
            context.l10n.syncHistoryPositionUploaded(
              change.label ?? '',
              position,
            ),
          SyncHistoryChangeKind.positionDownloaded =>
            context.l10n.syncHistoryPositionDownloaded(
              change.label ?? '',
              position,
            ),
          SyncHistoryChangeKind.favorites =>
            context.l10n.syncHistoryFavorites(change.count),
          SyncHistoryChangeKind.plays =>
            context.l10n.syncHistoryPlays(change.count),
          SyncHistoryChangeKind.playlists => context.l10n.syncHistoryPlaylists,
          SyncHistoryChangeKind.servers => context.l10n.syncHistoryServers,
          SyncHistoryChangeKind.noChanges => context.l10n.syncHistoryNoChanges,
        };
      }).join('\n')),
    );
  }

  static String _clock(int milliseconds) {
    final value = Duration(milliseconds: milliseconds);
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    return '${value.inHours}:$minutes:$seconds';
  }
}

class _SyncSheet extends StatefulWidget {
  const _SyncSheet();

  @override
  State<_SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends State<_SyncSheet> {
  final _passphrase = TextEditingController();
  final _confirmation = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _showPassphrase = false;
  bool _showPassword = false;

  /// Google sign-in goes on in the browser.
  bool _inBrowser = false;
  SyncProvider? _waiting;
  String? _setupUid;
  Future<bool>? _hasSyncedData;

  @override
  void dispose() {
    _waiting?.cancelGoogleSignIn();
    _passphrase.dispose();
    _confirmation.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider>();
    final l10n = context.l10n;
    // Looked up again should this device be locked out later.
    if (sync.enabled) _hasSyncedData = null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.syncTitle,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            Text(l10n.syncExplanation),
            const SizedBox(height: 18),
            if (!sync.available)
              Text(l10n.syncUnavailable)
            else if (sync.user == null)
              ..._signIn(context, sync)
            else ...[
              _account(context, sync),
              if ((Platform.isAndroid || Platform.isIOS) &&
                  DevicePairing().canApprove)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.qr_code_scanner_rounded),
                  title: Text(l10n.pairConnectComputer),
                  subtitle: Text(l10n.pairConnectComputerHint),
                  onTap: () => connectComputer(context),
                ),
              const SizedBox(height: 8),
              if (sync.enabled)
                ..._enabled(context, sync)
              else
                ..._setup(context, sync),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _enabled(BuildContext context, SyncProvider sync) {
    final l10n = context.l10n;
    return [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.cloud_done_outlined),
        title: Text(l10n.syncActive),
        subtitle: Text(syncStatusText(context, sync)),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: sync.busy ? null : () => _guard(context, sync.syncNow),
        icon: sync.busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.sync_rounded),
        label: Text(l10n.syncNow),
      ),
      const SizedBox(height: 18),
      Text(
        l10n.syncHistoryTitle,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
      ),
      const SizedBox(height: 8),
      if (sync.history.isEmpty)
        Text(l10n.syncHistoryEmpty)
      else
        for (final entry in sync.history.take(10))
          _SyncHistoryTile(entry: entry),
      TextButton(
        onPressed: sync.busy
            ? null
            : () => _newPassphrase(
                  context,
                  title: l10n.syncChangePassphrase,
                  message: l10n.syncChangePassphraseBody,
                  action: l10n.syncChangePassphraseAction,
                  apply: sync.changePassphrase,
                ),
        child: Text(l10n.syncChangePassphrase),
      ),
      TextButton(
        onPressed: sync.busy ? null : sync.disable,
        child: Text(l10n.syncDisable),
      ),
    ];
  }

  Widget _account(BuildContext context, SyncProvider sync) {
    final user = sync.user!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.account_circle_outlined),
      // The address gets a line of its own: inside "Signed in: …" a long
      // one wrapped mid-word beside the sign-out button.
      title: Text(context.l10n.syncSignedIn),
      subtitle: Text(
        user.email ?? user.displayName ?? user.uid,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: TextButton(
        onPressed: sync.busy ? null : sync.signOut,
        child: Text(context.l10n.syncSignOut),
      ),
    );
  }

  List<Widget> _signIn(BuildContext context, SyncProvider sync) {
    final l10n = context.l10n;
    final busy = sync.busy;
    return [
      FilledButton.icon(
        onPressed: busy ? null : () => _signInWithGoogle(context, sync),
        icon: const Icon(Icons.account_circle_rounded),
        label: Text(l10n.syncSignInGoogle),
      ),
      if (_inBrowser) ...[
        const SizedBox(height: 10),
        Text(l10n.syncContinueInBrowser, textAlign: TextAlign.center),
        TextButton(
          onPressed: sync.cancelGoogleSignIn,
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
      // A phone already in sync also hands over its key: no passphrase to type.
      if (Platform.isWindows || Platform.isLinux) ...[
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: busy ? null : () => showPairingQrDialog(context),
          icon: const Icon(Icons.qr_code_2_rounded),
          label: Text(l10n.pairSignInWithPhone),
        ),
      ],
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(l10n.syncOr),
            ),
            const Expanded(child: Divider()),
          ],
        ),
      ),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        decoration: InputDecoration(labelText: l10n.syncEmail),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _password,
        obscureText: !_showPassword,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: const [AutofillHints.password],
        decoration: InputDecoration(
          labelText: l10n.syncPassword,
          suffixIcon: IconButton(
            tooltip: _showPassword ? l10n.hidePassphrase : l10n.showPassphrase,
            onPressed: () => setState(() => _showPassword = !_showPassword),
            icon: Icon(_showPassword
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: FilledButton.tonal(
              onPressed: busy
                  ? null
                  : () => _guard(
                        context,
                        () => sync.signInWithEmail(_email.text, _password.text),
                        signIn: true,
                      ),
              child: Text(l10n.syncSignIn),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: busy
                  ? null
                  : () => _guard(
                        context,
                        () => sync.createAccount(_email.text, _password.text),
                        signIn: true,
                      ),
              child: Text(l10n.syncCreateAccount),
            ),
          ),
        ],
      ),
      TextButton(
        onPressed: busy ? null : () => _resetPassword(context, sync),
        child: Text(l10n.syncForgotPassword),
      ),
    ];
  }

  Future<void> _signInWithGoogle(
    BuildContext context,
    SyncProvider sync,
  ) async {
    _waiting = sync;
    setState(() => _inBrowser = Platform.isWindows || Platform.isLinux);
    await _guard(context, sync.signInWithGoogle, signIn: true);
    _waiting = null;
    if (mounted) setState(() => _inBrowser = false);
  }

  Future<void> _resetPassword(BuildContext context, SyncProvider sync) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _error = null);
    try {
      await sync.sendPasswordReset(_email.text);
      messenger.showSnackBar(SnackBar(content: Text(l10n.syncResetSent)));
    } on SyncAuthException catch (error) {
      if (mounted) setState(() => _error = _authMessage(l10n, error));
    }
  }

  List<Widget> _setup(BuildContext context, SyncProvider sync) {
    final l10n = context.l10n;
    return [
      FutureBuilder<bool>(
        future: _setupState(sync),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.syncFailed),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _hasSyncedData = null),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(l10n.retry),
                ),
              ],
            );
          }
          return _setupFields(context, sync, snapshot.requireData);
        },
      ),
    ];
  }

  Future<bool> _setupState(SyncProvider sync) {
    final uid = sync.user!.uid;
    if (_setupUid != uid) {
      _setupUid = uid;
      _hasSyncedData = null;
    }
    return _hasSyncedData ??= sync.accountHasSyncedData();
  }

  Widget _setupFields(
    BuildContext context,
    SyncProvider sync,
    bool hasSyncedData,
  ) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hasSyncedData
            ? l10n.syncExistingPassphraseStep
            : l10n.syncPassphraseStep),
        const SizedBox(height: 12),
        TextField(
          controller: _passphrase,
          obscureText: !_showPassphrase,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: l10n.syncPassphrase,
            suffixIcon: IconButton(
              tooltip:
                  _showPassphrase ? l10n.hidePassphrase : l10n.showPassphrase,
              onPressed: () =>
                  setState(() => _showPassphrase = !_showPassphrase),
              icon: Icon(_showPassphrase
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined),
            ),
            helperText: l10n.syncPassphraseHint,
            helperMaxLines: 3,
          ),
        ),
        if (!hasSyncedData) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _confirmation,
            obscureText: !_showPassphrase,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: l10n.syncPassphraseConfirm),
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: sync.busy
              ? null
              : () => _enable(
                    context,
                    sync,
                    confirmPassphrase: !hasSyncedData,
                  ),
          icon: sync.busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_outline_rounded),
          label: Text(hasSyncedData ? l10n.syncUnlock : l10n.syncEnable),
        ),
        if (hasSyncedData)
          TextButton(
            onPressed: sync.busy ? null : () => _forgotten(context, sync),
            child: Text(l10n.syncForgotPassphrase),
          ),
      ],
    );
  }

  /// The lossless way first; starting over is the last resort.
  Future<void> _forgotten(BuildContext context, SyncProvider sync) async {
    final l10n = context.l10n;
    final startOver = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.syncForgotPassphrase),
        content: SingleChildScrollView(
          child: Text(l10n.syncForgotPassphraseBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.syncStartOver),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ],
      ),
    );
    if (startOver != true || !context.mounted) return;
    await _newPassphrase(
      context,
      title: l10n.syncStartOver,
      message: l10n.syncStartOverBody,
      action: l10n.syncStartOverAction,
      apply: sync.startOver,
    );
  }

  Future<void> _newPassphrase(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    required Future<void> Function(String passphrase) apply,
  }) async {
    final passphrase = await showDialog<String>(
      context: context,
      builder: (_) =>
          _PassphraseDialog(title: title, message: message, action: action),
    );
    if (passphrase == null || !context.mounted) return;
    await _guard(context, () => apply(passphrase));
  }

  Future<void> _enable(
    BuildContext context,
    SyncProvider sync, {
    required bool confirmPassphrase,
  }) async {
    final l10n = context.l10n;
    final passphrase = _passphrase.text;
    if (passphrase.length < 8) {
      setState(() => _error = l10n.syncPassphraseTooShort);
      return;
    }
    if (confirmPassphrase && passphrase != _confirmation.text) {
      setState(() => _error = l10n.syncPassphraseMismatch);
      return;
    }
    FocusScope.of(context).unfocus();
    await _guard(context, () => sync.enable(passphrase));
  }

  Future<void> _guard(
    BuildContext context,
    Future<void> Function() action, {
    bool signIn = false,
  }) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _error = null);
    FocusScope.of(context).unfocus();
    try {
      await action();
      if (signIn) {
        _password.clear();
      } else {
        messenger.showSnackBar(SnackBar(content: Text(l10n.syncDone)));
      }
    } on SyncAuthException catch (error) {
      debugPrint('Sync sign-in failed: $error');
      if (mounted && error.error != SyncAuthError.cancelled) {
        setState(() => _error = _authMessage(l10n, error));
      }
    } catch (error) {
      debugPrint('Sync failed: ${_describe(error)}');
      if (mounted) setState(() => _error = _syncErrorMessage(l10n, error));
    }
  }

  static String _authMessage(AppLocalizations l10n, SyncAuthException error) =>
      switch (error.error) {
        SyncAuthError.invalidCredentials => l10n.syncAuthInvalidCredentials,
        SyncAuthError.invalidEmail => l10n.syncAuthInvalidEmail,
        SyncAuthError.emailInUse => l10n.syncAuthEmailInUse,
        SyncAuthError.weakPassword => l10n.syncAuthWeakPassword,
        SyncAuthError.tooManyRequests => l10n.syncAuthTooManyRequests,
        SyncAuthError.network => l10n.syncAuthNetwork,
        SyncAuthError.cancelled || SyncAuthError.unknown => l10n.syncAuthFailed,
      };
}

/// Asks twice for a new passphrase and returns it.
class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({
    required this.title,
    required this.message,
    required this.action,
  });
  final String title;
  final String message;
  final String action;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _passphrase = TextEditingController();
  final _confirmation = TextEditingController();
  bool _visible = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    final passphrase = _passphrase.text;
    final error = passphrase.length < 8
        ? l10n.syncPassphraseTooShort
        : passphrase != _confirmation.text
            ? l10n.syncPassphraseMismatch
            : null;
    if (error == null) return Navigator.of(context).pop(passphrase);
    setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.message),
            const SizedBox(height: 12),
            TextField(
              controller: _passphrase,
              obscureText: !_visible,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.syncNewPassphrase,
                suffixIcon: IconButton(
                  tooltip: _visible ? l10n.hidePassphrase : l10n.showPassphrase,
                  onPressed: () => setState(() => _visible = !_visible),
                  icon: Icon(_visible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _confirmation,
              obscureText: !_visible,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.syncPassphraseConfirm,
                errorText: _error,
                errorMaxLines: 2,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}
