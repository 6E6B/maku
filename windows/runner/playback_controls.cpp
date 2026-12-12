#include "playback_controls.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <optional>
#include <string>

namespace {
using flutter::EncodableMap;
using flutter::EncodableValue;
using winrt::Windows::Media::MediaPlaybackStatus;
using winrt::Windows::Media::MediaPlaybackType;
using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsButton;
using winrt::Windows::Media::SystemMediaTransportControlsTimelineProperties;

constexpr UINT kMediaAction = WM_APP + 41;
enum Action : WPARAM { kPlay, kPause, kNext, kSeek };

const EncodableValue* Field(const EncodableMap& map, const char* name) {
  const auto it = map.find(EncodableValue(name));
  return it == map.end() ? nullptr : &it->second;
}

bool Flag(const EncodableMap& map, const char* name) {
  const auto* value = Field(map, name);
  return value && std::holds_alternative<bool>(*value) && std::get<bool>(*value);
}

std::string String(const EncodableMap& map, const char* name) {
  const auto* value = Field(map, name);
  return value && std::holds_alternative<std::string>(*value)
             ? std::get<std::string>(*value) : std::string();
}

double Number(const EncodableMap& map, const char* name, double fallback) {
  const auto* value = Field(map, name);
  return value && std::holds_alternative<double>(*value) ? std::get<double>(*value) : fallback;
}

// Picture in picture: width of the floating window in logical pixels, and its
// gap to the edges of the screen.
constexpr int kPipWidth = 480;
constexpr int kPipMargin = 24;
constexpr LONG_PTR kCaption = WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX;

int64_t Millis(const EncodableMap& map, const char* name) {
  const auto* value = Field(map, name);
  if (value && std::holds_alternative<int64_t>(*value)) return std::get<int64_t>(*value);
  if (value && std::holds_alternative<int32_t>(*value)) return std::get<int32_t>(*value);
  return 0;
}
}  // namespace

class PlaybackControls::State {
 public:
  State(HWND window, flutter::BinaryMessenger* messenger)
      : window_(window),
        playback_(messenger, "maku/playback", &flutter::StandardMethodCodec::GetInstance()),
        window_channel_(messenger, "maku/window", &flutter::StandardMethodCodec::GetInstance()) {
    playback_.SetMethodCallHandler([this](const auto& call, auto result) {
      try {
        if (call.method_name() == "enter") {
          Enter();
        } else if (call.method_name() == "update") {
          if (const auto* map = std::get_if<EncodableMap>(call.arguments())) Update(*map);
        } else if (call.method_name() == "leave") {
          Leave();
        } else {
          result->NotImplemented();
          return;
        }
        result->Success();
      } catch (const winrt::hresult_error&) {
        result->Error("playback", "Windows media controls are unavailable.");
      }
    });
    window_channel_.SetMethodCallHandler([this](const auto& call, auto result) {
      const auto& method = call.method_name();
      if (method == "setFullscreen") {
        if (const auto* value = std::get_if<bool>(call.arguments())) Fullscreen(*value);
        result->Success();
      } else if (method == "enterPip") {
        const auto* map = std::get_if<EncodableMap>(call.arguments());
        result->Success(EncodableValue(EnterPip(map ? Number(*map, "aspect", 16.0 / 9.0) : 16.0 / 9.0)));
      } else if (method == "exitPip") {
        ExitPip();
        result->Success();
      } else if (method == "startDrag") {
        // Answer first: the move loop below runs until the button goes up.
        result->Success();
        StartDrag();
      } else {
        result->NotImplemented();
      }
    });
  }

  ~State() {
    playback_.SetMethodCallHandler(nullptr);
    window_channel_.SetMethodCallHandler(nullptr);
    Leave();
  }

  bool Dispatch(UINT message, WPARAM action, LPARAM position) {
    if (message == WM_SIZING && pip_) {
      KeepAspect(action, reinterpret_cast<RECT*>(position));
      return false;
    }
    if (message != kMediaAction) return false;
    if (!controls_) return true;
    switch (action) {
      case kPlay: playback_.InvokeMethod("play", nullptr); break;
      case kPause: playback_.InvokeMethod("pause", nullptr); break;
      case kNext: playback_.InvokeMethod("next", nullptr); break;
      case kSeek:
        playback_.InvokeMethod("seek", std::make_unique<EncodableValue>(static_cast<int64_t>(position)));
        break;
    }
    return true;
  }

