#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shobjidl.h>
#include <windows.h>

#include "areole_native.h"
#include "flutter_window.h"
#include "mcp_helper.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // `areole.exe --mcp`: KI-Zugriff über stdio, ohne Fenster (mcp_helper.cpp).
  int mcp_exit = 0;
  if (RunMcpHelperIfRequested(&mcp_exit)) {
    return mcp_exit;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Gleiche AppUserModelID wie die Startmenü-Verknüpfung (Installer):
  // Taskleiste gruppiert Fenster und Verknüpfung, Windows-Suche findet sie.
  ::SetCurrentProcessExplicitAppUserModelID(L"INTSODE.AreoleMindmap");

  // Läuft Areole schon? Dann Dateien dorthin übergeben und beenden.
  if (ForwardToRunningInstance()) {
    return EXIT_SUCCESS;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1440, 900);
  if (!window.Create(L"Areole", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
