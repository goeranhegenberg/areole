// Map-Hintergrund im .mmap-Format wie Referenz 17 (per COM erzeugt und
// verglichen): `ap:StyleGroup/ap:BackgroundImageData ImageTileOption=…
// ImageType=… Transparency=… CustomImageType=""` mit
// `cor:Uri mmarch://bin/<id>.bin`; die Farbe steht in `ap:BackgroundFill`.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_xml.dart';

String urnForTile(BackgroundTile t) => '$kUrn${switch (t) {
      BackgroundTile.center => 'Center',
      BackgroundTile.stretchFit => 'StretchFit',
      BackgroundTile.noFlip => 'NoFlip',
      BackgroundTile.flipX => 'FlipX',
      BackgroundTile.flipY => 'FlipY',
      BackgroundTile.flipXY => 'FlipXY',
      BackgroundTile.watermark => 'Watermark',
    }}';

BackgroundTile tileFromUrn(String? urn) {
  for (final t in BackgroundTile.values) {
    if (urnForTile(t) == urn) return t;
  }
  // XSD-Standard ist NoFlip (gekachelt).
  return BackgroundTile.noFlip;
}

/// Hintergrundbild aus einer `ap:StyleGroup` (Map oder Design).
MapBackgroundImage? readBackgroundImage(XmlElement? styleGroup) {
  final el = apChild(styleGroup, 'BackgroundImageData');
  final uri = corUriText(el);
  if (el == null || uri == null || uri.isEmpty) return null;
  return MapBackgroundImage(
    binId: binIdFromUri(uri),
    tile: tileFromUrn(el.getAttribute('ImageTileOption')),
    transparency: int.tryParse(el.getAttribute('Transparency') ?? ''),
    source: el,
  );
}

/// Schreibt/entfernt das Hintergrundbild in [styleGroup], falls es sich vom
/// gelesenen Stand unterscheidet. [binUri] liefert die URI zur Bin-ID.
void patchBackgroundImage(
  XmlElement styleGroup,
  MapBackgroundImage? image,
  String Function(String binId) binUri,
) {
  final orig = readBackgroundImage(styleGroup);
  if (image == null && orig == null) return;
  if (image != null && image.sameAs(orig)) return;
  removeApChildren(styleGroup, 'BackgroundImageData');
  if (image == null) return;
  final el = newAp('BackgroundImageData', {
    'ImageTileOption': urnForTile(image.tile),
    'ImageType': '${kUrn}PngImage',
    if ((image.transparency ?? 0) > 0) 'Transparency': '${image.transparency}',
    'Dirty': dirtyTrue,
    'CustomImageType': '',
  })
    ..children.add(newCorUri(binUri(image.binId)));
  insertOrdered(styleGroup, el, styleGroupChildOrder);
}
