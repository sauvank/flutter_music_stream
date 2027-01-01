import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_reader_app/services/sync/browser_sign_in.dart';

void main() {
  final page = Uri.parse('https://example.com/pc/login');

  test('only the page it opened can hand over a token', () async {
    final opened = Completer<Uri>();
    final signIn = BrowserSignIn(
      page: page,
      open: (uri) async {
        opened.complete(uri);
        return true;
      },
    );
    String? token;
    final done = signIn.idToken().then((value) => token = value);
    final uri = await opened.future;
    expect(uri.replace(fragment: ''), page.replace(fragment: ''));
    final asked = Uri.splitQueryString(uri.fragment);

    Future<int?> post(Map<String, String> fields) async => (await Dio().post(
          'http://127.0.0.1:${asked['port']}/',
          data: fields,
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            validateStatus: (_) => true,
          ),
        ))
            .statusCode;

    expect(await post({'state': 'x' * 43, 'idToken': 'evil'}),
        HttpStatus.badRequest);
    expect(await post({'idToken': 'evil'}), HttpStatus.badRequest);
    expect(await post({'state': asked['state']!, 'idToken': 'x' * 20000}),
        HttpStatus.badRequest);
    expect(token, isNull);

    expect(await post({'state': asked['state']!, 'idToken': 'good+/='}),
        HttpStatus.ok);
    await done;
    expect(token, 'good+/=');
  });

  test('gives up when cancelled or left unanswered', () async {
    final cancelled = BrowserSignIn(page: page, open: (_) async => true);
    final waiting = cancelled.idToken();
    cancelled.cancel();
    expect(await waiting, isNull);
    final slow = BrowserSignIn(
      page: page,
      open: (_) async => true,
      timeout: const Duration(milliseconds: 20),
    );
    expect(await slow.idToken(), isNull);
  });
}
