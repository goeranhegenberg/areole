#include "flutter_window.h"

#include "utils.h"

#include <optional>

#include <shellapi.h>

#include <flutter/standard_method_codec.h>

#include "areole_native.h"
#include "flutter/generated_plugin_registrant.h"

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "areole/window",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setTitle") {
          const auto* title = std::get_if<std::string>(call.arguments());
          if (title == nullptr) {
            result->Error("bad_args", "setTitle erwartet einen Text");
            return;
          }
          ::SetWindowTextW(GetHandle(), Utf16FromUtf8(*title).c_str());
          result->Success();
          return;
        }
        result->NotImplemented();
      });

  start_maximized_ = RestoreWindowPlacement(GetHandle());

  // Dateien aus dem Explorer aufs Fenster ziehen: kommen wie ein zweiter
  // Programmstart als "openFiles" an (WM_DROPFILES unten). Gilt auch über der
  // Flutter-Fläche (Kindfenster ohne eigenes WS_EX_ACCEPTFILES).
  ::DragAcceptFiles(GetHandle(), TRUE);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (start_maximized_) {
      ::ShowWindow(GetHandle(), SW_SHOWMAXIMIZED);
    } else {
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
    case WM_COPYDATA: {
      // Zweiter Programmstart übergibt Dateien (siehe areole_native.cpp).
      const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (data == nullptr || data->dwData != kCopyDataOpenFiles || !channel_) {
        break;
      }
      const auto* chars = static_cast<const wchar_t*>(data->lpData);
      const size_t count = data->cbData / sizeof(wchar_t);
      flutter::EncodableList paths;
      std::wstring current;
      for (size_t i = 0; i < count; ++i) {
        if (chars[i] == 0) {
          if (!current.empty()) {
            paths.emplace_back(Utf8FromUtf16(current.c_str()));
          }
          current.clear();
        } else {
          current.push_back(chars[i]);
        }
      }
      if (!paths.empty()) {
        channel_->InvokeMethod(
            "openFiles",
            std::make_unique<flutter::EncodableValue>(std::move(paths)));
      }
      return TRUE;
    }
    case WM_DROPFILES: {
      HDROP drop = reinterpret_cast<HDROP>(wparam);
      const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
      flutter::EncodableList paths;
      for (UINT i = 0; i < count; ++i) {
        const UINT length = ::DragQueryFileW(drop, i, nullptr, 0);
        std::wstring path(length + 1, L'\0');
        ::DragQueryFileW(drop, i, path.data(), length + 1);
        path.resize(length);
        if (!path.empty()) paths.emplace_back(Utf8FromUtf16(path.c_str()));
      }
      ::DragFinish(drop);
      if (!paths.empty() && channel_) {
        ::SetForegroundWindow(hwnd);
        channel_->InvokeMethod(
            "openFiles",
            std::make_unique<flutter::EncodableValue>(std::move(paths)));
      }
      return 0;
    }
    case WM_DESTROY:
      SaveWindowPlacement(hwnd);
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
