#include "reveal.h"

#include <windows.h>

#include <exdisp.h>
#include <objbase.h>
#include <oleauto.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <wrl/client.h>

#include <thread>
#include <utility>

namespace {

using Microsoft::WRL::ComPtr;

// |path| without the backslash a folder's path may end with ("C:\" keeps
// its own).
std::wstring Trimmed(std::wstring path) {
  while (path.size() > 3 && path.back() == L'\\') {
    path.pop_back();
  }
  return path;
}

// Windows does not tell capitals from small letters in a path.
bool SamePath(const std::wstring& a, const std::wstring& b) {
  return ::CompareStringOrdinal(a.c_str(), -1, b.c_str(), -1, TRUE) ==
         CSTR_EQUAL;
}

// An Explorer window and the list of files inside it.
struct ExplorerWindow {
  HWND window = nullptr;
  ComPtr<IShellView> view;
};

// The Explorer window that shows |folder| now, however it was opened;
// |window| is nullptr when there is none.
ExplorerWindow ExplorerWindowOf(const std::wstring& folder) {
  ExplorerWindow none;
  ComPtr<IShellWindows> windows;
  if (FAILED(::CoCreateInstance(CLSID_ShellWindows, nullptr, CLSCTX_ALL,
                                IID_PPV_ARGS(&windows)))) {
    return none;
  }
  long count = 0;
  if (FAILED(windows->get_Count(&count))) {
    return none;
  }
  for (long i = 0; i < count; ++i) {
    VARIANT index;
    ::VariantInit(&index);
    index.vt = VT_I4;
    index.lVal = i;
    ComPtr<IDispatch> item;
    if (windows->Item(index, &item) != S_OK || !item) {
      continue;
    }
    ComPtr<IWebBrowserApp> browser;
    if (FAILED(item.As(&browser))) {
      continue;
    }
    BSTR url = nullptr;
    browser->get_LocationURL(&url);
    if (url == nullptr) {
      continue;
    }
    wchar_t path[1024];
    DWORD length = ARRAYSIZE(path);
    const bool same = SUCCEEDED(::PathCreateFromUrlW(url, path, &length, 0)) &&
                      SamePath(Trimmed(path), folder);
    ::SysFreeString(url);
    if (!same) {
      continue;
    }
    SHANDLE_PTR handle = 0;
    if (browser->get_HWND(&handle) != S_OK || handle == 0) {
      continue;
    }
    ComPtr<IShellBrowser> shell_browser;
    if (FAILED(::IUnknown_QueryService(item.Get(), SID_STopLevelBrowser,
                                       IID_PPV_ARGS(&shell_browser)))) {
      continue;
    }
    ExplorerWindow found;
    if (FAILED(shell_browser->QueryActiveShellView(&found.view)) ||
        !found.view) {
      continue;
    }
    // Where Explorer has tabs, a folder can be in a tab that is not the
    // one showing: lifting that window would show another folder.
    HWND list = nullptr;
    if (FAILED(found.view->GetWindow(&list)) || !::IsWindowVisible(list)) {
      continue;
    }
    found.window = reinterpret_cast<HWND>(handle);
    return found;
  }
  return none;
}

// Whether the file |wanted| is the one the list |view| has its mark on.
// True also when that cannot be asked: then there is nothing to wait for.
bool IsFocused(IShellView* view, PCUITEMID_CHILD wanted) {
  ComPtr<IFolderView> list;
  ComPtr<IShellFolder> shell_folder;
  if (FAILED(view->QueryInterface(IID_PPV_ARGS(&list))) ||
      FAILED(list->GetFolder(IID_PPV_ARGS(&shell_folder)))) {
    return true;
  }
  int index = -1;
  if (list->GetFocusedItem(&index) != S_OK || index < 0) {
    return false;
  }
  PITEMID_CHILD focused = nullptr;
  if (FAILED(list->Item(index, &focused)) || focused == nullptr) {
    return false;
  }
  const HRESULT compared =
      shell_folder->CompareIDs(SHCIDS_CANONICALONLY, focused, wanted);
  ::CoTaskMemFree(focused);
  return SUCCEEDED(compared) && static_cast<short>(HRESULT_CODE(compared)) == 0;
}

// Selects |items| in the list |view|. A file that arrived a moment ago may
// not be in the list yet, so this tries for a while.
void SelectIn(IShellView* view, const std::vector<PCUITEMID_CHILD>& items) {
  for (int attempt = 0; attempt < 15; ++attempt) {
    for (size_t i = 0; i < items.size(); ++i) {
      view->SelectItem(items[i], i == 0 ? SVSI_SELECT | SVSI_DESELECTOTHERS |
                                              SVSI_ENSUREVISIBLE | SVSI_FOCUSED
                                        : SVSI_SELECT);
    }
    if (IsFocused(view, items.front())) {
      return;
    }
    if (attempt == 4) {
      view->Refresh();
    }
    ::Sleep(200);
  }
}

// Puts |window| above the other windows. Whether it also gets the keyboard
// is for Windows to say: it does when this program is the one in use or
// nobody is typing, and not while somebody types in another program.
void PutOnTop(HWND window) {
  if (::IsIconic(window)) {
    ::ShowWindowAsync(window, SW_SHOWNOACTIVATE);
  }
  ::SetForegroundWindow(window);
  if (::GetForegroundWindow() == window) {
    return;
  }
  // "Always on top" for a moment and back: the one way a program that is
  // not in use may lift a window over the others without taking the
  // keyboard.
  const UINT flags =
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS;
  ::SetWindowPos(window, HWND_TOPMOST, 0, 0, 0, 0, flags);
  ::SetWindowPos(window, HWND_NOTOPMOST, 0, 0, 0, 0, flags);
}

// A window that is being made takes a moment to appear: waits for the one
// showing |folder| and puts it on top.
void PutOnTopWhenThere(const std::wstring& folder) {
  for (int attempt = 0; attempt < 20; ++attempt) {
    const ExplorerWindow open = ExplorerWindowOf(folder);
    if (open.window != nullptr) {
      PutOnTop(open.window);
      // Once more when Explorer has finished showing it: a window that was
      // still being made can end up behind the one in use.
      ::Sleep(400);
      PutOnTop(open.window);
      return;
    }
    ::Sleep(150);
  }
}

void Reveal(const std::wstring& folder,
            const std::vector<std::wstring>& names) {
  PIDLIST_ABSOLUTE folder_id = nullptr;
  if (FAILED(::SHParseDisplayName(folder.c_str(), nullptr, &folder_id, 0,
                                  nullptr))) {
    return;
  }
  std::vector<PIDLIST_ABSOLUTE> whole;
  std::vector<PCUITEMID_CHILD> items;
  for (const std::wstring& name : names) {
    const std::wstring path = folder + L"\\" + name;
    PIDLIST_ABSOLUTE id = nullptr;
    if (SUCCEEDED(
            ::SHParseDisplayName(path.c_str(), nullptr, &id, 0, nullptr))) {
      whole.push_back(id);
      items.push_back(::ILFindLastID(id));
    }
  }

  // A window that shows the folder already is used, whoever opened it.
  // Windows' own call below was seen to use again only a window it had
  // opened itself, and to put a second one beside a window that was there
  // before.
  const ExplorerWindow open = ExplorerWindowOf(folder);
  if (open.window != nullptr) {
    if (!items.empty()) {
      SelectIn(open.view.Get(), items);
    }
    PutOnTop(open.window);
  } else {
    if (items.empty()) {
      // The files are gone already (moved, renamed): the folder alone.
      // With nothing to select the other call would open the folder above
      // it.
      ::ShellExecuteW(nullptr, L"open", folder.c_str(), nullptr, nullptr,
                      SW_SHOWNORMAL);
    } else {
      ::SHOpenFolderAndSelectItems(folder_id,
                                   static_cast<UINT>(items.size()),
                                   items.data(), 0);
    }
    PutOnTopWhenThere(folder);
  }
  for (PIDLIST_ABSOLUTE id : whole) {
    ::CoTaskMemFree(id);
  }
  ::CoTaskMemFree(folder_id);
}

}  // namespace

void RevealInExplorer(std::wstring folder, std::vector<std::wstring> names) {
  std::thread([folder = Trimmed(std::move(folder)),
               names = std::move(names)]() {
    if (FAILED(::CoInitializeEx(
            nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE))) {
      return;
    }
    Reveal(folder, names);
    ::CoUninitialize();
  }).detach();
}
