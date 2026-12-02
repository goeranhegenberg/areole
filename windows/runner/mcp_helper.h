#ifndef RUNNER_MCP_HELPER_H_
#define RUNNER_MCP_HELPER_H_

// `areole.exe --mcp`: KI-Zugriff über stdio ohne Fenster. Eine GUI-Anwendung
// hat keine Konsole, erbt aber die Pipes des aufrufenden KI-Programms
// (Claude Desktop/Code …). Diese reicht sie an das Konsolen-Hilfsprogramm
// areole-mcp.exe daneben weiter, wartet und gibt dessen Exit-Code zurück.
// Liefert false, wenn --mcp nicht auf der Kommandozeile steht.
bool RunMcpHelperIfRequested(int* exit_code);

#endif  // RUNNER_MCP_HELPER_H_
