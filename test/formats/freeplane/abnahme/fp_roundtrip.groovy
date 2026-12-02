// Freeplane-Abnahme für Areole (läuft in Freeplane: -R<diese Datei>).
// Öffnet jede Map aus FP_LIST (durch ';' getrennt), schreibt
//   <name>_fp.json  – was Freeplane sieht (Texte, Symbole, Notizen, Links …)
//   <name>_fp.png   – Bild der Map, von Freeplane gezeichnet
//   <name>_fp.mm    – von Freeplane gespeichert
// und beendet Freeplane. Ohne Fenster ohne -N nicht lauffähig (PNG-Export).
import javax.swing.SwingUtilities

// Kleines JSON ohne groovy.json (dessen Dienste fehlen im Swing-Thread).
def json
json = { v ->
  if (v == null) return 'null'
  if (v instanceof Map) return '{' + v.collect { k, x -> json(k.toString()) + ':' + json(x) }.join(',') + '}'
  if (v instanceof Collection) return '[' + v.collect { json(it) }.join(',') + ']'
  if (v instanceof Number || v instanceof Boolean) return v.toString()
  def s = v.toString()
  def b = new StringBuilder('"')
  def bs = (char) 92
  s.each { ch ->
    if (ch == '"' || ch == bs.toString()) b << bs << ch
    else if (ch < ' ') b << bs << 'u' << String.format('%04x', (int) ch.charAt(0))
    else b << ch
  }
  b << '"'
  b.toString()
}

def files = (System.getenv('FP_LIST') ?: '').split(';').findAll { it }
def loader = this.class.classLoader
Thread.start {
  Thread.currentThread().contextClassLoader = loader
  files.each { path ->
    def base = path.replaceAll(/\.mm$/, '')
    def log = new StringBuilder()
    try {
      def m = null
      SwingUtilities.invokeAndWait { m = c.mapLoader(new File(path)).withView().load() }
      Thread.sleep(3000)
      SwingUtilities.invokeAndWait {
        def nodes = []
        def walk
        walk = { n ->
          nodes << [id: n.id, text: n.text, side: n.root ? null : n.sideAtRoot?.toString(), folded: n.folded,
            free: n.free, icons: n.icons.icons, note: n.noteText != null, details: n.detailsText != null,
            attrs: n.attributes.map.collect { k, v -> [k, String.valueOf(v)] }, link: n.link.text,
            tags: n.tags.tags, cloud: n.cloud.enabled, image: n.externalObject?.uri,
            conns: n.connectorsOut.collect { [it.target?.id, it.middleLabel] },
            reminder: n.reminder?.remindAt?.time]
          n.children.each { walk(it) }
        }
        walk(m.root)
        new File(base + '_fp.json').setText(json([version: c.freeplaneVersion.toString(), nodes: nodes]), 'UTF-8')
        try { c.export(m, new File(base + '_fp.png'), 'Portable Network Graphic (PNG) (.png)', true) }
        catch (Throwable e) { log << 'png: ' + e + '\n' }
        m.saveAs(new File(base + '_fp.mm'))
        m.close(true, false)
      }
      log << 'ok'
    } catch (Throwable e) {
      def cause = e.cause ?: e
      def nl = System.lineSeparator()
      log << cause.toString() << nl << cause.stackTrace.take(8).join(nl)
    }
    new File(base + '_fp.log').text = log.toString()
  }
  SwingUtilities.invokeLater { System.exit(0) }
}
