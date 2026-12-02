import 'dart:io' show Platform;

bool get hostIsWindows => Platform.isWindows;

bool get hostIsMobile => Platform.isAndroid || Platform.isIOS;
