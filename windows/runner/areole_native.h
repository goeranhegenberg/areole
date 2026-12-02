#ifndef RUNNER_AREOLE_NATIVE_H_
#define RUNNER_AREOLE_NATIVE_H_

// Areole-spezifische Windows-Funktionen: Single-Instance, Fensterposition.

#include <windows.h>

#include <string>

// Fensterklasse des Hauptfensters (siehe win32_window.cpp).
constexpr const wchar_t kAreoleWindowClass[] = L"AREOLE_MINDMAP_WINDOW";

// Kennung im WM_COPYDATA: "Dateien öffnen" (Argumente, je durch \0 getrennt).
constexpr ULONG_PTR kCopyDataOpenFiles = 0x4152454F;  // 'AREO'

// Läuft schon eine Areole? Dann die Argumente dorthin schicken, das Fenster
// nach vorne holen und true liefern (dieser Prozess beendet sich).
bool ForwardToRunningInstance();

// Gespeicherte Fensterposition anwenden (Fenster bleibt unsichtbar).
// Liefert true, wenn das Fenster maximiert war.
bool RestoreWindowPlacement(HWND hwnd);

// Aktuelle Fensterposition speichern (HKCU\Software\INTSODE\Areole).
void SaveWindowPlacement(HWND hwnd);

// UTF-8 → UTF-16.
std::wstring Utf16FromUtf8(const std::string& utf8);

#endif  // RUNNER_AREOLE_NATIVE_H_
