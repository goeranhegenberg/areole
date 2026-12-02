#include "mcp_helper.h"

#include <windows.h>
#include <shellapi.h>

#include <string>

namespace {

// Ein Argument nach den Regeln von CommandLineToArgvW quoten.
std::wstring QuoteArg(const std::wstring& arg) {
  if (!arg.empty() && arg.find_first_of(L" \t\n\v\"") == std::wstring::npos) {
    return arg;
  }
  std::wstring out = L"\"";
  for (size_t i = 0;; ++i) {
    size_t backslashes = 0;
    while (i < arg.size() && arg[i] == L'\\') {
      ++i;
      ++backslashes;
    }
    if (i == arg.size()) {
      out.append(backslashes * 2, L'\\');
      break;
    }
    if (arg[i] == L'"') {
      out.append(backslashes * 2 + 1, L'\\');
    } else {
      out.append(backslashes, L'\\');
    }
    out.push_back(arg[i]);
  }
  out.push_back(L'"');
  return out;
}

void WriteError(const char* message) {
  HANDLE err = ::GetStdHandle(STD_ERROR_HANDLE);
  if (err == nullptr || err == INVALID_HANDLE_VALUE) return;
  DWORD written = 0;
  ::WriteFile(err, message, static_cast<DWORD>(strlen(message)), &written, nullptr);
}

void Inheritable(HANDLE h) {
  if (h != nullptr && h != INVALID_HANDLE_VALUE) {
    ::SetHandleInformation(h, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
  }
}

}  // namespace

bool RunMcpHelperIfRequested(int* exit_code) {
  int argc = 0;
  LPWSTR* argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv == nullptr) return false;
  bool mcp = false;
  for (int i = 1; i < argc; ++i) {
    if (wcscmp(argv[i], L"--mcp") == 0) mcp = true;
  }
  if (!mcp) {
    ::LocalFree(argv);
    return false;
  }

  wchar_t self[MAX_PATH * 4];
  DWORD len = ::GetModuleFileNameW(nullptr, self, MAX_PATH * 4);
  std::wstring dir(self, len);
  dir = dir.substr(0, dir.find_last_of(L"\\/") + 1);
  const std::wstring helper = dir + L"areole-mcp.exe";
  std::wstring command = QuoteArg(helper);
  for (int i = 1; i < argc; ++i) {
    if (wcscmp(argv[i], L"--mcp") == 0) continue;
    command += L" " + QuoteArg(argv[i]);
  }
  ::LocalFree(argv);

  STARTUPINFOW si = {};
  si.cb = sizeof(si);
  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdInput = ::GetStdHandle(STD_INPUT_HANDLE);
  si.hStdOutput = ::GetStdHandle(STD_OUTPUT_HANDLE);
  si.hStdError = ::GetStdHandle(STD_ERROR_HANDLE);
  Inheritable(si.hStdInput);
  Inheritable(si.hStdOutput);
  Inheritable(si.hStdError);

  // Endet areole.exe (KI-Programm beendet den Server), endet das
  // Hilfsprogramm mit.
  HANDLE job = ::CreateJobObjectW(nullptr, nullptr);
  if (job != nullptr) {
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    ::SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits,
                              sizeof(limits));
  }

  PROCESS_INFORMATION pi = {};
  if (!::CreateProcessW(helper.c_str(), command.data(), nullptr, nullptr, TRUE,
                        CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) {
    WriteError(
        "areole-mcp.exe fehlt neben areole.exe oder startet nicht. "
        "Naechster Schritt: Areole neu installieren bzw. areole-mcp.exe "
        "direkt in der KI-Konfiguration eintragen.\n");
    if (job != nullptr) ::CloseHandle(job);
    *exit_code = 2;
    return true;
  }
  if (job != nullptr) ::AssignProcessToJobObject(job, pi.hProcess);
  ::WaitForSingleObject(pi.hProcess, INFINITE);
  DWORD code = 1;
  ::GetExitCodeProcess(pi.hProcess, &code);
  ::CloseHandle(pi.hThread);
  ::CloseHandle(pi.hProcess);
  if (job != nullptr) ::CloseHandle(job);
  *exit_code = static_cast<int>(code);
  return true;
}
