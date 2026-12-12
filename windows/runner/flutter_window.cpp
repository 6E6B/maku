#include "flutter_window.h"

#include <optional>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <winrt/base.h>
#include "resource.h"

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  playback_ = std::make_unique<PlaybackControls>(GetHandle(), flutter_controller_->engine()->messenger());
  flutter::MethodChannel<flutter::EncodableValue> notifications(
      flutter_controller_->engine()->messenger(), "maku/notifications",
      &flutter::StandardMethodCodec::GetInstance());
  notifications.SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* text = std::get_if<flutter::EncodableList>(call.arguments());
    if (call.method_name() != "show" || !text || text->size() != 2) {
      result->NotImplemented();
      return;
    }
    const auto* title = std::get_if<std::string>(&(*text)[0]);
    const auto* body = std::get_if<std::string>(&(*text)[1]);
    NOTIFYICONDATAW icon{};
    icon.cbSize = sizeof(icon);
    icon.hWnd = GetHandle();
    icon.uID = 1;
    icon.uFlags = NIF_INFO | NIF_ICON | NIF_TIP;
    icon.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
    wcscpy_s(icon.szTip, L"Maku");
    icon.dwInfoFlags = NIIF_INFO;
    if (title && body) {
      wcsncpy_s(icon.szInfoTitle, winrt::to_hstring(*title).c_str(), _TRUNCATE);
      wcsncpy_s(icon.szInfo, winrt::to_hstring(*body).c_str(), _TRUNCATE);
    }
    const bool shown = title && body &&
        (Shell_NotifyIconW(NIM_MODIFY, &icon) || Shell_NotifyIconW(NIM_ADD, &icon));
    result->Success(flutter::EncodableValue(shown));
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = GetHandle();
  icon.uID = 1;
  Shell_NotifyIconW(NIM_DELETE, &icon);
  playback_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (playback_ && playback_->HandleMessage(message, wparam, lparam)) return 0;

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
