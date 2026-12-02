#include "areole_native.h"

#include <shellapi.h>

namespace {

constexpr const wchar_t kMutexName[] = L"Local\\IntsodeAreoleMindmap";
constexpr const wchar_t kRegKey[] = L"Software\\INTSODE\\Areole";
constexpr const wchar_t kRegPlacement[] = L"WindowPlacement";

// Mutex bleibt bis Prozessende offen (markiert die laufende Instanz).
HANDLE g_instance_mutex = nullptr;

}  // namespace

bool ForwardToRunningInstance() {
  g_instance_mutex = ::CreateMutexW(nullptr, FALSE, kMutexName);
  if (g_instance_mutex == nullptr || ::GetLastError() != ERROR_ALREADY_EXISTS) {
    return false;
  }
  // Das Fenster der ersten Instanz kann beim gleichzeitigen Start noch
  // fehlen – kurz warten, sonst eigenes Fenster öffnen.
  HWND existing = nullptr;
  for (int i = 0; i < 50 && existing == nullptr; ++i) {
    existing = ::FindWindowW(kAreoleWindowClass, nullptr);
    if (existing == nullptr) ::Sleep(100);
  }
  if (existing == nullptr) return false;

  std::wstring payload;
  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv != nullptr) {
    for (int i = 1; i < argc; ++i) {
      payload.append(argv[i]);
      payload.push_back(L'\0');
    }
    ::LocalFree(argv);
  }
  if (!payload.empty()) {
    COPYDATASTRUCT data{};
    data.dwData = kCopyDataOpenFiles;
    data.cbData = static_cast<DWORD>(payload.size() * sizeof(wchar_t));
    data.lpData = payload.data();
    DWORD_PTR result = 0;
    ::SendMessageTimeoutW(existing, WM_COPYDATA, 0,
                          reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                          5000, &result);
  }
  if (::IsIconic(existing)) ::ShowWindow(existing, SW_RESTORE);
  ::SetForegroundWindow(existing);
  return true;
}

bool RestoreWindowPlacement(HWND hwnd) {
  WINDOWPLACEMENT wp{};
  DWORD size = sizeof(wp);
  if (::RegGetValueW(HKEY_CURRENT_USER, kRegKey, kRegPlacement, RRF_RT_REG_BINARY,
                     nullptr, &wp, &size) != ERROR_SUCCESS ||
      size != sizeof(wp) || wp.length != sizeof(wp)) {
    return false;
  }
  // Nur übernehmen, wenn die Position noch auf einem Bildschirm liegt.
  if (::MonitorFromRect(&wp.rcNormalPosition, MONITOR_DEFAULTTONULL) ==
      nullptr) {
    return false;
  }
  const bool maximized = wp.showCmd == SW_SHOWMAXIMIZED;
  wp.showCmd = SW_HIDE;
  wp.flags = 0;
  ::SetWindowPlacement(hwnd, &wp);
  return maximized;
}

void SaveWindowPlacement(HWND hwnd) {
  WINDOWPLACEMENT wp{};
  wp.length = sizeof(wp);
  if (!::GetWindowPlacement(hwnd, &wp)) return;
  if (wp.showCmd == SW_SHOWMINIMIZED) wp.showCmd = SW_SHOWNORMAL;
  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, kRegKey, 0, nullptr, 0, KEY_SET_VALUE,
                        nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  ::RegSetValueExW(key, kRegPlacement, 0, REG_BINARY,
                   reinterpret_cast<const BYTE*>(&wp), sizeof(wp));
  ::RegCloseKey(key);
}

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int len = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                        static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring out(len, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), len);
  return out;
}
