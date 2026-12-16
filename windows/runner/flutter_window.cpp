#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <wininet.h>

#include <cwctype>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"
#include "utils.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuOpen = 1001;
constexpr UINT kMenuToggle = 1002;
constexpr UINT kMenuQuit = 1003;

std::wstring Utf16(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = ::MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(static_cast<size_t>(n), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), w.data(), n);
  return w;
}

const flutter::EncodableValue* Field(const flutter::EncodableMap& m, const char* key) {
  auto it = m.find(flutter::EncodableValue(std::string(key)));
  return it == m.end() ? nullptr : &it->second;
}

bool BoolField(const flutter::EncodableMap& m, const char* key, bool def) {
  const auto* v = Field(m, key);
  if (v && std::holds_alternative<bool>(*v)) return std::get<bool>(*v);
  return def;
}

std::optional<std::string> StringField(const flutter::EncodableMap& m, const char* key) {
  const auto* v = Field(m, key);
  if (v && std::holds_alternative<std::string>(*v)) return std::get<std::string>(*v);
  return std::nullopt;
}

double ScaleFor(HWND hwnd) {
  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  return FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool start_hidden)
    : project_(project), start_hidden_(start_hidden) {}

FlutterWindow::~FlutterWindow() {}

// static
Win32Window::Point FlutterWindow::CenteredOrigin(const Win32Window::Size& size) {
  RECT work{};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &work, 0);
  const POINT center{(work.left + work.right) / 2, (work.top + work.bottom) / 2};
  HMONITOR monitor = ::MonitorFromPoint(center, MONITOR_DEFAULTTOPRIMARY);
  const double scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
  const long w = static_cast<long>((work.right - work.left) / scale);
  const long h = static_cast<long>((work.bottom - work.top) / scale);
  const long x = static_cast<long>(work.left / scale) + (w - static_cast<long>(size.width)) / 2;
  const long y = static_cast<long>(work.top / scale) + (h - static_cast<long>(size.height)) / 2;
  return Win32Window::Point(static_cast<unsigned int>(x > 0 ? x : 0),
                            static_cast<unsigned int>(y > 0 ? y : 0));
}

