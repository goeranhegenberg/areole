// Kennungen des .mmap-Formats (vom Format vorgegeben, nicht änderbar).
//
// XML-Namensräume, URNs, XSD-Dateinamen im ZIP, der Lock-Namensraum, der
// Namensraum der Eigenschaften und der Bibliothekspfad des installierten
// Referenzprogramms stehen genau so in jeder .mmap-Datei bzw. auf der
// Platte. Weicht ein Byte ab, öffnet das Referenzprogramm die Datei nicht
// mehr. Damit der Herstellername trotzdem nirgends im Quelltext steht, wird
// er nur hier aus neutralen Teilen zusammengesetzt; alle anderen Stellen
// beziehen sich auf diese Konstanten. Die Werte prüft
// `test/branding/no_vendor_names_test.dart` (SHA-256).

const _vendorLower = 'mind' 'jet';
const _vendor = 'Mind' 'jet';
const _product = 'Mind' 'Manager';
const _productLower = 'mind' 'manager';

/// Präfix aller URNs des Formats (Symbole, Formen, Ausrichtungen,
/// Datentypen …), z. B. `'${kUrn}FlagRed'`.
const kUrn = 'urn:$_vendorLower:';

/// Gemeinsamer Anfang der XML-Namensräume des Formats.
const kSchemaBase = 'http://schemas.$_vendorLower.com/$_product/';

/// Namespace `ap:` (Anwendungsobjekte: Map, Topic, Task …).
const apNs = '${kSchemaBase}Application/2003';

/// Namespace `cor:` (Basistypen: Custom, Uri, Base64 …).
const corNs = '${kSchemaBase}Core/2003';

/// Namespace `pri:` (einfache Typen, nur in den XSDs).
const priNs = '${kSchemaBase}Primitive/2003';

/// Namespace der Delta-XSD (nur als ZIP-Kommentar von `xsd/…Delta.xsd`).
const deltaNs = '${kSchemaBase}Delta/2003';

/// Interner Namensraum (nur im ZIP-Zusatzfeld von `Document.xml`).
const internalSchemaUri = 'http://schemas.$_vendorLower.com/Internal';

/// Namespace der Lock-Datei `~$<datei>.~$lock`.
const lockNs = '${kSchemaBase}Lock/2003';

/// Namespace/URI der Nummerierung (`cor:Custom Uri=…`).
const numberingUri = '${kSchemaBase}Mm5Numbering/2003';

/// URI des Kompatibilitäts-Vermerks an `ap:Map` (`cor:Custom`).
const updateCompatibilityUri = '${kSchemaBase}UpdateCompatibility/2004';

/// URI der Eigenschaften am Zweig (`ap:BusinessData Uri=…`).
const customPropertiesUri =
    'http://www.$_vendorLower.com/$_product/BusinessTypeCoreCustomProperties/2004';

/// Namensräume des Analyseansicht-Add-ins der Referenz 17 (`cor:Custom`):
/// Kennung an `ap:Map`, Ansichten am Hauptthema (`…/viewdata/<i>`) und Lage
/// der Zweige (`…/topicdata/<i>`).
const analyticUri = 'http://www.realize.se/schemas/analytic';
const analyticViewDataUri = 'http://www.realize.se/schemas/viewdata/';
const analyticTopicDataUri = 'http://www.realize.se/schemas/topicdata/';

/// Dateinamen der XSDs im ZIP (`xsd/<name>`).
const xsdApplicationFile = '${_product}Application.xsd';
const xsdCoreFile = '${_product}Core.xsd';
const xsdPrimitiveFile = '${_product}Primitive.xsd';
const xsdDeltaFile = '${_product}Delta.xsd';

/// Pfadteile der Bibliothek des installierten Referenzprogramms (Version 17)
/// unter `%LOCALAPPDATA%` – darunter `<Sprache>\Templates`, `Map Parts` …
const refLibraryPath = [_vendor, _product, '17', 'Library'];

/// MIME-Typ, unter dem Android .mmap-Dateien anbietet. Das Manifest bekommt
/// ihn aus `android/app/build.gradle.kts` (Platzhalter `mmapMimeType`).
const mmapMimeType = 'application/vnd.$_vendorLower.$_productLower';

/// Hersteller- oder Produktname als Autor (tragen Vorlagen ein) – Anzeigen
/// blenden ihn aus.
final vendorAuthorPattern =
    RegExp('$_vendorLower|$_productLower', caseSensitive: false);
