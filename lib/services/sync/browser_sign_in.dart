import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Google sign-in through the computer's browser: no plugin offers one on
/// Windows or Linux.
///
/// A page of ours signs in, then posts the identity token to this computer
/// only, with the secret it was opened with.
class BrowserSignIn {
  BrowserSignIn({
    required this.page,
    required this.open,
    this.timeout = const Duration(minutes: 5),
  });

  final Uri page;
  final Future<bool> Function(Uri uri) open;
  final Duration timeout;

  static const _longestBody = 16 * 1024;

  final _token = Completer<String?>();

  /// Stops waiting: [idToken] then returns null.
  void cancel() {
    if (!_token.isCompleted) _token.complete(null);
  }

  /// The Google identity token, or null when cancelled or never answered.
  Future<String?> idToken() async {
    final random = Random.secure();
    final state =
        base64UrlEncode([for (var i = 0; i < 32; i++) random.nextInt(256)])
            .replaceAll('=', '');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      server.listen(
          (request) => unawaited(_answer(request, state).catchError((_) {})));
      final opened = await open(
          page.replace(fragment: 'port=${server.port}&state=$state'));
      if (!opened) throw const FileSystemException('No browser to open');
      return await _token.future.timeout(timeout, onTimeout: () => null);
    } finally {
      // Lets the last page reach the browser.
      unawaited(server.close());
    }
  }

  Future<void> _answer(HttpRequest request, String state) async {
    final response = request.response;
    String? token;
    if (request.method == 'POST' && request.contentLength <= _longestBody) {
      final body = BytesBuilder(copy: false);
      await for (final chunk in request) {
        body.add(chunk);
        if (body.length > _longestBody) break;
      }
      if (body.length <= _longestBody) {
        final fields = Uri.splitQueryString(
            utf8.decode(body.takeBytes(), allowMalformed: true));
        if (fields['state'] == state) token = fields['idToken'];
      }
    }
    final accepted = token != null && token.isNotEmpty;
    response
      ..statusCode = accepted ? HttpStatus.ok : HttpStatus.badRequest
      ..headers.contentType = ContentType.html
      ..headers.set('cache-control', 'no-store')
      ..headers.set('connection', 'close')
      ..write('<!doctype html><meta charset="utf-8"><title>MusicStream</title>'
          '<p style="font:18px system-ui;text-align:center;margin-top:20vh">'
          '${accepted ? 'MusicStream ✓' : 'MusicStream ✗'}<br>'
          'Vous pouvez fermer cette page. · You can close this page.</p>');
    await response.close();
    if (accepted && !_token.isCompleted) _token.complete(token);
  }
}
