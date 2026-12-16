#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <shellapi.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Одно окно FixError на пользователя: второй запуск (ярлык, ссылка
// fixerror:// из браузера) передаёт свои аргументы первому и выходит.
constexpr wchar_t kMutexName[] = L"Local\\FixError.App.SingleInstance";

bool ForwardToRunningInstance() {
  HWND existing = ::FindWindow(FlutterWindow::kClassName, FlutterWindow::kTitle);
  if (!existing) {
    return false;
  }
  std::wstring args;
  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv) {
    for (int i = 1; i < argc; i++) {
      if (!args.empty()) args += L'\n';
      args += argv[i];
    }
    ::LocalFree(argv);
  }
  COPYDATASTRUCT cds{};
  cds.dwData = FlutterWindow::kCopyDataArgs;
  cds.cbData = static_cast<DWORD>((args.size() + 1) * sizeof(wchar_t));
  cds.lpData = const_cast<wchar_t*>(args.c_str());
  DWORD_PTR result = 0;
  ::SendMessageTimeout(existing, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&cds),
                       SMTO_ABORTIFHUNG, 3000, &result);
  return true;
}

bool HasArg(const std::vector<std::string>& args, const char* name) {
  for (const auto& a : args) {
    if (a == name) return true;
  }
  return false;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  HANDLE mutex = ::CreateMutex(nullptr, TRUE, kMutexName);
  if (mutex && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    // Первое окно могло ещё не успеть создаться: подождём его немного.
    for (int i = 0; i < 20; i++) {
      if (ForwardToRunningInstance()) {
        ::CloseHandle(mutex);
        return EXIT_SUCCESS;
      }
      ::Sleep(250);
    }
    ::CloseHandle(mutex);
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
  // Автозапуск с Windows: сразу в трей, без окна.
  const bool hidden = HasArg(command_line_arguments, "--autostart");

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, hidden);
  // Окно по размеру телефона: интерфейс рассчитан на одну колонку.
  const Win32Window::Size size(460, 860);
  if (!window.Create(FlutterWindow::kTitle, FlutterWindow::CenteredOrigin(size), size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  // Приложение закрылось, а системный прокси мог остаться включённым
  // (выход из Windows, сбой): без ядра он оставил бы браузеры без интернета.
  FlutterWindow::ClearOurSystemProxy();

  ::CoUninitialize();
  if (mutex) ::CloseHandle(mutex);
  return EXIT_SUCCESS;
}
