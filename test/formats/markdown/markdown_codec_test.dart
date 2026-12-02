// Markdown über die Format-Schnittstelle (Bausatz-Prüfungen).

import 'package:areole/format/markdown/markdown_codec.dart';

import '../_shared/format_test_kit.dart';

void main() {
  final kit = FormatTestKit(const MarkdownCodec(), shape: floatingAsMainBranches);
  kit.standardTests();
}
