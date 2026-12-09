#include "media_controls.h"

// Klasická COM rozhraní (ISystemMediaTransportControlsInterop) v C++/WinRT.
#include <unknwn.h>

#include <SystemMediaTransportControlsInterop.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <chrono>
#include <cstdint>
#include <string>
#include <variant>

namespace {

using winrt::Windows::Media::MediaPlaybackStatus;
using winrt::Windows::Media::MediaPlaybackType;
using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsButton;
using winrt::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using winrt::Windows::Media::SystemMediaTransportControlsTimelineProperties;
using winrt::Windows::Media::PlaybackPositionChangeRequestedEventArgs;

const flutter::EncodableValue* Find(const flutter::EncodableMap& map,
                                    const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end() || it->second.IsNull()) return nullptr;
  return &it->second;
}

std::string GetString(const flutter::EncodableMap& map, const char* key) {
  const auto* v = Find(map, key);
  if (v == nullptr) return std::string();
  if (const auto* s = std::get_if<std::string>(v)) return *s;
  return std::string();
}

bool GetBool(const flutter::EncodableMap& map, const char* key) {
  const auto* v = Find(map, key);
  if (v == nullptr) return false;
  if (const auto* b = std::get_if<bool>(v)) return *b;
  return false;
}

int64_t GetInt(const flutter::EncodableMap& map, const char* key) {
  const auto* v = Find(map, key);
  if (v == nullptr) return 0;
  if (const auto* i = std::get_if<int32_t>(v)) return *i;
  if (const auto* l = std::get_if<int64_t>(v)) return *l;
  return 0;
}

const char* ButtonName(WPARAM button) {
  switch (static_cast<SystemMediaTransportControlsButton>(button)) {
    case SystemMediaTransportControlsButton::Play:
      return "play";
    case SystemMediaTransportControlsButton::Pause:
      return "pause";
    case SystemMediaTransportControlsButton::Stop:
      return "stop";
    case SystemMediaTransportControlsButton::Next:
      return "next";
    case SystemMediaTransportControlsButton::Previous:
      return "previous";
    case SystemMediaTransportControlsButton::FastForward:
      return "fastForward";
    case SystemMediaTransportControlsButton::Rewind:
      return "rewind";
    default:
      return nullptr;
  }
}

}  // namespace

struct MediaControls::Impl {
  HWND window = nullptr;
  SystemMediaTransportControls smtc{nullptr};
  winrt::event_token button_token{};
  winrt::event_token seek_token{};
  std::string title, artist, album, art_uri;

