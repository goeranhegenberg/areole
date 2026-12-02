// .mmap-konforme IDs: `OId` = Base64 einer zufälligen GUID (16 Byte).

import 'dart:convert';
import 'dart:math';

final _rng = Random.secure();

/// Neue Themen-ID im .mmap-Format, z. B. `2fdLFlh+Ak6XDnn7ycF8IA==`.
String newTopicId() =>
    base64.encode(List<int>.generate(16, (_) => _rng.nextInt(256)));
