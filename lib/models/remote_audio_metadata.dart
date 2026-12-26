import '../services/audio_metadata_service.dart';

class RemoteAudioMetadata {
  const RemoteAudioMetadata({
    required this.title,
    required this.artist,
    this.album,
    this.artworkPath,
    this.tags,
  });

  final String title;
  final String artist;
  final String? album;
  final String? artworkPath;

  /// All that the file says; null when only its name could be used.
  final AudioMetadata? tags;
}