 private:
  void Enter() {
    if (controls_) return;
    const auto factory = winrt::get_activation_factory<SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(factory->GetForWindow(window_, winrt::guid_of<SystemMediaTransportControls>(), winrt::put_abi(controls_)));
    controls_.IsEnabled(true);
    controls_.IsPlayEnabled(true);
    controls_.IsPauseEnabled(true);
    button_ = controls_.ButtonPressed(winrt::auto_revoke, [window = window_](auto&&, const auto& args) {
      switch (args.Button()) {
        case SystemMediaTransportControlsButton::Play: PostMessage(window, kMediaAction, kPlay, 0); break;
        case SystemMediaTransportControlsButton::Pause:
        case SystemMediaTransportControlsButton::Stop: PostMessage(window, kMediaAction, kPause, 0); break;
        case SystemMediaTransportControlsButton::Next: PostMessage(window, kMediaAction, kNext, 0); break;
        default: break;
      }
    });
    seek_ = controls_.PlaybackPositionChangeRequested(winrt::auto_revoke, [window = window_](auto&&, const auto& args) {
      const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(args.RequestedPlaybackPosition()).count();
      PostMessage(window, kMediaAction, kSeek, static_cast<LPARAM>(ms));
    });
  }

  void Update(const EncodableMap& map) {
    const bool playing = Flag(map, "playing");
    if (playing != inhibiting_) {
      SetThreadExecutionState(playing ? ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED : ES_CONTINUOUS);
      inhibiting_ = playing;
    }
    if (!controls_) return;
    const auto title = String(map, "title");
    const auto episode = String(map, "episode");
    const auto artwork = String(map, "artwork");
    if (title != title_ || episode != episode_ || artwork != artwork_) {
      auto display = controls_.DisplayUpdater();
      display.ClearAll();
      display.Type(MediaPlaybackType::Video);
      display.VideoProperties().Title(winrt::to_hstring(title));
      display.VideoProperties().Subtitle(winrt::to_hstring(episode));
      if (artwork.rfind("https://", 0) == 0) {
        display.Thumbnail(winrt::Windows::Storage::Streams::RandomAccessStreamReference::CreateFromUri(
            winrt::Windows::Foundation::Uri(winrt::to_hstring(artwork))));
      }
      display.Update();
      title_ = title;
      episode_ = episode;
      artwork_ = artwork;
    }
    controls_.IsNextEnabled(Flag(map, "canNext"));
    controls_.PlaybackStatus(playing ? MediaPlaybackStatus::Playing : MediaPlaybackStatus::Paused);
    SystemMediaTransportControlsTimelineProperties timeline;
    timeline.StartTime({});
    timeline.MinSeekTime({});
    const auto end = std::chrono::milliseconds(Millis(map, "duration"));
    timeline.EndTime(end);
    timeline.MaxSeekTime(end);
    timeline.Position(std::chrono::milliseconds(Millis(map, "position")));
    controls_.UpdateTimelineProperties(timeline);
  }

  void Leave() noexcept {
    if (inhibiting_) SetThreadExecutionState(ES_CONTINUOUS);
    inhibiting_ = false;
    try {
      if (controls_) {
        seek_.revoke();
        button_.revoke();
        controls_.PlaybackStatus(MediaPlaybackStatus::Closed);
        controls_.IsEnabled(false);
        controls_.DisplayUpdater().ClearAll();
        controls_ = nullptr;
      }
    } catch (...) {
      controls_ = nullptr;
    }
  }

