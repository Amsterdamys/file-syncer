#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "reveal.h"
#include "utils.h"

UINT QuitRequestMessage() {
  static const UINT message =
      ::RegisterWindowMessageW(L"dev.screensync.file-syncer.quit");
  return message;
}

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "screensync/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "show") {
          BringForward();
          result->Success();
        } else if (call.method_name() == "reveal") {
          const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          const std::string* folder = nullptr;
          const flutter::EncodableList* names = nullptr;
          if (arguments != nullptr) {
            auto found = arguments->find(flutter::EncodableValue("folder"));
            if (found != arguments->end()) {
              folder = std::get_if<std::string>(&found->second);
            }
            found = arguments->find(flutter::EncodableValue("names"));
            if (found != arguments->end()) {
              names = std::get_if<flutter::EncodableList>(&found->second);
            }
          }
          if (folder == nullptr || folder->empty() || names == nullptr) {
            result->Error("arguments", "A folder and names are needed.");
            return;
          }
          std::vector<std::wstring> wide_names;
          for (const flutter::EncodableValue& name : *names) {
            const std::string* text = std::get_if<std::string>(&name);
            if (text != nullptr && !text->empty()) {
              wide_names.push_back(Utf16FromUtf8(*text));
            }
          }
          RevealInExplorer(Utf16FromUtf8(*folder), std::move(wide_names));
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "quit") {
          result->Success();
          // Not from inside this call: closing takes the engine down, and
          // the engine is still busy answering.
          quitting_ = true;
          ::PostMessage(GetHandle(), WM_CLOSE, 0, 0);
        } else {
          result->NotImplemented();
        }
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::BringForward() {
  HWND window = GetHandle();
  if (window == nullptr) {
    return;
  }
  // Started minimised (at login), the window is shown for the first time
  // only when Flutter has drawn its first frame. A wish to see it that
  // comes before that would be undone there: the window would be shown
  // here and minimised a moment later. From now on it is shown as a window.
  SetShowCommand(SW_SHOWNORMAL);
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
  if (::GetForegroundWindow() != window) {
    FLASHWINFO flash = {};
    flash.cbSize = sizeof(flash);
    flash.hwnd = window;
    flash.dwFlags = FLASHW_TRAY | FLASHW_TIMERNOFG;
    ::FlashWindowEx(&flash);
  }
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // The close button, Alt+F4 and the taskbar's "Close window" all arrive
  // here. Until the app itself asked to quit they only minimise.
  if (message == WM_CLOSE && !quitting_) {
    ::ShowWindow(hwnd, SW_MINIMIZE);
    return 0;
  }

  // Another copy was started with --quit: the app is asked to quit the way
  // its own Quit does, so that it stops announcing itself first.
  if (message == QuitRequestMessage() && message != 0) {
    if (window_channel_) {
      window_channel_->InvokeMethod("quit", nullptr);
    }
    return 0;
  }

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