  bool Init() {
    try {
      auto interop = winrt::get_activation_factory<
          SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
      winrt::check_hresult(interop->GetForWindow(
          window, winrt::guid_of<SystemMediaTransportControls>(),
          winrt::put_abi(smtc)));
      smtc.IsPlayEnabled(true);
      smtc.IsPauseEnabled(true);
      smtc.IsStopEnabled(true);
      smtc.IsNextEnabled(true);
      smtc.IsPreviousEnabled(true);
      smtc.IsEnabled(false);  // Zapne se s první skladbou.
      HWND hwnd = window;
      // Události chodí z cizího vlákna: předáme je hlavnímu vláknu oknem,
      // kanál Flutteru se smí volat jen z něj.
      button_token = smtc.ButtonPressed(
          [hwnd](const SystemMediaTransportControls&,
                 const SystemMediaTransportControlsButtonPressedEventArgs&
                     args) {
            ::PostMessage(hwnd, MediaControls::kButtonMessage,
                          static_cast<WPARAM>(args.Button()), 0);
          });
      seek_token = smtc.PlaybackPositionChangeRequested(
          [hwnd](const SystemMediaTransportControls&,
                 const PlaybackPositionChangeRequestedEventArgs& args) {
            const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                                args.RequestedPlaybackPosition())
                                .count();
            ::PostMessage(hwnd, MediaControls::kSeekMessage, 0,
                          static_cast<LPARAM>(ms));
          });
      return true;
    } catch (...) {
      smtc = nullptr;
      return false;
    }
  }

  void Update(const flutter::EncodableMap& args) {
    if (!smtc) return;
    try {
      const auto new_title = GetString(args, "title");
      const auto new_artist = GetString(args, "artist");
      const auto new_album = GetString(args, "album");
      const auto new_art = GetString(args, "artUri");
      smtc.IsEnabled(true);
      if (new_title != title || new_artist != artist || new_album != album ||
          new_art != art_uri) {
        title = new_title;
        artist = new_artist;
        album = new_album;
        art_uri = new_art;
        auto updater = smtc.DisplayUpdater();
        updater.ClearAll();
        updater.Type(MediaPlaybackType::Music);
        auto music = updater.MusicProperties();
        music.Title(winrt::to_hstring(title));
        music.Artist(winrt::to_hstring(artist));
        music.AlbumTitle(winrt::to_hstring(album));
        if (art_uri.rfind("http://", 0) == 0 ||
            art_uri.rfind("https://", 0) == 0) {
          try {
            updater.Thumbnail(
                winrt::Windows::Storage::Streams::RandomAccessStreamReference::
                    CreateFromUri(winrt::Windows::Foundation::Uri(
                        winrt::to_hstring(art_uri))));
          } catch (...) {
            // Bez obrázku.
          }
        }
        updater.Update();
      }
      smtc.IsNextEnabled(GetBool(args, "hasNext"));
      smtc.IsPreviousEnabled(GetBool(args, "hasPrevious"));
      smtc.PlaybackStatus(GetBool(args, "playing") ? MediaPlaybackStatus::Playing
                                                   : MediaPlaybackStatus::Paused);

      const auto duration = std::chrono::milliseconds(GetInt(args, "durationMs"));
      const auto position = std::chrono::milliseconds(GetInt(args, "positionMs"));
      SystemMediaTransportControlsTimelineProperties timeline;
      timeline.StartTime(winrt::Windows::Foundation::TimeSpan::zero());
      timeline.MinSeekTime(winrt::Windows::Foundation::TimeSpan::zero());
      timeline.EndTime(duration);
      timeline.MaxSeekTime(duration);
      timeline.Position(position);
      smtc.UpdateTimelineProperties(timeline);
    } catch (...) {
      // SMTC nesmí shodit appku.
    }
  }

  void Clear() {
    if (!smtc) return;
    try {
      title.clear();
      artist.clear();
      album.clear();
      art_uri.clear();
      smtc.PlaybackStatus(MediaPlaybackStatus::Stopped);
      smtc.DisplayUpdater().ClearAll();
      smtc.DisplayUpdater().Update();
      smtc.IsEnabled(false);
    } catch (...) {
    }
  }

  ~Impl() {
    if (!smtc) return;
    try {
      smtc.ButtonPressed(button_token);
      smtc.PlaybackPositionChangeRequested(seek_token);
      smtc.IsEnabled(false);
    } catch (...) {
    }
  }
};

MediaControls::MediaControls(flutter::BinaryMessenger* messenger, HWND window)
    : impl_(std::make_unique<Impl>()) {
  impl_->window = window;
  const bool ready = impl_->Init();
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "musicore/media_controls",
      &flutter::StandardMethodCodec::GetInstance());
  Impl* impl = impl_.get();
  channel_->SetMethodCallHandler(
      [impl, ready](const flutter::MethodCall<flutter::EncodableValue>& call,
                    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                        result) {
        const auto& name = call.method_name();
        if (name == "update") {
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            impl->Update(*args);
          }
          result->Success(flutter::EncodableValue(ready));
        } else if (name == "clear") {
          impl->Clear();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}

MediaControls::~MediaControls() {
  if (channel_) channel_->SetMethodCallHandler(nullptr);
}

void MediaControls::OnButtonMessage(WPARAM button) {
  const char* name = ButtonName(button);
  if (name == nullptr || !channel_) return;
  channel_->InvokeMethod(
      "button", std::make_unique<flutter::EncodableValue>(std::string(name)));
}

void MediaControls::OnSeekMessage(LPARAM position_ms) {
  if (!channel_) return;
  channel_->InvokeMethod("seek", std::make_unique<flutter::EncodableValue>(
                                     static_cast<int64_t>(position_ms)));
}
