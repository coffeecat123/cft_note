// lib/features/shelf/presentation/widgets/trash_page.dart
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/i18n/app_strings.dart';
import '../controllers/shelf_controller.dart';

/// 垃圾桶：列出被刪除的筆記本 / 資料夾，可還原或永久刪除。
class TrashPage extends StatelessWidget {
  final ShelfController controller;
  const TrashPage({super.key, required this.controller});

  String _fmt(DateTime d) {
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${p(d.month)}/${p(d.day)}';
  }

  Future<bool> _confirm(BuildContext context, String message, String action) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final s = S.of(context);
        final cs = context.cs;

        final entries = <_Entry>[
          for (final f in controller.trashRootFolders)
            _Entry(
              isFolder: true,
              id: f.id,
              name: f.name,
              deletedAt: f.deletedAt!,
              count: () {
                final c = controller.trashFolderContents(f.id);
                return c.notebooks + c.folders;
              }(),
            ),
          for (final n in controller.trashRootNotebooks)
            _Entry(
              isFolder: false,
              id: n.id,
              name: n.title,
              deletedAt: n.deletedAt!,
              color: n.coverColor,
            ),
        ]..sort((a, b) => b.deletedAt.compareTo(a.deletedAt));

        return Scaffold(
          backgroundColor: context.appColors.shelfBackground,
          appBar: AppBar(
            backgroundColor: cs.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0.5,
            title: Text(
              s.trash,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: cs.onSurface),
            ),
            actions: [
              if (entries.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  icon: const Icon(Icons.delete_forever_outlined, size: 20),
                  label: Text(s.emptyTrash),
                  onPressed: () async {
                    if (await _confirm(
                      context,
                      s.confirmEmptyTrash(entries.length),
                      s.emptyTrash,
                    )) {
                      await controller.emptyTrash();
                    }
                  },
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: entries.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline, size: 56, color: cs.onSurfaceVariant.withAlpha(120)),
                      const SizedBox(height: 12),
                      Text(s.trashEmpty, style: TextStyle(color: cs.onSurfaceVariant)),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Container(
                      width: double.infinity,
                      color: cs.surfaceContainerHighest,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text(
                        s.trashHint,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: cs.outlineVariant.withAlpha(110),
                        ),
                        itemBuilder: (context, i) => _row(context, entries[i]),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _row(BuildContext context, _Entry e) {
    final s = S.of(context);
    final cs = context.cs;
    final info = s.trashInfo(_fmt(e.deletedAt), controller.trashDaysLeft(e.deletedAt));
    return Material(
      color: cs.surface,
      child: ListTile(
        leading: e.isFolder
            ? Icon(Icons.folder_rounded, size: 28, color: Colors.blueAccent.withAlpha(200))
            : Container(
                width: 24,
                height: 30,
                decoration: BoxDecoration(
                  color: e.color,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(2),
                    right: Radius.circular(4),
                  ),
                ),
              ),
        title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          e.isFolder ? '${s.itemCount(e.count)}・$info' : info,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: s.restore,
              icon: const Icon(Icons.restore_from_trash_outlined, color: Colors.blueAccent),
              onPressed: () async {
                await controller.restoreFromTrash(
                  notebookIds: e.isFolder ? const [] : [e.id],
                  folderIds: e.isFolder ? [e.id] : const [],
                );
                if (context.mounted) _snack(context, s.restoredItem(e.name));
              },
            ),
            IconButton(
              tooltip: s.deletePermanently,
              icon: const Icon(Icons.delete_forever_outlined, color: Colors.redAccent),
              onPressed: () async {
                if (await _confirm(
                  context,
                  s.confirmDeleteForever(e.name),
                  s.deletePermanently,
                )) {
                  await controller.deleteForever(
                    notebookIds: e.isFolder ? const [] : [e.id],
                    folderIds: e.isFolder ? [e.id] : const [],
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Entry {
  final bool isFolder;
  final String id;
  final String name;
  final DateTime deletedAt;
  final int count;
  final Color? color;
  const _Entry({
    required this.isFolder,
    required this.id,
    required this.name,
    required this.deletedAt,
    this.count = 0,
    this.color,
  });
}
