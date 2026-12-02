{{flutter_js}}
{{flutter_build_config}}

// Areole im Browser: alles kommt vom eigenen Server (kein CDN, kein Google).
// Ersatzschriften für Zeichen, die Inter nicht hat, lädt Flutter sonst von
// fonts.gstatic.com – hier vom eigenen Ordner (fehlt eine, bleibt das
// Zeichen leer, aber es geht keine Anfrage an Dritte).
_flutter.loader.load({
  config: {
    fontFallbackBaseUrl: "fonts/fallback/",
  },
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    const hint = document.getElementById("areole-laden");
    if (hint) hint.remove();
    await appRunner.runApp();
  },
});
