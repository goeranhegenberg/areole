#include "my_application.h"

#include <libgen.h>
#include <limits.h>
#include <string.h>
#include <unistd.h>

#include <string>
#include <vector>

// `areole --mcp`: KI-Zugriff über stdio ohne Fenster – das Konsolen-
// Hilfsprogramm areole-mcp daneben übernimmt den Prozess (gleiche Pipes).
static void RunMcpHelperIfRequested(int argc, char** argv) {
  bool mcp = false;
  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--mcp") == 0) mcp = true;
  }
  if (!mcp) return;
  char self[PATH_MAX];
  ssize_t len = readlink("/proc/self/exe", self, sizeof(self) - 1);
  if (len <= 0) _exit(2);
  self[len] = '\0';
  std::string helper = std::string(dirname(self)) + "/areole-mcp";
  std::vector<char*> args;
  args.push_back(const_cast<char*>(helper.c_str()));
  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--mcp") != 0) args.push_back(argv[i]);
  }
  args.push_back(nullptr);
  execv(helper.c_str(), args.data());
  const char* msg = "areole-mcp fehlt neben areole oder startet nicht.\n";
  if (write(STDERR_FILENO, msg, strlen(msg)) < 0) {
  }
  _exit(2);
}

int main(int argc, char** argv) {
  RunMcpHelperIfRequested(argc, argv);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
