// lib/features/shelf/presentation/widgets/shelf_page.dart
import 'package:cft_note/features/pdf_import_export/services/notebook_file_service.dart';
import 'package:cft_note/features/pdf_import_export/services/pdf_export_service.dart';
import 'package:cft_note/features/pdf_import_export/services/pdf_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../../app/settings/app_settings.dart';
import '../../../../app/settings/settings_dialog.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/i18n/app_strings.dart';
import '../../../canvas/presentation/widgets/canvas_page.dart';
import '../../domain/models/note_folder.dart';
import '../../domain/models/notebook.dart';
import '../../domain/models/shelf_view_options.dart';
import '../controllers/shelf_controller.dart';
import 'create_notebook_dialog.dart';
import 'folder_card.dart';
import 'notebook_card.dart';
import 'notebook_thumbnail.dart';
import 'shelf_list_row.dart';
import 'trash_page.dart';

/// 拖曳時攜帶的資料：被拖的是筆記本還是資料夾
class _DragItem {
  final bool isFolder;
  final String id;
  final String name;
  const _DragItem({required this.isFolder, required this.id, required this.name});
}

class ShelfPage extends StatefulWidget {
  const ShelfPage({super.key});

  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  late final ShelfController _controller;

  /// 是否正在拖曳項目 (用來顯示「移到上一層」的放置區)
  bool _dragging = false;

  // ---- 多選模式 ----
  bool _selecting = false;
  final Set<String> _selNotebooks = {};
  final Set<String> _selFolders = {};
  int get _selCount => _selNotebooks.length + _selFolders.length;

  void _enterSelection() => setState(() => _selecting = true);

  void _exitSelection() => setState(() {
        _selecting = false;
        _selNotebooks.clear();
        _selFolders.clear();
      });

  void _toggleSel(Set<String> set, String id) => setState(() {
        if (!set.add(id)) set.remove(id);
      });