// static
void FlutterWindow::ClearOurSystemProxy() {
  wchar_t base[MAX_PATH];
  DWORD n = ::GetEnvironmentVariable(L"LOCALAPPDATA", base, MAX_PATH);
  if (n == 0 || n >= MAX_PATH) return;
  const std::wstring mark = std::wstring(base) + L"\\FixError\\sysproxy";
  HANDLE f = ::CreateFile(mark.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                          FILE_ATTRIBUTE_NORMAL, nullptr);
  if (f == INVALID_HANDLE_VALUE) return;
  char buf[128] = {};
  DWORD read = 0;
  ::ReadFile(f, buf, sizeof(buf) - 1, &read, nullptr);
  ::CloseHandle(f);
  std::wstring ours = Utf16(std::string(buf, read));
  while (!ours.empty() && iswspace(ours.back())) ours.pop_back();

  constexpr wchar_t key[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings";
  wchar_t now[256] = {};
  DWORD size = sizeof(now);
  if (::RegGetValue(HKEY_CURRENT_USER, key, L"ProxyServer", RRF_RT_REG_SZ, nullptr, now, &size) ==
          ERROR_SUCCESS &&
      ours == now) {
    DWORD off = 0;
    ::RegSetKeyValue(HKEY_CURRENT_USER, key, L"ProxyEnable", REG_DWORD, &off, sizeof(off));
    ::InternetSetOption(nullptr, INTERNET_OPTION_SETTINGS_CHANGED, nullptr, 0);
    ::InternetSetOption(nullptr, INTERNET_OPTION_REFRESH, nullptr, 0);
  }
  ::DeleteFile(mark.c_str());
}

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

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "fixerror/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleCall(call, std::move(result));
  });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Второй запуск (другой уровень прав) тоже должен дотянуться до окна.
  ::ChangeWindowMessageFilterEx(GetHandle(), WM_COPYDATA, MSGFLT_ALLOW, nullptr);
  taskbar_created_ = ::RegisterWindowMessage(L"TaskbarCreated");
  AddTrayIcon();
  ApplyDarkTitleBar();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& m = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (m == "tray" && args) {
    connected_ = BoolField(*args, "connected", connected_);
    busy_ = BoolField(*args, "busy", false);
    if (auto tip = StringField(*args, "tip")) tray_tip_ = Utf16(*tip);
    if (auto label = StringField(*args, "toggle")) toggle_label_ = Utf16(*label);
    UpdateTrayIcon();
    result->Success();
  } else if (m == "theme" && args) {
    dark_ = BoolField(*args, "dark", dark_);
    ApplyDarkTitleBar();
    result->Success();
  } else if (m == "show") {
    ShowFromTray();
    result->Success();
  } else if (m == "hide") {
    ::ShowWindow(GetHandle(), SW_HIDE);
    result->Success();
  } else if (m == "quit") {
    // Dart уже остановил ядро: закрываем окно по-настоящему.
    quitting_ = true;
    result->Success();
    ::PostMessage(GetHandle(), WM_CLOSE, 0, 0);
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::Invoke(const std::string& method, const std::string& arg) {
  if (channel_) {
    channel_->InvokeMethod(method, std::make_unique<flutter::EncodableValue>(arg));
  }
}

void FlutterWindow::AddTrayIcon() {
  nid_ = {};
  nid_.cbSize = sizeof(nid_);
  nid_.hWnd = GetHandle();
  nid_.uID = kTrayId;
  nid_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  nid_.uCallbackMessage = kTrayMessage;
  nid_.hIcon = static_cast<HICON>(::LoadImage(::GetModuleHandle(nullptr),
                                              MAKEINTRESOURCE(connected_ ? IDI_TRAY_ON : IDI_TRAY_OFF),
                                              IMAGE_ICON, ::GetSystemMetrics(SM_CXSMICON),
                                              ::GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  wcsncpy_s(nid_.szTip, tray_tip_.c_str(), _TRUNCATE);
  tray_added_ = ::Shell_NotifyIcon(NIM_ADD, &nid_) == TRUE;
  if (tray_added_) {
    nid_.uVersion = NOTIFYICON_VERSION_4;
    ::Shell_NotifyIcon(NIM_SETVERSION, &nid_);
  }
}

void FlutterWindow::RemoveTrayIcon() {
  if (tray_added_) {
    ::Shell_NotifyIcon(NIM_DELETE, &nid_);
    tray_added_ = false;
  }
  if (nid_.hIcon) {
    ::DestroyIcon(nid_.hIcon);
    nid_.hIcon = nullptr;
  }
}

void FlutterWindow::UpdateTrayIcon() {
  if (!tray_added_) return;
  HICON old = nid_.hIcon;
  nid_.hIcon = static_cast<HICON>(::LoadImage(::GetModuleHandle(nullptr),
                                              MAKEINTRESOURCE(connected_ ? IDI_TRAY_ON : IDI_TRAY_OFF),
                                              IMAGE_ICON, ::GetSystemMetrics(SM_CXSMICON),
                                              ::GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  nid_.uFlags = NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  wcsncpy_s(nid_.szTip, tray_tip_.c_str(), _TRUNCATE);
  ::Shell_NotifyIcon(NIM_MODIFY, &nid_);
  if (old) ::DestroyIcon(old);
}

void FlutterWindow::ShowTrayMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;
  ::AppendMenu(menu, MF_STRING, kMenuOpen, L"Открыть FixError");
  ::AppendMenu(menu, MF_STRING | (busy_ ? MF_GRAYED : 0), kMenuToggle, toggle_label_.c_str());
  ::AppendMenu(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenu(menu, MF_STRING, kMenuQuit, L"Выход");
  ::SetMenuDefaultItem(menu, kMenuOpen, FALSE);
  POINT pt;
  ::GetCursorPos(&pt);
  // Без этого меню не закрывается кликом мимо него.
  ::SetForegroundWindow(GetHandle());
  const UINT cmd = static_cast<UINT>(::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, pt.x, pt.y, 0, GetHandle(), nullptr));
  ::DestroyMenu(menu);
  switch (cmd) {
    case kMenuOpen:
      ShowFromTray();
      break;
    case kMenuToggle:
      Invoke("tray", "toggle");
      break;
    case kMenuQuit:
      Invoke("tray", "quit");
      break;
    default:
      break;
  }
}

void FlutterWindow::ShowFromTray() {
  HWND hwnd = GetHandle();
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd, SW_SHOW);
  }
  ::SetForegroundWindow(hwnd);
}

void FlutterWindow::ApplyDarkTitleBar() {
  // DWMWA_USE_IMMERSIVE_DARK_MODE: заголовок окна в цвет темы приложения.
  constexpr DWORD kDarkMode = 20;
  BOOL dark = dark_ ? TRUE : FALSE;
  ::DwmSetWindowAttribute(GetHandle(), kDarkMode, &dark, sizeof(dark));
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Свои сообщения — до Flutter: закрытие окна прячет его в трей.
  switch (message) {
    case WM_CLOSE:
      if (!quitting_) {
        ::ShowWindow(hwnd, SW_HIDE);
        return 0;
      }
      break;
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      const double scale = ScaleFor(hwnd);
      info->ptMinTrackSize.x = static_cast<LONG>(380 * scale);
      info->ptMinTrackSize.y = static_cast<LONG>(600 * scale);
      return 0;
    }
    case WM_COPYDATA: {
      auto* cds = reinterpret_cast<COPYDATASTRUCT*>(lparam);
      if (cds && cds->dwData == kCopyDataArgs && cds->lpData && cds->cbData >= sizeof(wchar_t)) {
        std::wstring all(static_cast<const wchar_t*>(cds->lpData),
                         cds->cbData / sizeof(wchar_t) - 1);
        size_t start = 0;
        while (start <= all.size()) {
          size_t end = all.find(L'\n', start);
          if (end == std::wstring::npos) end = all.size();
          std::wstring arg = all.substr(start, end - start);
          if (arg.find(L"://") != std::wstring::npos) {
            Invoke("link", Utf8FromUtf16(arg.c_str()));
          }
          start = end + 1;
        }
        ShowFromTray();
        return TRUE;
      }
      break;
    }
    case kTrayMessage:
      switch (LOWORD(lparam)) {
        // С NOTIFYICON_VERSION_4 клик приходит как NIN_SELECT, правый — WM_CONTEXTMENU.
        case NIN_SELECT:
        case NIN_KEYSELECT:
          ShowFromTray();
          return 0;
        case WM_CONTEXTMENU:
          ShowTrayMenu();
          return 0;
        default:
          return 0;
      }
    case WM_ENDSESSION:
      if (wparam) {
        ClearOurSystemProxy();
      }
      break;
    default:
      if (message == taskbar_created_ && taskbar_created_ != 0) {
        // Проводник перезапустился: значок в трее нужно добавить заново.
        tray_added_ = false;
        if (nid_.hIcon) ::DestroyIcon(nid_.hIcon);
        AddTrayIcon();
        return 0;
      }
      break;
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
    case WM_SETTINGCHANGE:
    case WM_DWMCOLORIZATIONCOLORCHANGED: {
      // Базовое окно перекрашивает заголовок по теме Windows; вернём тему приложения.
      LRESULT r = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
      ApplyDarkTitleBar();
      return r;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
