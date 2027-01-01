import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/book_guide.dart';
import '../models/music_track.dart';

/// Finds the guide prepared for an audiobook: `Book.guide.json` beside
/// `Book.m4b` on its server. A copy stays on the device for offline use.
class BookGuideService {
  BookGuideService({Dio? dio, Future<Directory> Function()? directory})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            )),
        _directory = directory ?? getApplicationSupportDirectory;

  final Dio _dio;
  final Future<Directory> Function() _directory;

  /// Where the guide of [track] would be, or null when it has no server.
  static Uri? addressOf(MusicTrack track) {
    final source = track.sourceUri ?? track.uri;
    if (!RegExp('^https?://').hasMatch(source)) return null;
    // On the text, not the decoded path: file names may hold a literal "%".
    final address = source.replaceFirst(RegExp(r'\.[^./?#]+$'), '.guide.json');
    return address == source ? null : Uri.tryParse(address);
  }

  /// Where [image] of the guide at [address] is. Null for anything but a plain
  /// picture name: the guide must not choose what else gets requested.
  static Uri? sceneAddress(Uri address, String image) =>
      _beside(address, image, 'jpg|jpeg|png|webp');

  /// Same for the text of the book.
  static Uri? textAddress(Uri address, String file) =>
      _beside(address, file, 'json');

  static Uri? _beside(Uri address, String file, String types) {
    if (!RegExp('^[\\w-]+\\.($types)\$').hasMatch(file)) return null;
    final folder =
        '$address'.replaceFirst(RegExp(r'\.guide\.json$'), '.scenes/');
    return folder == '$address' ? null : Uri.tryParse('$folder$file');
  }

  /// A picture of the guide, from its copy on the device when there is one.
  Future<Uint8List> scene(
    Uri address, {
    Map<String, String> headers = const {},
  }) async {
    final key = sha256.convert(utf8.encode('$address')).toString();
    final copy =
        File(p.join((await _directory()).path, 'guides', 'scenes', key));
    if (await copy.exists()) return copy.readAsBytes();
    final response = await _dio.get<List<int>>(
      address.toString(),
      options: Options(headers: headers, responseType: ResponseType.bytes),
    );
    final bytes = Uint8List.fromList(response.data!);
    await copy.parent.create(recursive: true);
    // Renamed once whole: a cut download must not pass for a picture.
    final partial = File('${copy.path}.part');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(copy.path);
    return bytes;
  }

  /// Null when the book has no guide. Throws when that cannot be told: the
  /// server is out of reach and no copy was kept.
  Future<BookGuide?> load(
    Uri address, {
    Map<String, String> headers = const {},
  }) async {
    final key = sha256.convert(utf8.encode('$address')).toString();
    final copy = File(p.join((await _directory()).path, 'guides', '$key.json'));
    try {
      final response = await _dio.get<String>(
        address.toString(),
        options: Options(
          headers: headers,
          responseType: ResponseType.plain,
          validateStatus: (status) => status == 200 || status == 404,
        ),
      );
      if (response.statusCode == 404) return null;
      final source = response.data ?? '';
      final guide = await compute(BookGuide.parse, source);
      await copy.parent.create(recursive: true);
      await copy.writeAsString(source, flush: true);
      return guide;
    } catch (error) {
      if (!await copy.exists()) rethrow;
      debugPrint('Book guide read from its copy: ${error.runtimeType}');
      return compute(BookGuide.parse, await copy.readAsString());
    }
  }
}
