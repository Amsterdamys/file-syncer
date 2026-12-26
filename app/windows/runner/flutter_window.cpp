#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"
#include "reveal.h"
#include "utils.h"

namespace {

// What the icon next to the clock sends this window.
constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayIconId = 1;
constexpr UINT kTrayOpen = 1;
constexpr UINT kTrayQuit = 2;

// Sent to every window when Explorer starts again: the icons next to the
// clock are gone then and must be put back.
UINT TaskbarCreatedMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"TaskbarCreated");
  return message;
}

}  // namespace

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

  // The whole window is the place to drop files on: what is dragged over
  // Flutter's view inside it is asked of this window.
  drops_ = std::make_unique<FileDrops>(
      GetHandle(), flutter_controller_->engine()->messenger());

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
        } else if (call.method_name() == "tray") {
          const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (arguments != nullptr) {
            auto found = arguments->find(flutter::EncodableValue("open"));
            if (found != arguments->end()) {
              if (const auto* text = std::get_if<std::string>(&found->second)) {
                tray_open_ = Utf16FromUtf8(*text);
              }
            }
            found = arguments->find(flutter::EncodableValue("quit"));
            if (found != arguments->end()) {
              if (const auto* text = std::get_if<std::string>(&found->second)) {
                tray_quit_ = Utf16FromUtf8(*text);
              }
            }
          }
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

  AddTrayIcon();

  return true;
}

void FlutterWindow::AddTrayIcon() {
  HWND window = GetHandle();
  if (window == nullptr) {
    return;
  }
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window;
  data.uID = kTrayIconId;
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR | LR_SHARED));
  ::wcsncpy_s(data.szTip, L"File Syncer", _TRUNCATE);
  tray_added_ = ::Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_added_) {
    return;
  }
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = GetHandle();
  data.uID = kTrayIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &data);
  tray_added_ = false;
}

void FlutterWindow::ShowTrayMenu() {
  HWND window = GetHandle();
  if (window == nullptr || tray_open_.empty() || tray_quit_.empty()) {
    // No words yet: the click opens the window instead.
    BringForward();
    return;
  }
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) {
    return;
  }
  ::AppendMenuW(menu, MF_STRING, kTrayOpen, tray_open_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kTrayQuit, tray_quit_.c_str());
  ::SetMenuDefaultItem(menu, kTrayOpen, FALSE);
  POINT at = {};
  ::GetCursorPos(&at);
  // Without this the menu does not close on a click elsewhere.
  ::SetForegroundWindow(window);
  const UINT chosen = static_cast<UINT>(::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, at.x, at.y, 0,
      window, nullptr));
  ::DestroyMenu(menu);
  ::PostMessage(window, WM_NULL, 0, 0);
  if (chosen == kTrayOpen) {
    BringForward();
  } else if (chosen == kTrayQuit) {
    // As the app's own Quit: it stops announcing itself first.
    if (window_channel_) {
      window_channel_->InvokeMethod("quit", nullptr);
    }
  }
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

void FlutterWindow::Share(const std::vector<std::wstring>& files) {
  if (drops_ && !files.empty()) {
    drops_->Share(files);
  }
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  drops_ = nullptr;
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
  // here. Until the app itself asked to quit they only hide the window:
  // its taskbar button goes, the icon next to the clock stays. Without
  // that icon there would be no way back, so then it minimises.
  if (message == WM_CLOSE && !quitting_) {
    ::ShowWindow(hwnd, tray_added_ ? SW_HIDE : SW_MINIMIZE);
    return 0;
  }

  if (message == kTrayMessage) {
    switch (LOWORD(lparam)) {
      case WM_LBUTTONUP:
      case WM_LBUTTONDBLCLK:
        BringForward();
        break;
      case WM_RBUTTONUP:
      case WM_CONTEXTMENU:
        ShowTrayMenu();
        break;
    }
    return 0;
  }

  // Explorer started again: its icons are gone.
  if (message == TaskbarCreatedMessage() && message != 0) {
    tray_added_ = false;
    AddTrayIcon();
    return 0;
  }

  // Another copy was started with files ("Send to" in Explorer). It then
  // brings this window forward itself: it may, the user has just started
  // it.
  if (message == WM_COPYDATA) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data != nullptr && data->dwData == kSharedFiles &&
        data->lpData != nullptr) {
      const auto* text = static_cast<const wchar_t*>(data->lpData);
      const size_t length = data->cbData / sizeof(wchar_t);
      std::vector<std::wstring> files;
      size_t start = 0;
      for (size_t i = 0; i < length; ++i) {
        if (text[i] != L'\0') {
          continue;
        }
        if (i > start) {
          files.emplace_back(text + start, i - start);
        }
        start = i + 1;
      }
      Share(files);
      return TRUE;
    }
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
