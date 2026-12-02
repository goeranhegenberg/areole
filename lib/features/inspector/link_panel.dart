// Seitenleisten-Register „Link": Link, Anhänge und Bild des ausgewählten
// Zweigs (Referenz-Gruppe „Zweigelemente").

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../content/content_actions.dart';
import '../content/content_commands.dart';
import '../content/content_store.dart';
import '../content/link_target.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import 'inspector_kit.dart';

SidebarPanel linkPanel() => SidebarPanel(
  id: SidebarPanels.link,
  label: 'Link',
  title: 'Link · Anhänge · Bild',
  icon: Icons.link_rounded,
  order: 40,
  builder: (context, ctx) => LinkPanel(ctx: ctx),
);

class LinkPanel extends StatelessWidget {
  const LinkPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    return InspectorFrame(
      ctx: ctx,
      emptyIcon: Icons.link_rounded,
      builder: (context, topic) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LinkSection(ctx: ctx, topic: topic),
          _AttachmentSection(ctx: ctx, topic: topic),
          _ImageSection(ctx: ctx, topic: topic),
        ],
      ),
    );
  }
}

IconData linkKindIcon(LinkKind k) => switch (k) {
  LinkKind.web => Icons.public_rounded,
  LinkKind.file => Icons.description_outlined,
  LinkKind.folder => Icons.folder_outlined,
  LinkKind.topic => Icons.account_tree_outlined,
  LinkKind.email => Icons.alternate_email_rounded,
};

