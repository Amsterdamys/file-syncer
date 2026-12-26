#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cwchar>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Held by the one running copy of the app for as long as it runs.
constexpr const wchar_t kOneCopyMutex[] = L"Local\\dev.screensync.file-syncer";

// The first copy's window; a copy that was started a moment ago may not have
// made it yet, so this waits a little for it.
HWND FirstCopyWindow() {
  for (int attempt = 0; attempt < 50; ++attempt) {
    HWND window = ::FindWindowW(kWindowClassName, nullptr);
    if (window != nullptr) {
      return window;
    }
    ::Sleep(100);
  }
  return nullptr;
}

// Hands the files this copy was started with to the first copy's window
// (`FlutterWindow::MessageHandler`): each path, ended by a zero.
void SendFilesTo(HWND window, const std::vector<std::wstring>& files) {
  if (files.empty()) {
    return;
  }
  std::wstring all;
  for (const std::wstring& file : files) {
    all += file;
    all += L'\0';
  }
  COPYDATASTRUCT data = {};
  data.dwData = kSharedFiles;
  data.cbData = static_cast<DWORD>(all.size() * sizeof(wchar_t));
  data.lpData = all.data();
  DWORD_PTR answer = 0;
  ::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                        reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                        5000, &answer);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // "--quit" asks a running copy to quit and starts nothing; "--minimized"
  // is how the app is started at login: with no window, only its icon
  // next to the clock.
  const bool quit_requested = std::wcsstr(command_line, L"--quit") != nullptr;
  const bool start_minimized =
      std::wcsstr(command_line, L"--minimized") != nullptr;

  // What "Send to" in Explorer hands over.
  const std::vector<std::wstring> files = GetFileArguments();

  // One copy only: two could not both listen on the app's port. A second
  // start brings the first copy's window forward instead; this process may
  // do that, because it is the one the user has just started.
  HANDLE one_copy = ::CreateMutexW(nullptr, TRUE, kOneCopyMutex);
  if (one_copy != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (HWND first = FirstCopyWindow()) {
      if (quit_requested) {
        ::PostMessageW(first, QuitRequestMessage(), 0, 0);
      } else if (!start_minimized) {
        SendFilesTo(first, files);
        ::ShowWindow(first, ::IsIconic(first) ? SW_RESTORE : SW_SHOW);
        ::SetForegroundWindow(first);
      }
    }
    return EXIT_SUCCESS;
  }
  if (quit_requested) {
    // Nothing is running, so there is nothing to quit.
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(80, 40);
  // The size of the design's window, and the smallest it lays out in: the
  // content, inside the frame and the title bar.
  Win32Window::Size size(810, 620);
  window.SetMinimumSize(Win32Window::Size(420, 540));
  if (start_minimized) {
    window.SetShowCommand(SW_HIDE);
  }
  if (!window.Create(L"File Syncer", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);
  window.Share(files);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (one_copy != nullptr) {
    ::ReleaseMutex(one_copy);
    ::CloseHandle(one_copy);
  }
  return EXIT_SUCCESS;
}
