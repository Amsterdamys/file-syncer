#ifndef RUNNER_DROPS_H_
#define RUNNER_DROPS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>
#include <vector>

// Files dragged onto the window from Explorer or another program: the
// Windows side of the channel "screensync/drops". The window is made a
// place to drop on; the Dart side says when drops are taken ("accept"),
// and only then does the pointer show that one is possible. It is told
// when files come over the window ("entered"), leave it ("exited") and
// are let go there ("dropped", with their paths).
//
// Files also come here in two other ways. Pasted: the Dart side asks for
// the files on the clipboard ("copied"). Shared: "Send to" in Explorer
// starts the program with their paths; they wait here, the Dart side is
// told ("shared") and takes them ("takeShared").
class FileDrops {
 public:
  FileDrops(HWND window, flutter::BinaryMessenger* messenger);
  ~FileDrops();

  FileDrops(const FileDrops&) = delete;
  FileDrops& operator=(const FileDrops&) = delete;

  // Whether the Dart side takes drops now.
  bool accepts() const { return accepts_; }

  void Entered();
  void Exited();
  void Dropped(flutter::EncodableList paths);

  // Files another program hands over to be sent.
  void Share(const std::vector<std::wstring>& paths);

 private:
  class Target;

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  bool accepts_ = false;
  // Shared, and not taken by the Dart side yet.
  flutter::EncodableList shared_;
  // Whether Windows' drag and drop was started on this thread, and the
  // window registered.
  bool ole_ = false;
  bool registered_ = false;
  Target* target_ = nullptr;
};

#endif  // RUNNER_DROPS_H_