class _LinkSection extends StatelessWidget {
  const _LinkSection({required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final link = topic.hyperlink;
    if (link == null) {
      return InspectorSection(
        title: 'Link',
        icon: Icons.link_rounded,
        child: Align(
          alignment: Alignment.centerLeft,
          child: PanelButton(
            key: const Key('panel-link-add'),
            icon: Icons.add_link_rounded,
            label: keysText('Link hinzufügen …  (Strg+K)'),
            primary: true,
            onPressed: () => runContentCommand(ctx, ContentCommandIds.link),
          ),
        ),
      );
    }
    final kind = LinkTarget.kindOf(link.url);
    return InspectorSection(
      title: 'Link',
      icon: Icons.link_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: p.chromeRaised,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            child: InkWell(
              key: const Key('panel-link-open'),
              borderRadius: BorderRadius.circular(AreoleRadius.l),
              onTap: () => ContentActions.openLink(ctx, topic),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AreoleRadius.l),
                  border: Border.all(color: p.chromeLine),
                ),
                child: Row(
                  children: [
                    Icon(linkKindIcon(kind), size: 20, color: p.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            LinkTarget.kindLabel(kind),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            LinkTarget.describe(link, ctx.doc!.map),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: p.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      kind == LinkKind.topic
                          ? Icons.my_location_rounded
                          : Icons.open_in_new_rounded,
                      size: 16,
                      color: p.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PanelButton(
                icon: Icons.edit_outlined,
                label: 'Bearbeiten',
                onPressed: () => runContentCommand(ctx, ContentCommandIds.link),
              ),
              PanelButton(
                key: const Key('panel-link-remove'),
                icon: Icons.link_off_rounded,
                label: 'Entfernen',
                onPressed: () => ContentActions.setLink(ctx.doc!, null),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AttachmentSection extends StatelessWidget {
  const _AttachmentSection({required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  static IconData _icon(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'png' ||
      'jpg' ||
      'jpeg' ||
      'gif' ||
      'bmp' ||
      'webp' => Icons.image_outlined,
      'doc' ||
      'docx' ||
      'odt' ||
      'txt' ||
      'md' ||
      'rtf' => Icons.article_outlined,
      'xls' || 'xlsx' || 'csv' || 'ods' => Icons.table_chart_outlined,
      'zip' || '7z' || 'rar' => Icons.folder_zip_outlined,
      'mmap' => Icons.hub_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = ctx.doc!;
    final list = topic.attachments;
    return InspectorSection(
      title: 'Anhänge',
      icon: Icons.attach_file_rounded,
      count: list.length,
      trailing: MiniIconButton(
        key: const Key('panel-attach-add'),
        icon: Icons.add_rounded,
        tooltip: keysText('Dateien anhängen … (Strg+Umschalt+H)'),
        onPressed: () => ContentActions.pickAttachments(ctx),
      ),
      child: list.isEmpty
          ? const EmptyHint(
              icon: Icons.attach_file_rounded,
              title: 'Keine Anhänge',
              text:
                  'Dateien werden in die Map eingebettet und reisen mit '
                  'der .mmap mit.',
              compact: true,
            )
          : Column(
              children: [
                for (var i = 0; i < list.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: Key('panel-attachment-$i'),
                        borderRadius: BorderRadius.circular(AreoleRadius.m),
                        onTap: () =>
                            ContentActions.openAttachment(ctx, list[i]),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AreoleRadius.m),
                            border: Border.all(color: p.chromeLine),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _icon(list[i].name),
                                size: 19,
                                color: p.accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      list[i].name.isEmpty
                                          ? '(ohne Namen)'
                                          : list[i].name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: kAreoleFont,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: p.text,
                                      ),
                                    ),
                                    Text(
                                      () {
                                        final b = ContentStore.binBytes(
                                          doc.map,
                                          list[i].binId,
                                        );
                                        return b == null
                                            ? 'fehlt in der Datei'
                                            : _size(b.length);
                                      }(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              MiniIconButton(
                                icon: Icons.download_rounded,
                                tooltip: 'Speichern unter …',
                                onPressed: () =>
                                    ContentActions.saveAttachmentAs(
                                      ctx,
                                      list[i],
                                    ),
                              ),
                              MiniIconButton(
                                key: Key('panel-attachment-remove-$i'),
                                icon: Icons.close_rounded,
                                tooltip: 'Anhang entfernen',
                                danger: true,
                                onPressed: () =>
                                    ContentActions.removeAttachment(
                                      doc,
                                      topic.id,
                                      i,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ImageSection extends StatelessWidget {
  const _ImageSection({required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = ctx.doc!;
    final img = topic.image;
    if (img == null) {
      return InspectorSection(
        title: 'Bild',
        icon: Icons.image_outlined,
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            PanelButton(
              key: const Key('panel-image-file'),
              icon: Icons.add_photo_alternate_outlined,
              label: 'Aus Datei …',
              primary: true,
              onPressed: () => ContentActions.pickImage(ctx),
            ),
            PanelButton(
              icon: Icons.content_paste_rounded,
              label: 'Aus Zwischenablage',
              onPressed: () => ContentActions.pasteImage(ctx),
            ),
          ],
        ),
      );
    }
    final bytes = ContentStore.binBytes(doc.map, img.binId);
    final pos = topic.imagePosition ?? ImagePosition.left;
    return InspectorSection(
      title: 'Bild',
      icon: Icons.image_outlined,
      trailing: MiniIconButton(
        key: const Key('panel-image-remove'),
        icon: Icons.delete_outline_rounded,
        tooltip: 'Bild entfernen',
        danger: true,
        onPressed: () => ContentActions.removeImage(doc),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 120,
            decoration: BoxDecoration(
              color: p.chromeRaised,
              borderRadius: BorderRadius.circular(AreoleRadius.l),
              border: Border.all(color: p.chromeLine),
            ),
            clipBehavior: Clip.antiAlias,
            padding: const EdgeInsets.all(8),
            child: bytes == null
                ? Center(
                    child: Text(
                      'Bilddaten fehlen in der Datei',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                : Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => Center(
                      child: Text(
                        'Format wird nicht angezeigt (z. B. EMF)',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Text('Lage zum Text', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          SegmentedButton<ImagePosition>(
            key: const Key('panel-image-position'),
            showSelectedIcon: false,
            style: segmentedStyle(p),
            segments: const [
              ButtonSegment(
                value: ImagePosition.left,
                icon: Icon(Icons.align_horizontal_left_rounded, size: 16),
                tooltip: 'Bild links (Standard)',
              ),
              ButtonSegment(
                value: ImagePosition.above,
                icon: Icon(Icons.align_vertical_top_rounded, size: 16),
                tooltip: 'Bild oben',
              ),
              ButtonSegment(
                value: ImagePosition.right,
                icon: Icon(Icons.align_horizontal_right_rounded, size: 16),
                tooltip: 'Bild rechts',
              ),
              ButtonSegment(
                value: ImagePosition.below,
                icon: Icon(Icons.align_vertical_bottom_rounded, size: 16),
                tooltip: 'Bild unten',
              ),
            ],
            selected: {pos},
            onSelectionChanged: (s) => ContentActions.setImagePosition(
              doc,
              s.first == ImagePosition.left ? null : s.first,
            ),
          ),
          const SizedBox(height: 8),
          _WidthSlider(ctx: ctx, topic: topic),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PanelButton(
                icon: Icons.photo_size_select_actual_outlined,
                label: 'Originalgröße',
                onPressed: () => ContentActions.resetImageSize(doc, topic.id),
              ),
              PanelButton(
                icon: Icons.swap_horiz_rounded,
                label: 'Ersetzen …',
                onPressed: () => ContentActions.pickImage(ctx),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Breitenregler: Vorschau während des Ziehens, ein Undo-Schritt am Ende.
class _WidthSlider extends StatefulWidget {
  const _WidthSlider({required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  State<_WidthSlider> createState() => _WidthSliderState();
}

class _WidthSliderState extends State<_WidthSlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w =
        _drag ?? (widget.topic.image?.width ?? 19).clamp(4, 120).toDouble();
    return Row(
      children: [
        Text('Breite', style: Theme.of(context).textTheme.labelMedium),
        Expanded(
          child: Slider(
            key: const Key('panel-image-width'),
            min: 4,
            max: 120,
            value: w,
            onChanged: (v) => setState(() => _drag = v),
            onChangeEnd: (v) {
              setState(() => _drag = null);
              ContentActions.setImageWidth(widget.ctx.doc!, widget.topic.id, v);
            },
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            '${w.toStringAsFixed(w < 10 ? 1 : 0).replaceAll('.', ',')} mm',
            textAlign: TextAlign.end,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: p.textBody,
            ),
          ),
        ),
      ],
    );
  }
}
