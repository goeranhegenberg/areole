// Web: `spellcheck` und `lang` an Flutters Eingabefeldern setzen, sobald sie
// den Fokus bekommen (Flutter legt sie je Bearbeitung neu an).

import 'dart:js_interop';

import 'package:web/web.dart' as web;

void installBrowserSpellcheck({
  required bool Function() enabled,
  required String Function() language,
}) {
  void onFocus(web.Event e) {
    final t = e.target;
    if (t == null) return;
    if (!t.isA<web.HTMLTextAreaElement>() && !t.isA<web.HTMLInputElement>()) {
      return;
    }
    final el = t as web.HTMLElement;
    el.spellcheck = enabled();
    el.setAttribute('lang', language());
  }

  web.document.addEventListener('focusin', onFocus.toJS, true.toJS);
}