  /// 全選目前這一層；已經全選就改成取消全選
  void _toggleSelectAll() {
    final folders = _controller.currentFolders;
    final notebooks = _controller.currentNotebooks;
    final total = folders.length + notebooks.length;
    setState(() {
      if (total > 0 && _selCount == total) {
        _selFolders.clear();
        _selNotebooks.clear();
      } else {
        _selFolders
          ..clear()
          ..addAll(folders.map((f) => f.id));
        _selNotebooks
          ..clear()
          ..addAll(notebooks.map((n) => n.id));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // initState 不能用 dependOn…，這裡只需要讀一次，用 get… 即可
    final settings =
        context.getInheritedWidgetOfExactType<AppSettingsScope>()?.notifier;
    _controller = ShelfController(settings: settings);
    _controller.addListener(() {
      if (!mounted) return;
      setState(() {});
      // 讀取失敗 / 從備份還原 / 儲存失敗 → 明確告知使用者，而不是默默吞掉
      final warning = _controller.takeLoadWarning();
      if (warning != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(warning), duration: const Duration(seconds: 10)),
          );
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openNotebook(Notebook notebook) async {
    _controller.openNotebook(notebook);
    final route = MaterialPageRoute(
      builder: (ctx) => CanvasPage(shelfController: _controller),
    );
    await Navigator.push(context, route);
    // 存檔已由 CanvasPage 離開時排程；這裡只需要讓書架刷新縮圖 / 排序
    if (mounted) _controller.refresh();
    // push 的 Future 在返回動畫開始時就完成，此時 CanvasPage 還沒 dispose (標籤清單可能尚未同步)。
    // 等轉場結束再刷新一次，系統返回鍵 / 側滑返回時「繼續編輯」數量才會正確。
    await route.completed;
    if (mounted) _controller.refresh();
  }

  void _openTrash() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TrashPage(controller: _controller)),
    );
  }

  /// 移到垃圾桶後的提示 (附「復原」)。[notebookIds] / [folderIds] 為最上層被刪的項目
  void _showTrashedSnack(
    int count, {
    List<String> notebookIds = const [],
    List<String> folderIds = const [],
  }) {
    if (!mounted) return;
    final s = S.of(context);
    final canUndo = notebookIds.isNotEmpty || folderIds.isNotEmpty;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.movedToTrash(count)),
          duration: const Duration(seconds: 4),
          action: canUndo
              ? SnackBarAction(
                  label: s.undo,
                  onPressed: () => _controller.restoreFromTrash(
                    notebookIds: notebookIds,
                    folderIds: folderIds,
                  ),
                )
              : null,
        ),
      );
  }

  // ==========================================================
  // 對話框
  // ==========================================================
  void _showDeleteFolderDialog(NoteFolder folder) {
    final direct = _controller.folderContents(folder.id);
    final all = _controller.folderContents(folder.id, recursive: true);
    final isEmpty = all.notebooks == 0 && all.folders == 0;
    final s = S.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteFolder),
        content: Text(
          isEmpty
              ? s.trashConfirmEmptyFolder(folder.name)
              : s.deleteFolderMovesContents(
                  folder.name,
                  direct.notebooks,
                  direct.folders,
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          if (!isEmpty)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              onPressed: () {
                Navigator.pop(ctx);
                _confirmDeleteFolderWithContents(folder, all);
              },
              child: Text(s.deleteWithContents),
            ),
          ElevatedButton(
            onPressed: () {
              _controller.deleteFolder(folder.id);
              Navigator.pop(ctx);
              // 內容有搬到上一層時，「復原」只會還原空資料夾，所以只有空資料夾才附復原
              _showTrashedSnack(
                1,
                folderIds: isEmpty ? [folder.id] : const [],
              );
            },
            child: Text(isEmpty ? s.moveToTrash : s.deleteFolder),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteFolderWithContents(
    NoteFolder folder,
    ({int notebooks, int folders}) all,
  ) {
    final s = S.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteWithContentsTitle),
        content: Text(
          s.trashConfirmFolderContents(folder.name, all.notebooks, all.folders),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              _controller.deleteFolder(folder.id, deleteContents: true);
              Navigator.pop(ctx);
              _showTrashedSnack(
                1 + all.notebooks + all.folders,
                folderIds: [folder.id],
              );
            },
            child: Text(s.moveToTrash),
          ),
        ],
      ),
    );
  }

  void _showCreateFolderDialog() {
    final textController = TextEditingController();
    final s = S.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          s.newFolder,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: InputDecoration(
            hintText: s.folderName,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            onPressed: () {
              _controller.createFolder(textController.text);
              Navigator.pop(ctx);
            },
            child: Text(s.create),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog({
    required String title,
    required String initial,
    required String confirmLabel,
    required void Function(String) onSubmit,
  }) {
    final textController = TextEditingController(text: initial);
    final s = S.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: textController, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            onPressed: () {
              onSubmit(textController.text);
              Navigator.pop(ctx);
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  void _renameFolder(NoteFolder folder) => _showRenameDialog(
    title: S.of(context).renameFolder,
    initial: folder.name,
    confirmLabel: S.of(context).save,
    onSubmit: (v) => _controller.renameFolder(folder.id, v),
  );

  void _renameNotebook(Notebook nb) => _showRenameDialog(
    title: S.of(context).rename,
    initial: nb.title,
    confirmLabel: S.of(context).confirm,
    onSubmit: (v) => _controller.renameNotebook(nb.id, v),
  );

  void _showDeleteNotebookDialog(Notebook notebook) {
    final s = S.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteNotebook),
        content: Text(s.trashConfirmNotebook(notebook.title)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              _controller.deleteNotebook(notebook.id);
              Navigator.pop(ctx);
              _showTrashedSnack(1, notebookIds: [notebook.id]);
            },
            child: Text(s.moveToTrash),
          ),
        ],
      ),
    );
  }

  Future<void> _exportNotebook(Notebook notebook) async {
    final s = S.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s.exportingPdf),
        duration: const Duration(seconds: 1),
      ),
    );
    final success = await PdfExportService.exportNotebook(notebook);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.pdfExported)),
      );
    }
  }

  Future<void> _exportNoteFile(Notebook notebook) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await NotebookFileService.exportNotebook(notebook);
      if (ok && mounted) messenger.showSnackBar(SnackBar(content: Text(s.noteExported)));
    } catch (_) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(s.importPdfFailed)));
    }
  }

  /// 選一個或多個筆記檔 (.cftnote)，各自還原成可編輯的筆記本，放在目前所在的資料夾。
  /// 一個一個依序處理，單檔失敗 (例如不是筆記檔) 不影響其他檔。
  Future<void> _importNoteFile() async {
    final messenger = ScaffoldMessenger.of(context);
    final List<({String name, String path})> files;
    try {
      files = await NotebookFileService.pickNoteFiles(allowMultiple: true);
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(S.of(context).importNoteFailed)));
      }
      return;
    }
    if (files.isEmpty) return;

    int ok = 0, failed = 0;
    for (int i = 0; i < files.length; i++) {
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            files.length > 1
                ? S.of(context).importingNotes(i + 1, files.length)
                : S.of(context).importingNote,
          ),
          duration: const Duration(minutes: 5), // 處理完會主動收起
        ),
      );
      try {
        final nb = await NotebookFileService.restoreFile(
          files[i].path,
          folderId: _controller.currentFolderId,
        );
        await _controller.addRestoredNotebook(nb);
        ok++;
      } catch (_) {
        failed++;
      }
    }

    if (!mounted) return;
    final s = S.of(context);
    messenger.hideCurrentSnackBar();
    final String msg;
    if (files.length == 1) {
      msg = failed > 0 ? s.importNoteFailed : s.editableRestored;
    } else {
      msg = s.importedNotes(ok, failed);
    }
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  // ==========================================================
  // 多選：搬移 / 刪除
  // ==========================================================
  Future<void> _moveSelected() async {
    if (_selCount == 0) return;
    final s = S.of(context);

    // 資料夾樹 (含「我的筆記櫃」根層)
    final entries = <({String? id, String name, int depth})>[
      (id: null, name: s.myShelf, depth: 0),
    ];
    void walk(String? parent, int depth) {
      final kids = _controller.folders
          .where((f) => f.parentFolderId == parent)
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      for (final f in kids) {
        entries.add((id: f.id, name: f.name, depth: depth));
        walk(f.id, depth + 1);
      }
    }

    walk(null, 1);

    bool enabled(String? target) =>
        _selNotebooks.any((id) => _controller.canMoveNotebook(id, target)) ||
        _selFolders.any((id) => _controller.canMoveFolder(id, target));

    final picked = await showDialog<({String? id})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.moveSelectedTitle),
        contentPadding: const EdgeInsets.only(top: 8, bottom: 8),
        content: SizedBox(
          width: 320,
          height: 360,
          child: ListView(
            children: [
              for (final e in entries)
                ListTile(
                  dense: true,
                  enabled: enabled(e.id),
                  contentPadding: EdgeInsets.only(left: 16.0 + e.depth * 20, right: 16),
                  leading: Icon(
                    e.id == null ? Icons.home_outlined : Icons.folder_rounded,
                    color: enabled(e.id) ? Colors.blueAccent : null,
                  ),
                  title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(ctx, (id: e.id)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
        ],
      ),
    );
    if (picked == null || !mounted) return;

    final target = picked.id;
    int moved = 0;
    // 逐項檢查：前面的搬移可能影響後面的合法性 (例如互相搬進對方)
    for (final id in _selFolders.toList()) {
      if (_controller.canMoveFolder(id, target) &&
          await _controller.moveFolder(id, target)) {
        moved++;
      }
    }
    for (final id in _selNotebooks.toList()) {
      if (_controller.canMoveNotebook(id, target) &&
          await _controller.moveNotebook(id, target)) {
        moved++;
      }
    }
    if (!mounted) return;
    final targetName = target == null
        ? s.myShelf
        : (_controller.folders.where((f) => f.id == target).firstOrNull?.name ??
            s.myShelf);
    _exitSelection();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.movedItemsTo(moved, targetName)),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _deleteSelected() {
    if (_selCount == 0) return;
    final s = S.of(context);
    final nbIds = _selNotebooks.toList();
    final folderIds = _selFolders.toList();
    int innerNb = 0, innerFolders = 0;
    for (final id in folderIds) {
      final c = _controller.folderContents(id, recursive: true);
      innerNb += c.notebooks;
      innerFolders += c.folders;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteSelectedTitle),
        content: Text(
          s.confirmDeleteSelected(nbIds.length, folderIds.length, innerNb, innerFolders),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _performDeleteSelected(nbIds, folderIds);
            },
            child: Text(s.moveToTrash),
          ),
        ],
      ),
    );
  }

  Future<void> _performDeleteSelected(
    List<String> nbIds,
    List<String> folderIds,
  ) async {
    // 資料夾連同內容一起進垃圾桶 (一次處理，還原時也是一整組)
    await _controller.moveToTrash(notebookIds: nbIds, folderIds: folderIds);
    if (!mounted) return;
    _exitSelection();
    _showTrashedSnack(
      nbIds.length + folderIds.length,
      notebookIds: nbIds,
      folderIds: folderIds,
    );
  }

  Widget _checkBadge(bool selected) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? Colors.blueAccent : context.cs.surface.withAlpha(210),
          border: Border.all(
            color: selected ? Colors.blueAccent : context.cs.outline,
            width: 1.5,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, size: 15, color: Colors.white)
            : null,
      );

  /// 多選模式下把格狀卡片包起來：點一下切換選取，內部 (選單等) 不再回應點擊
  Widget _selectableCard({
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
    double radius = 12,
  }) {
    if (!_selecting) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(child: child),
          if (selected)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.blueAccent.withAlpha(28),
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(color: Colors.blueAccent, width: 2),
                  ),
                ),
              ),
            ),
          Positioned(top: 6, left: 6, child: _checkBadge(selected)),
        ],
      ),
    );
  }

  /// 多選模式下把清單列包起來
  Widget _selectableRow({
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) {
    if (!_selecting) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        children: [
          IgnorePointer(child: child),
          if (selected)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.blueAccent.withAlpha(28)),
              ),
            ),
          Positioned(
            right: 9,
            top: 0,
            bottom: 0,
            child: Center(child: _checkBadge(selected)),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // 拖曳搬移
  // ==========================================================
  /// 長按後拖動。用長按而不是直接拖，才不會和捲動手勢打架。
  Widget _draggable(_DragItem item, Widget child) {
    if (_selecting) return child; // 多選模式不拖曳
    return LongPressDraggable<_DragItem>(
      data: item,
      delay: const Duration(milliseconds: 300),
      hapticFeedbackOnStart: false,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _dragFeedback(item),
      childWhenDragging: Opacity(opacity: 0.3, child: child),
      onDragStarted: () => setState(() => _dragging = true),
      onDragEnd: (_) {
        if (mounted) setState(() => _dragging = false);
      },
      child: child,
    );
  }

  Widget _dragFeedback(_DragItem item) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: context.cs.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              item.isFolder ? Icons.folder_rounded : Icons.book_rounded,
              size: 20,
              color: item.isFolder ? Colors.blueAccent : Colors.blueGrey,
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.cs.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _canDrop(_DragItem item, String? targetFolderId) => item.isFolder
      ? _controller.canMoveFolder(item.id, targetFolderId)
      : _controller.canMoveNotebook(item.id, targetFolderId);

  Future<void> _drop(_DragItem item, String? targetFolderId, String targetName) async {
    final ok = item.isFolder
        ? await _controller.moveFolder(item.id, targetFolderId)
        : await _controller.moveNotebook(item.id, targetFolderId);
    if (!ok || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(S.of(context).movedTo(item.name, targetName)),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  /// 把 [child] 變成資料夾的放置目標；被拖著的項目移到上面時會高亮
  Widget _folderDropTarget(NoteFolder folder, Widget child, {double radius = 12}) {
    return DragTarget<_DragItem>(
      onWillAcceptWithDetails: (d) => _canDrop(d.data, folder.id),
      onAcceptWithDetails: (d) => _drop(d.data, folder.id, folder.name),
      builder: (ctx, candidates, _) {
        final hot = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          foregroundDecoration: hot
              ? BoxDecoration(
                  color: Colors.blueAccent.withAlpha(30),
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(color: Colors.blueAccent, width: 2),
                )
              : null,
          child: child,
        );
      },
    );
  }

  /// 「上一層」的放置目標 (目前所在資料夾的父層，null = 我的筆記櫃)
  String? get _parentId => _controller.currentFolder?.parentFolderId;

  String get _parentName {
    final pid = _parentId;
    if (pid == null) return S.of(context).myShelf;
    for (final f in _controller.folders) {
      if (f.id == pid) return f.name;
    }
    return S.of(context).myShelf;
  }

  Widget _moveUpTarget(Widget Function(bool hot) builder) {
    return DragTarget<_DragItem>(
      onWillAcceptWithDetails: (d) => _canDrop(d.data, _parentId),
      onAcceptWithDetails: (d) => _drop(d.data, _parentId, _parentName),
      builder: (ctx, candidates, _) => builder(candidates.isNotEmpty),
    );
  }

  Widget _buildMoveUpBanner() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: _moveUpTarget(
        (hot) => Material(
          color: hot ? Colors.blueAccent : context.appColors.moveUpBanner,
          elevation: 3,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.drive_file_move_outline,
                  size: 20,
                  color: hot ? Colors.white : Colors.blueAccent,
                ),
                const SizedBox(width: 8),
                Text(
                  S.of(context).dropHereToMove(_parentName),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: hot ? Colors.white : Colors.blueAccent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // 排序 / 檢視切換 (AppBar)
  // ==========================================================
  PopupMenuItem<String> _checkItem(String value, String label, bool checked) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: checked
                ? const Icon(Icons.check, size: 18, color: Colors.blueAccent)
                : null,
          ),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildSortButton() {
    final c = _controller;
    final s = S.of(context);
    return PopupMenuButton<String>(
      tooltip: s.sortBy,
      icon: Icon(Icons.sort, color: context.cs.onSurface),
      onSelected: (v) {
        switch (v) {
          case 'modified':
            c.setSort(key: ShelfSortKey.modified);
          case 'name':
            c.setSort(key: ShelfSortKey.name);
          case 'asc':
            c.setSort(ascending: true);
          case 'desc':
            c.setSort(ascending: false);
        }
      },
      itemBuilder: (ctx) => [
        _checkItem('modified', s.modifiedTime, c.sortKey == ShelfSortKey.modified),
        _checkItem('name', s.name, c.sortKey == ShelfSortKey.name),
        const PopupMenuDivider(),
        _checkItem('asc', s.ascending, c.sortAscending),
        _checkItem('desc', s.descending, !c.sortAscending),
      ],
    );
  }

  Widget _buildViewToggle() {
    final isGrid = _controller.viewMode == ShelfViewMode.grid;
    final s = S.of(context);
    return IconButton(
      tooltip: isGrid ? s.switchToList : s.switchToGrid,
      icon: Icon(
        isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded,
        color: context.cs.onSurface,
      ),
      onPressed: () => _controller.setViewMode(
        isGrid ? ShelfViewMode.list : ShelfViewMode.grid,
      ),
    );
  }

  // ==========================================================
  // build
  // ==========================================================
  @override
  Widget build(BuildContext context) {
    final inFolder = _controller.currentFolderId != null;
    final s = S.of(context);
    final cs = context.cs;

    return PopScope(
      // 手機返回鍵：資料夾內 → 回上一層；首頁 → 二次確認後才離開 App
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
      backgroundColor: context.appColors.shelfBackground,
      appBar: AppBar(
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        // 返回箭頭也是放置目標：把項目拖到這裡 = 移到上一層
        leading: _selecting
            ? IconButton(
                icon: Icon(Icons.close, color: cs.onSurface),
                tooltip: s.cancelSelection,
                onPressed: _exitSelection,
              )
            : inFolder
            ? _moveUpTarget(
                (hot) => IconButton(
                  icon: Icon(
                    Icons.arrow_back,
                    color: hot ? Colors.blueAccent : cs.onSurface,
                  ),
                  style: hot
                      ? IconButton.styleFrom(
                          backgroundColor: Colors.blueAccent.withAlpha(40),
                        )
                      : null,
                  tooltip: s.backUpOneLevel,
                  onPressed: _controller.exitFolder,
                ),
              )
            : null,
        title: Text(
          _selecting
              ? s.selectedCount(_selCount)
              : (_controller.currentFolder?.name ?? s.myShelf),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: cs.onSurface,
          ),
        ),
        actions: _selecting
            ? [
                IconButton(
                  tooltip: _selCount ==
                              _controller.currentFolders.length +
                                  _controller.currentNotebooks.length &&
                          _selCount > 0
                      ? s.deselectAll
                      : s.selectAll,
                  icon: Icon(Icons.select_all, color: cs.onSurface),
                  onPressed: _toggleSelectAll,
                ),
                IconButton(
                  tooltip: s.moveSelected,
                  icon: Icon(
                    Icons.drive_file_move_outline,
                    color: _selCount == 0 ? cs.onSurface.withAlpha(80) : cs.onSurface,
                  ),
                  onPressed: _selCount == 0 ? null : _moveSelected,
                ),
                IconButton(
                  tooltip: s.delete,
                  icon: Icon(
                    Icons.delete_outline,
                    color: _selCount == 0 ? cs.onSurface.withAlpha(80) : Colors.redAccent,
                  ),
                  onPressed: _selCount == 0 ? null : _deleteSelected,
                ),
                const SizedBox(width: 4),
              ]
            : [
          // 繼續編輯：只放圖示 + 數量徽章，不佔標題空間 (文字改成長按提示)
          if (_controller.openTabs.isNotEmpty)
            IconButton(
              tooltip: s.continueEditing(_controller.openTabs.length),
              style: IconButton.styleFrom(
                backgroundColor: Colors.blue.withAlpha(20),
                foregroundColor: Colors.blueAccent,
              ),
              icon: Badge(
                label: Text('${_controller.openTabs.length}'),
                backgroundColor: Colors.blueAccent,
                child: const Icon(Icons.tab, size: 20),
              ),
              onPressed: () {
                final idx = _controller.activeTabIndex
                    .clamp(0, _controller.openTabs.length - 1);
                _openNotebook(_controller.openTabs[idx]);
              },
            ),
          IconButton(
            tooltip: s.selectItems,
            icon: Icon(Icons.checklist_rounded, color: cs.onSurface),
            onPressed: _enterSelection,
          ),
          _buildSortButton(),
          _buildViewToggle(),
          // 垃圾桶 (有項目時顯示數量徽章)
          IconButton(
            tooltip: s.trash,
            icon: _controller.trashCount > 0
                ? Badge(
                    label: Text('${_controller.trashCount}'),
                    child: Icon(Icons.delete_outline, color: cs.onSurface),
                  )
                : Icon(Icons.delete_outline, color: cs.onSurface),
            onPressed: _openTrash,
          ),
          // ★ 全域設定 (主題 / 語言)
          IconButton(
            tooltip: s.settings,
            icon: Icon(Icons.settings_outlined, color: cs.onSurface),
            onPressed: () => SettingsDialog.show(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          _controller.viewMode == ShelfViewMode.grid
              ? _buildGridView()
              : _buildListView(),
          if (_controller.currentFolders.isEmpty &&
              _controller.currentNotebooks.isEmpty &&
              !inFolder)
            Align(
              alignment: const Alignment(0, 0.7),
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    S.of(context).emptyShelfHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14),
                  ),
                ),
              ),
            ),
          if (_dragging && inFolder) _buildMoveUpBanner(),
        ],
      ),
    ),
    );
  }

  /// 手機返回鍵：資料夾內 → 回上一層；首頁 → 二次確認後離開 App
  Future<void> _handleBack() async {
    if (_selecting) {
      _exitSelection();
      return;
    }
    if (_controller.currentFolderId != null) {
      _controller.exitFolder();
      return;
    }
    final s = S.of(context);
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.exitAppTitle),
        content: Text(s.exitAppMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.exit),
          ),
        ],
      ),
    );
    if (exit == true) {
      await SystemNavigator.pop();
    }
  }

  // ==========================================================
  // 小圖示 (格狀)
  // ==========================================================
  Widget _buildGridView() {
    final currentFolders = _controller.currentFolders;
    final currentNotebooks = _controller.currentNotebooks;

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 160).clamp(2, 6).toInt();
        // 總卡片數 = 1(新增卡片) + 資料夾數 + 筆記本數
        final lead = _selecting ? 0 : 1; // 多選模式不顯示「新增」卡片
        final totalItems = lead + currentFolders.length + currentNotebooks.length;

        return GridView.builder(
          // 拖曳時頂端有放置區，多留一點空間避免蓋住第一排
          padding: EdgeInsets.fromLTRB(20, _dragging && _controller.currentFolderId != null ? 64 : 20, 20, 20),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 18,
            mainAxisSpacing: 22,
            childAspectRatio: 0.65,
          ),
          itemCount: totalItems,
          itemBuilder: (context, index) {
            if (lead == 1 && index == 0) return _buildAddNewCard();

            final itemIndex = index - lead;
            if (itemIndex < currentFolders.length) {
              return _buildFolderGridItem(currentFolders[itemIndex]);
            }
            return _buildNotebookGridItem(
              currentNotebooks[itemIndex - currentFolders.length],
            );
          },
        );
      },
    );
  }

  Widget _buildFolderGridItem(NoteFolder folder) {
    final c = _controller.folderContents(folder.id);
    final card = _selectableCard(
      selected: _selFolders.contains(folder.id),
      onTap: () => _toggleSel(_selFolders, folder.id),
      child: FolderCard(
        folder: folder,
        itemCount: c.notebooks + c.folders,
        onTap: () => _controller.enterFolder(folder.id),
        onRename: () => _renameFolder(folder),
        onDelete: () => _showDeleteFolderDialog(folder),
      ),
    );
    return _folderDropTarget(
      folder,
      _draggable(_DragItem(isFolder: true, id: folder.id, name: folder.name), card),
    );
  }

  Widget _buildNotebookGridItem(Notebook notebook) {
    final card = _selectableCard(
      selected: _selNotebooks.contains(notebook.id),
      onTap: () => _toggleSel(_selNotebooks, notebook.id),
      child: NotebookCard(
        notebook: notebook,
        onTap: () => _openNotebook(notebook),
        onRename: () => _renameNotebook(notebook),
        onDuplicate: () => _controller.duplicateNotebook(notebook),
        onDelete: () => _showDeleteNotebookDialog(notebook),
        onExport: () => _exportNotebook(notebook),
        onExportNote: () => _exportNoteFile(notebook),
      ),
    );
    return _draggable(
      _DragItem(isFolder: false, id: notebook.id, name: notebook.title),
      card,
    );
  }

  // ==========================================================
  // 精簡清單 (詳細資料)
  // ==========================================================
  Widget _buildListView() {
    final folders = _controller.currentFolders;
    final notebooks = _controller.currentNotebooks;

    return LayoutBuilder(
      builder: (context, constraints) {
        final showInfo = constraints.maxWidth >= 560;
        final lead = _selecting ? 0 : 1; // 1 = 新增列 (多選模式不顯示)
        final itemCount = lead + folders.length + notebooks.length;

        return Column(
          children: [
            // 拖曳時頂端有放置區，把標題列往下推
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: _dragging && _controller.currentFolderId != null ? 44 : 0,
            ),
            _buildListHeader(showInfo),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: itemCount,
                itemBuilder: (context, index) {
                  if (lead == 1 && index == 0) return _buildAddNewRow();
                  final i = index - lead;
                  if (i < folders.length) {
                    return _buildFolderRow(folders[i], showInfo);
                  }
                  return _buildNotebookRow(notebooks[i - folders.length], showInfo);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildListHeader(bool showInfo) {
    Widget cell(String label, {ShelfSortKey? key, double? width}) {
      final active = key != null && _controller.sortKey == key;
      final text = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? Colors.blueAccent : context.cs.onSurfaceVariant,
              ),
            ),
          ),
          if (active)
            Icon(
              _controller.sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
              size: 14,
              color: Colors.blueAccent,
            ),
        ],
      );
      final inner = key == null
          ? Align(alignment: Alignment.centerLeft, child: text)
          : InkWell(
              onTap: () => _controller.toggleSortByColumn(key),
              child: Align(alignment: Alignment.centerLeft, child: text),
            );
      return width == null
          ? Expanded(child: inner)
          : SizedBox(width: width, child: inner);
    }

    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: context.cs.surfaceContainerHighest,
        border: Border(bottom: BorderSide(color: context.cs.outlineVariant)),
      ),
      child: Row(
        children: [
          const SizedBox(width: ShelfListRow.iconWidth),
          cell(S.of(context).name, key: ShelfSortKey.name),
          cell(S.of(context).modifiedTime, key: ShelfSortKey.modified, width: ShelfListRow.modifiedWidth),
          if (showInfo) cell(S.of(context).info, width: ShelfListRow.infoWidth),
          const SizedBox(width: ShelfListRow.menuWidth),
        ],
      ),
    );
  }

  Widget _buildFolderRow(NoteFolder folder, bool showInfo) {
    final c = _controller.folderContents(folder.id);
    final rowWidget = ShelfListRow(
      leading: Icon(Icons.folder_rounded, size: 26, color: Colors.blueAccent.withAlpha(200)),
      name: folder.name,
      modifiedText: _formatDateTime(folder.updatedAt),
      infoText: S.of(context).itemCount(c.notebooks + c.folders),
      showInfo: showInfo,
      onTap: () => _controller.enterFolder(folder.id),
      trailing: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_vert, size: 18, color: Colors.grey),
        onSelected: (v) {
          if (v == 'rename') _renameFolder(folder);
          if (v == 'delete') _showDeleteFolderDialog(folder);
        },
        itemBuilder: (ctx) => FolderCard.menuItems(S.of(context)),
      ),
    );
    final row = _selectableRow(
      selected: _selFolders.contains(folder.id),
      onTap: () => _toggleSel(_selFolders, folder.id),
      child: rowWidget,
    );
    return _folderDropTarget(
      folder,
      _draggable(_DragItem(isFolder: true, id: folder.id, name: folder.name), row),
      radius: 0,
    );
  }

  Widget _buildNotebookRow(Notebook nb, bool showInfo) {
    final rowWidget = ShelfListRow(
      leading: _buildNotebookListIcon(nb),
      name: nb.title,
      modifiedText: _formatDateTime(nb.updatedAt),
      infoText: S.of(context).pageCount(nb.pageCount),
      showInfo: showInfo,
      onTap: () => _openNotebook(nb),
      trailing: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_vert, size: 18, color: Colors.grey),
        onSelected: (v) {
          if (v == 'rename') _renameNotebook(nb);
          if (v == 'duplicate') _controller.duplicateNotebook(nb);
          if (v == 'delete') _showDeleteNotebookDialog(nb);
          if (v == 'export') _exportNotebook(nb);
          if (v == 'export_note') _exportNoteFile(nb);
        },
        itemBuilder: (ctx) => NotebookCard.menuItems(S.of(context)),
      ),
    );
    final row = _selectableRow(
      selected: _selNotebooks.contains(nb.id),
      onTap: () => _toggleSel(_selNotebooks, nb.id),
      child: rowWidget,
    );
    return _draggable(_DragItem(isFolder: false, id: nb.id, name: nb.title), row);
  }

  /// 精簡清單的筆記本圖示：第一頁預覽圖 (左側保留封面色書脊)
  Widget _buildNotebookListIcon(Notebook nb) {
    const double maxW = 30;
    const double maxH = 36;
    final aspect = NotebookThumbnail.aspectOf(nb);
    double w = maxH * aspect;
    double h = maxH;
    if (w > maxW) {
      w = maxW;
      h = maxW / aspect;
    }
    const radius = BorderRadius.horizontal(
      left: Radius.circular(2),
      right: Radius.circular(4),
    );
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: nb.coverColor,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(40),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.only(left: 3),
          child: NotebookThumbnail(
            key: ValueKey('thumb_${nb.id}'),
            notebook: nb,
            logicalWidth: w,
          ),
        ),
      ),
    );
  }

  String _formatDateTime(DateTime d) {
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${p(d.month)}/${p(d.day)} ${p(d.hour)}:${p(d.minute)}';
  }

  // ==========================================================
  // 新增項目 (選單：新增筆記本 / 新增資料夾)
  // ==========================================================
  Widget _buildAddMenu({required Widget child}) {
    final s = S.of(context);
    return PopupMenuButton<String>(
      tooltip: s.addEllipsis,
      offset: const Offset(0, 50),
      onSelected: (val) async {
        if (val == 'notebook') {
          showDialog(
            context: context,
            builder: (ctx) => CreateNotebookDialog(
              onCreate: (res) => _controller.createNotebook(
                title: res.title,
                coverColor: res.color,
              ),
            ),
          );
        } else if (val == 'folder') {
          _showCreateFolderDialog();
        } else if (val == 'pdf') {
          await _importPdfAsNotebook();
        } else if (val == 'cftnote') {
          await _importNoteFile();
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'notebook',
          child: Row(
            children: [
              const Icon(Icons.book_outlined, color: Colors.blueAccent),
              const SizedBox(width: 8),
              Text(s.newNotebook),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'folder',
          child: Row(
            children: [
              const Icon(Icons.create_new_folder_outlined, color: Colors.amber),
              const SizedBox(width: 8),
              Text(s.newFolder),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'cftnote',
          child: Row(
            children: [
              const Icon(Icons.upload_file_outlined, color: Colors.green),
              const SizedBox(width: 8),
              Text(s.importNoteFile),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'pdf',
          child: Row(
            children: [
              const Icon(Icons.picture_as_pdf_outlined, color: Colors.redAccent),
              const SizedBox(width: 8),
              Text(s.importPdf),
            ],
          ),
        ),
      ],
      child: child,
    );
  }

  /// 選一個或多個 PDF，各自建立成新筆記本 (以檔名為標題)，放在目前所在的資料夾。
  /// 一個一個依序處理，單檔失敗不影響其他檔。
  Future<void> _importPdfAsNotebook() async {
    final messenger = ScaffoldMessenger.of(context);
    final List<({String name, String path})> files;
    try {
      files = await PdfService.pickPdfFiles(allowMultiple: true);
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(S.of(context).importPdfFailed)));
      }
      return;
    }
    if (files.isEmpty) return;

    int ok = 0, failed = 0;
    bool restoredSingle = false;
    for (int i = 0; i < files.length; i++) {
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            files.length > 1
                ? S.of(context).importingPdfs(i + 1, files.length)
                : S.of(context).importingPdf,
          ),
          duration: const Duration(minutes: 5), // 處理完會主動收起
        ),
      );
      try {
        final picked = await PdfService.loadPdfFile(
          name: files[i].name,
          path: files[i].path,
          restoreBundle: true,
        );
        // 本 App 匯出的「可編輯 PDF」：還原成原本的筆記本 (筆跡仍可編輯)
        if (picked.bundle != null) {
          final nb = await picked.bundle!.restore(folderId: _controller.currentFolderId);
          await _controller.addRestoredNotebook(nb);
          restoredSingle = true;
          ok++;
          continue;
        }
        if (picked.pages.isEmpty) {
          failed++;
          continue;
        }
        await _controller.createNotebookFromPdf(
          title: picked.title,
          pdfPages: picked.pages,
        );
        ok++;
      } catch (e) {
        failed++;
      }
    }

    if (!mounted) return;
    final s = S.of(context);
    messenger.hideCurrentSnackBar();
    if (files.length == 1) {
      if (failed > 0) {
        messenger.showSnackBar(SnackBar(content: Text(s.importPdfFailed)));
      } else if (restoredSingle) {
        messenger.showSnackBar(SnackBar(content: Text(s.editableRestored)));
      }
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(s.importedPdfs(ok, failed))));
  }

  Widget _buildAddNewRow() {
    return _buildAddMenu(
      child: Container(
        height: ShelfListRow.rowHeight,
        decoration: BoxDecoration(
          color: context.cs.surface,
          border: Border(bottom: BorderSide(color: context.cs.outlineVariant.withAlpha(110))),
        ),
        child: Row(
          children: [
            SizedBox(
              width: ShelfListRow.iconWidth,
              child: Center(
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.blue.withAlpha(20),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add, size: 16, color: Colors.blueAccent),
                ),
              ),
            ),
            Text(
              S.of(context).newItem,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.blueAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddNewCard() {
    return _buildAddMenu(
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: context.cs.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.cs.outlineVariant, width: 1.5),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.blue.withAlpha(20),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add, color: Colors.blueAccent, size: 26),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      S.of(context).newItem,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}