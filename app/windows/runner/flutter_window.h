#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>
#include <vector>

#include "drops.h"
#include "win32_window.h"

// The message by which another copy of the program ("screensync.exe
// --quit", as the install script starts it) asks this one to quit.
UINT QuitRequestMessage();

// Marks the WM_COPYDATA by which another copy of the program, started by
// "Send to" in Explorer, hands its files to this one: UTF-16 paths, each
// ended by a zero.
constexpr ULONG_PTR kSharedFiles = 0x46534653;

// File Syncer's one window, hosting its Flutter view.
//
// Its close button hides it: the app receives for as long as it runs, so
// closing takes the window and its taskbar button away and leaves an icon
// next to the clock (the notification area). A click on that icon brings
// the window back; its menu has "open" and "quit". The way out is the
// app's own Quit, which comes in over the channel "screensync/window".
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

  // Restores the window if it is minimised and brings it forward. Where
  // Windows won't take the keyboard from the program in use, the window's
  // button on the taskbar flashes instead.
  void BringForward();

  // Hands |files| to the app, which lists them for sending.
  void Share(const std::vector<std::wstring>& files);

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // What the app's Dart side asks of Windows ("show", "quit", and "reveal":
  // show files in Explorer), and how it is told that another copy asked it
  // to quit.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;

  // Takes the files that are dragged onto the window, pasted or shared.
  std::unique_ptr<FileDrops> drops_;

  // Set once the app itself asked to quit: from then on closing closes.
  bool quitting_ = false;

  // Puts the icon next to the clock, or takes it away.
  void AddTrayIcon();
  void RemoveTrayIcon();
  // The icon's menu, at the pointer.
  void ShowTrayMenu();

  bool tray_added_ = false;
  // The words of the icon's menu, in the app's language: the Dart side
  // says them ("tray"). Until it has, the icon has no menu.
  std::wstring tray_open_;
  std::wstring tray_quit_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
