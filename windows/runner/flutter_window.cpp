#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {

std::wstring Utf16FromUtf8(const std::string& text) {
  const int n = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                      text.data(),
                                      static_cast<int>(text.size()), nullptr, 0);
  if (n <= 0) return L"";
  std::wstring out(n, L'\0');
  ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(),
                        static_cast<int>(text.size()), out.data(), n);
  return out;
}

// This process's AppUserModelID when it runs from a package (the Microsoft
// Store's MSIX), e.g. "AhmedHelal.-_2r2md20egxb2r!App"; empty otherwise.
// Looked up at run time: the call exists from Windows 8.
std::wstring PackagedAppId() {
  using Fn = LONG(WINAPI*)(UINT32*, PWSTR);
  HMODULE kernel = ::GetModuleHandleW(L"kernel32.dll");
  auto fn = kernel ? reinterpret_cast<Fn>(::GetProcAddress(
                         kernel, "GetCurrentApplicationUserModelId"))
                   : nullptr;
  if (!fn) return L"";
  UINT32 length = 0;
  if (fn(&length, nullptr) != ERROR_INSUFFICIENT_BUFFER || length == 0) {
    return L"";
  }
  std::wstring id(length, L'\0');
  if (fn(&length, id.data()) != ERROR_SUCCESS) return L"";
  id.resize(wcsnlen(id.c_str(), id.size()));
  return id;
}

// Puts "<name>.lnk" on the user's desktop. From the Store's package it
// points at the app's entry in the apps folder, as dragging the app there
// from Start does, so its icon follows the package through updates;
// otherwise at this exe (the Setup.exe install).
bool CreateDesktopShortcut(const std::wstring& name) {
  PWSTR desktop = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_Desktop, 0, nullptr,
                                    &desktop))) {
    return false;
  }
  const std::wstring path = std::wstring(desktop) + L"\\" + name + L".lnk";
  ::CoTaskMemFree(desktop);

  Microsoft::WRL::ComPtr<IShellLinkW> link;
  if (FAILED(::CoCreateInstance(CLSID_ShellLink, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link)))) {
    return false;
  }
  const std::wstring app = PackagedAppId();
  if (!app.empty()) {
    const std::wstring target = L"shell:AppsFolder\\" + app;
    PIDLIST_ABSOLUTE pidl = nullptr;
    if (FAILED(::SHParseDisplayName(target.c_str(), nullptr, &pidl, 0,
                                    nullptr))) {
      return false;
    }
    const HRESULT set = link->SetIDList(pidl);
    ::CoTaskMemFree(pidl);
    if (FAILED(set)) return false;
  } else {
    wchar_t exe[MAX_PATH];
    const DWORD n = ::GetModuleFileNameW(nullptr, exe, MAX_PATH);
    if (n == 0 || n == MAX_PATH) return false;
    std::wstring dir(exe, n);
    dir.resize(dir.find_last_of(L'\\'));
    if (FAILED(link->SetPath(exe)) ||
        FAILED(link->SetWorkingDirectory(dir.c_str()))) {
      return false;
    }
  }
  Microsoft::WRL::ComPtr<IPersistFile> file;
  if (FAILED(link.As(&file))) return false;
  return SUCCEEDED(file->Save(path.c_str(), TRUE));
}

}  // namespace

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
  // «إضافة اختصار على سطح المكتب» (lib/core/platform/desktop_shortcut.dart).
  shortcut_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "app.tibyan/desktop_shortcut",
          &flutter::StandardMethodCodec::GetInstance());
  shortcut_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        if (call.method_name() != "create") {
          result->NotImplemented();
          return;
        }
        const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments());
        const flutter::EncodableValue* name = nullptr;
        if (args) {
          auto it = args->find(flutter::EncodableValue("name"));
          if (it != args->end()) name = &it->second;
        }
        const auto* text = name ? std::get_if<std::string>(name) : nullptr;
        const std::wstring wide = text ? Utf16FromUtf8(*text) : L"";
        if (wide.empty()) {
          result->Error("bad-args", "a name is needed");
          return;
        }
        result->Success(flutter::EncodableValue(CreateDesktopShortcut(wide)));
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Shown by Dart (window_manager) once the last size and place are
  // restored (lib/core/ui/desktop_window.dart), so the window does not jump.
  // flutter_controller_->engine()->SetNextFrameCallback([&]() {
  //   this->Show();
  // });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  shortcut_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
