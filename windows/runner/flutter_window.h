#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <shellapi.h>

#include <memory>
#include <string>

#include "win32_window.h"

// Окно FixError: Flutter-интерфейс, значок в трее, единственный экземпляр.
// Закрытие окна прячет его в трей; выход — из меню трея или из приложения.
// Связь с Dart — канал fixerror/desktop (lib/src/desktop.dart).
class FlutterWindow : public Win32Window {
 public:
  static constexpr wchar_t kClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
  static constexpr wchar_t kTitle[] = L"FixError";
  // WM_COPYDATA от второго запуска: аргументы через \n.
  static constexpr ULONG_PTR kCopyDataArgs = 0x46584152;  // 'FXAR'

  FlutterWindow(const flutter::DartProject& project, bool start_hidden);
  virtual ~FlutterWindow();

  // Левый верхний угол окна такого размера по центру основного монитора
  // (в логических пикселях, как ждёт Win32Window::Create).
  static Win32Window::Point CenteredOrigin(const Win32Window::Size& size);

  // Выключить системный прокси, если его включал FixError (адрес совпадает
  // с записанным в %LOCALAPPDATA%\FixError\sysproxy).
  static void ClearOurSystemProxy();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void Invoke(const std::string& method, const std::string& arg);
  void AddTrayIcon();
  void RemoveTrayIcon();
  void UpdateTrayIcon();
  void ShowTrayMenu();
  void ShowFromTray();
  void ApplyDarkTitleBar();

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  bool start_hidden_;
  bool quitting_ = false;
  bool tray_added_ = false;
  bool connected_ = false;
  bool busy_ = false;
  bool dark_ = true;
  std::wstring tray_tip_ = L"FixError";
  std::wstring toggle_label_ = L"Подключить";
  UINT taskbar_created_ = 0;
  NOTIFYICONDATA nid_{};
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
