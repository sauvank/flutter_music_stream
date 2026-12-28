#pragma once

// MusicStream addition: describes the current track to Windows (volume panel,
// lock screen, Wallpaper Engine...). MediaPlayer already registers itself with
// the system media controls; it only lacks a title to show.

#include <cstdint>
#include <iostream>
#include <memory>
#include <mutex>
#include <string>

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Media.Playback.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

class NowPlaying {
 public:
  using Item = winrt::Windows::Media::Playback::MediaPlaybackItem;
  using Thumbnail = winrt::Windows::Storage::Streams::RandomAccessStreamReference;

  // Replaces the description. Returns its number, which SetThumbnail needs.
  uint64_t Set(std::wstring title, std::wstring artist, std::wstring album) {
    std::lock_guard<std::mutex> lock(mutex_);
    title_ = std::move(title);
    artist_ = std::move(artist);
    album_ = std::move(album);
    thumbnail_ = nullptr;
    return ++revision_;
  }

  // False when another track replaced the one the artwork was read for.
  bool SetThumbnail(uint64_t revision, Thumbnail const& thumbnail) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (revision != revision_) return false;
    thumbnail_ = thumbnail;
    return true;
  }

  // Safe from any thread. A null item is ignored.
  void ApplyTo(Item const& item) {
    if (!item) return;
    std::lock_guard<std::mutex> lock(mutex_);
    if (title_.empty()) return;
    try {
      auto properties = item.GetDisplayProperties();
      properties.Type(winrt::Windows::Media::MediaPlaybackType::Music);
      properties.MusicProperties().Title(title_);
      properties.MusicProperties().Artist(artist_);
      properties.MusicProperties().AlbumTitle(album_);
      properties.Thumbnail(thumbnail_);
      item.ApplyDisplayProperties(properties);
    } catch (winrt::hresult_error const& ex) {
      std::cerr << "[just_audio_windows] Now playing error: "
                << winrt::to_string(ex.message()) << std::endl;
    }
  }

  // Shared with the artwork callback, which may outlive a player.
  static std::shared_ptr<NowPlaying> const& Shared() {
    static auto const shared = std::make_shared<NowPlaying>();
    return shared;
  }

 private:
  std::mutex mutex_;
  std::wstring title_;
  std::wstring artist_;
  std::wstring album_;
  Thumbnail thumbnail_{nullptr};
  uint64_t revision_ = 0;
};