  void Fullscreen(bool enabled) {
    if (enabled == placement_.has_value()) return;
    if (enabled) {
      WINDOWPLACEMENT placement{};
      placement.length = sizeof(placement);
      MONITORINFO monitor{};
      monitor.cbSize = sizeof(monitor);
      if (!GetWindowPlacement(window_, &placement) ||
          !GetMonitorInfo(MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &monitor)) return;
      placement_ = placement;
      style_ = GetWindowLongPtr(window_, GWL_STYLE);
      SetWindowLongPtr(window_, GWL_STYLE, style_ & ~WS_OVERLAPPEDWINDOW);
      const auto& rect = monitor.rcMonitor;
      SetWindowPos(window_, HWND_TOP, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, SWP_FRAMECHANGED);
    } else {
      SetWindowLongPtr(window_, GWL_STYLE, style_);
      SetWindowPlacement(window_, &*placement_);
      SetWindowPos(window_, nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
      placement_.reset();
    }
  }

  // Shrinks the window to a small, captionless video of the given width over
  // height in the bottom-right corner of its screen, above other windows.
  bool EnterPip(double aspect) {
    if (!std::isfinite(aspect) || aspect <= 0) aspect = 16.0 / 9.0;
    aspect = std::clamp(aspect, 0.5, 2.4);
    if (!pip_) {
      Fullscreen(false);
      WINDOWPLACEMENT placement{};
      placement.length = sizeof(placement);
      if (!GetWindowPlacement(window_, &placement)) return false;
      pip_placement_ = placement;
      pip_style_ = GetWindowLongPtr(window_, GWL_STYLE);
      if (IsZoomed(window_)) ShowWindow(window_, SW_RESTORE);
      SetWindowLongPtr(window_, GWL_STYLE, pip_style_ & ~kCaption);
    }
    pip_ = aspect;

    const HMONITOR monitor = MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST);
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfo(monitor, &info)) return false;
    const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    const int logical = aspect >= 1 ? kPipWidth : static_cast<int>(kPipWidth * aspect);
    const int width = MulDiv(logical, dpi, 96);
    const int height = static_cast<int>(std::lround(width / aspect));
    RECT frame{0, 0, width, height};
    AdjustWindowRectEx(&frame, static_cast<DWORD>(GetWindowLongPtr(window_, GWL_STYLE)), FALSE,
                       static_cast<DWORD>(GetWindowLongPtr(window_, GWL_EXSTYLE)));
    const int outer_width = frame.right - frame.left;
    const int outer_height = frame.bottom - frame.top;
    const int margin = MulDiv(kPipMargin, dpi, 96);
    const auto& area = info.rcWork;
    SetWindowPos(window_, HWND_TOPMOST, area.right - outer_width - margin, area.bottom - outer_height - margin,
                 outer_width, outer_height, SWP_FRAMECHANGED | SWP_SHOWWINDOW);
    return true;
  }

  void ExitPip() {
    if (!pip_) return;
    pip_.reset();
    SetWindowLongPtr(window_, GWL_STYLE, pip_style_);
    SetWindowPos(window_, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_FRAMECHANGED);
    if (pip_placement_) SetWindowPlacement(window_, &*pip_placement_);
    pip_placement_.reset();
  }

  // Moves the window with the held button, as its caption would. The Flutter
  // view loses the button release to the move loop, so it gets one after.
  void StartDrag() {
    ReleaseCapture();
    SendMessage(window_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
    if (HWND view = GetWindow(window_, GW_CHILD)) {
      POINT point;
      GetCursorPos(&point);
      ScreenToClient(view, &point);
      SendMessage(view, WM_LBUTTONUP, 0, MAKELPARAM(point.x, point.y));
    }
  }

  // Resizing the floating window keeps the picture's shape.
  void KeepAspect(WPARAM edge, RECT* rect) {
    RECT frame{0, 0, 0, 0};
    AdjustWindowRectEx(&frame, static_cast<DWORD>(GetWindowLongPtr(window_, GWL_STYLE)), FALSE,
                       static_cast<DWORD>(GetWindowLongPtr(window_, GWL_EXSTYLE)));
    const int extra_width = frame.right - frame.left;
    const int extra_height = frame.bottom - frame.top;
    const int width = rect->right - rect->left - extra_width;
    const int height = rect->bottom - rect->top - extra_height;
    if (edge == WMSZ_TOP || edge == WMSZ_BOTTOM) {
      rect->right = rect->left + static_cast<LONG>(std::lround(height * *pip_)) + extra_width;
      return;
    }
    const LONG fitted = static_cast<LONG>(std::lround(width / *pip_)) + extra_height;
    if (edge == WMSZ_TOPLEFT || edge == WMSZ_TOPRIGHT) {
      rect->top = rect->bottom - fitted;
    } else {
      rect->bottom = rect->top + fitted;
    }
  }

  HWND window_;
  flutter::MethodChannel<EncodableValue> playback_;
  flutter::MethodChannel<EncodableValue> window_channel_;
  SystemMediaTransportControls controls_{nullptr};
  SystemMediaTransportControls::ButtonPressed_revoker button_;
  SystemMediaTransportControls::PlaybackPositionChangeRequested_revoker seek_;
  std::optional<WINDOWPLACEMENT> placement_;
  LONG_PTR style_ = 0;
  // While in picture in picture: the picture's aspect, and how to go back.
  std::optional<double> pip_;
  std::optional<WINDOWPLACEMENT> pip_placement_;
  LONG_PTR pip_style_ = 0;
  bool inhibiting_ = false;
  std::string title_, episode_, artwork_;
};

PlaybackControls::PlaybackControls(HWND window, flutter::BinaryMessenger* messenger)
    : state_(std::make_unique<State>(window, messenger)) {}

PlaybackControls::~PlaybackControls() = default;

bool PlaybackControls::HandleMessage(UINT message, WPARAM action, LPARAM position) {
  return state_->Dispatch(message, action, position);
}
