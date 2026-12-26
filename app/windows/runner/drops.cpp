#include "drops.h"

#include <flutter/standard_method_codec.h>
#include <ole2.h>
#include <shellapi.h>

#include <string>
#include <utility>
#include <vector>

#include "utils.h"

namespace {

FORMATETC FilesFormat() {
  FORMATETC format = {};
  format.cfFormat = CF_HDROP;
  format.dwAspect = DVASPECT_CONTENT;
  format.lindex = -1;
  format.tymed = TYMED_HGLOBAL;
  return format;
}

bool HasFiles(IDataObject* data) {
  if (data == nullptr) {
    return false;
  }
  FORMATETC format = FilesFormat();
  return data->QueryGetData(&format) == S_OK;
}

// The paths in what Explorer puts on the clipboard or drags.
flutter::EncodableList PathsIn(HGLOBAL files) {
  flutter::EncodableList paths;
  HDROP drop = static_cast<HDROP>(::GlobalLock(files));
  if (drop == nullptr) {
    return paths;
  }
  const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
  for (UINT i = 0; i < count; ++i) {
    const UINT length = ::DragQueryFileW(drop, i, nullptr, 0);
    if (length == 0) {
      continue;
    }
    std::vector<wchar_t> path(length + 1);
    if (::DragQueryFileW(drop, i, path.data(), length + 1) != 0) {
      paths.push_back(flutter::EncodableValue(Utf8FromUtf16(path.data())));
    }
  }
  ::GlobalUnlock(files);
  return paths;
}

// The files that were copied in Explorer or another program.
flutter::EncodableList CopiedFiles(HWND window) {
  flutter::EncodableList paths;
  if (!::IsClipboardFormatAvailable(CF_HDROP)) {
    return paths;
  }
  // Another program may have the clipboard open for a moment.
  for (int attempt = 0; attempt < 5; ++attempt) {
    if (::OpenClipboard(window)) {
      HANDLE files = ::GetClipboardData(CF_HDROP);
      if (files != nullptr) {
        paths = PathsIn(static_cast<HGLOBAL>(files));
      }
      ::CloseClipboard();
      return paths;
    }
    ::Sleep(20);
  }
  return paths;
}

}  // namespace

// What Windows talks to while something is dragged over the window. It
// lives as long as Windows holds it; the FileDrops it tells may go first.
class FileDrops::Target : public IDropTarget {
 public:
  explicit Target(FileDrops* owner) : owner_(owner) {}
  virtual ~Target() = default;

  void Forget() { owner_ = nullptr; }

  // IUnknown
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** object) override {
    if (object == nullptr) {
      return E_POINTER;
    }
    if (id == IID_IUnknown || id == IID_IDropTarget) {
      *object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return static_cast<ULONG>(::InterlockedIncrement(&count_));
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const LONG count = ::InterlockedDecrement(&count_);
    if (count == 0) {
      delete this;
    }
    return static_cast<ULONG>(count);
  }

  // IDropTarget
  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD, POINTL,
                                      DWORD* effect) override {
    if (effect == nullptr) {
      return E_POINTER;
    }
    taking_ = owner_ != nullptr && owner_->accepts() && HasFiles(data);
    *effect = taking_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (taking_) {
      owner_->Entered();
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL, DWORD* effect) override {
    if (effect == nullptr) {
      return E_POINTER;
    }
    const bool still =
        taking_ && owner_ != nullptr && owner_->accepts();
    *effect = still ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    if (taking_ && owner_ != nullptr) {
      owner_->Exited();
    }
    taking_ = false;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD, POINTL,
                                 DWORD* effect) override {
    if (effect == nullptr) {
      return E_POINTER;
    }
    *effect = DROPEFFECT_NONE;
    const bool taking =
        taking_ && owner_ != nullptr && owner_->accepts() && data != nullptr;
    taking_ = false;
    if (!taking) {
      if (owner_ != nullptr) {
        owner_->Exited();
      }
      return S_OK;
    }
    flutter::EncodableList paths;
    FORMATETC format = FilesFormat();
    STGMEDIUM medium = {};
    if (SUCCEEDED(data->GetData(&format, &medium))) {
      paths = PathsIn(medium.hGlobal);
      ::ReleaseStgMedium(&medium);
    }
    if (paths.empty()) {
      owner_->Exited();
      return S_OK;
    }
    *effect = DROPEFFECT_COPY;
    owner_->Dropped(std::move(paths));
    return S_OK;
  }

 private:
  FileDrops* owner_;
  LONG count_ = 1;
  // Whether what is dragged now is files that would be taken.
  bool taking_ = false;
};

FileDrops::FileDrops(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "screensync/drops",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "copied") {
          result->Success(flutter::EncodableValue(CopiedFiles(window_)));
          return;
        }
        if (call.method_name() == "takeShared") {
          flutter::EncodableList shared;
          shared.swap(shared_);
          result->Success(flutter::EncodableValue(std::move(shared)));
          return;
        }
        if (call.method_name() != "accept") {
          result->NotImplemented();
          return;
        }
        bool on = false;
        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (arguments != nullptr) {
          auto found = arguments->find(flutter::EncodableValue("on"));
          if (found != arguments->end()) {
            if (const auto* value = std::get_if<bool>(&found->second)) {
              on = *value;
            }
          }
        }
        accepts_ = on;
        result->Success();
      });

  // Drag and drop needs more of Windows than the rest of the program:
  // started here, on the window's thread, and ended with it.
  const HRESULT started = ::OleInitialize(nullptr);
  ole_ = SUCCEEDED(started);
  if (!ole_) {
    return;
  }
  target_ = new Target(this);
  registered_ = SUCCEEDED(::RegisterDragDrop(window_, target_));
}

FileDrops::~FileDrops() {
  if (registered_) {
    ::RevokeDragDrop(window_);
  }
  if (target_ != nullptr) {
    target_->Forget();
    target_->Release();
    target_ = nullptr;
  }
  if (ole_) {
    ::OleUninitialize();
  }
}

void FileDrops::Entered() {
  channel_->InvokeMethod("entered", nullptr);
}

void FileDrops::Exited() {
  channel_->InvokeMethod("exited", nullptr);
}

void FileDrops::Dropped(flutter::EncodableList paths) {
  channel_->InvokeMethod(
      "dropped",
      std::make_unique<flutter::EncodableValue>(std::move(paths)));
}

void FileDrops::Share(const std::vector<std::wstring>& paths) {
  for (const std::wstring& path : paths) {
    shared_.push_back(flutter::EncodableValue(Utf8FromUtf16(path.c_str())));
  }
  // Before the Dart side runs nobody hears this; it asks by itself when it
  // has started.
  channel_->InvokeMethod("shared", nullptr);
}
