# KI-Zugriff ohne Fenster: Konsolen-Hilfsprogramm areole-mcp.exe (MCP über
# stdio, reines Dart aus bin/areole_mcp.dart, siehe docs/mcp.md). Wird mit
# `dart build cli` gebaut – nur wenn sich die Dart-Quellen ändern – und neben
# areole.exe installiert; `areole.exe --mcp` startet es (runner/mcp_helper.cpp).
get_directory_property(AREOLE_FLUTTER_ROOT DIRECTORY "${FLUTTER_MANAGED_DIR}"
  DEFINITION FLUTTER_ROOT)
get_filename_component(AREOLE_PROJECT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
file(GLOB_RECURSE AREOLE_MCP_SOURCES CONFIGURE_DEPENDS
  "${AREOLE_PROJECT_DIR}/bin/*.dart"
  "${AREOLE_PROJECT_DIR}/lib/mcp/*.dart"
  "${AREOLE_PROJECT_DIR}/lib/format/*.dart"
  "${AREOLE_PROJECT_DIR}/lib/model/*.dart"
  "${AREOLE_PROJECT_DIR}/lib/features/about/app_version.dart")
set(AREOLE_MCP_OUT "${CMAKE_BINARY_DIR}/areole_mcp")
set(AREOLE_MCP_EXE "${AREOLE_MCP_OUT}/bundle/bin/areole_mcp.exe")
add_custom_command(
  OUTPUT "${AREOLE_MCP_EXE}"
  COMMAND "${AREOLE_FLUTTER_ROOT}/bin/dart.bat" build cli
          -t bin/areole_mcp.dart -o "${AREOLE_MCP_OUT}"
  WORKING_DIRECTORY "${AREOLE_PROJECT_DIR}"
  DEPENDS ${AREOLE_MCP_SOURCES} "${AREOLE_PROJECT_DIR}/pubspec.lock"
  COMMENT "areole-mcp.exe (dart build cli)"
  VERBATIM)
add_custom_target(areole_mcp_cli ALL DEPENDS "${AREOLE_MCP_EXE}")
# Nicht gleichzeitig mit dem Flutter-Build an .dart_tool arbeiten.
add_dependencies(areole_mcp_cli flutter_assemble)
install(PROGRAMS "${AREOLE_MCP_EXE}" DESTINATION "${CMAKE_INSTALL_PREFIX}"
  RENAME "areole-mcp.exe" COMPONENT Runtime)
