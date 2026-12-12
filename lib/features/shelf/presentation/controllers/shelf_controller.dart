// lib/features/shelf/presentation/controllers/shelf_controller.dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import '../../../../app/settings/app_settings.dart';
import '../../../../core/i18n/app_strings.dart';
import '../../../canvas/domain/models/canvas_prefs.dart';
import '../../../document/data/storage_service.dart';
import '../../../document/domain/note_page.dart';
import '../../../pdf_import_export/services/pdf_service.dart';
import '../../domain/models/note_folder.dart';
import '../../domain/models/notebook.dart';
import '../../domain/models/shelf_view_options.dart';

class ShelfController extends ChangeNotifier {
  List<Notebook> notebooks = [];
  List<NoteFolder> folders = [];
  bool isLoading = true;

  /// 垃圾桶：已「刪除」但尚未永久刪除的項目 (保留原本的資料夾關係，30 天後自動清除)
  final List<Notebook> trashNotebooks = [];
  final List<NoteFolder> trashFolders = [];
  static const Duration trashRetention = Duration(days: 30);

  final List<Notebook> openTabs = [];
  int activeTabIndex = 0;

  // 當前所在資料夾 ID (null 代表根目錄「我的筆記櫃」)
  String? currentFolderId;

  /// 讀取存檔失敗時為 true：此時不寫入磁碟，避免用「空資料」覆蓋掉還讀不出來的存檔
  bool _readOnly = false;
  String? _pendingWarning;

  /// 取出一次性的警告訊息 (讀取失敗 / 從備份還原 / 儲存失敗…)，供 UI 顯示
  String? takeLoadWarning() {
    final w = _pendingWarning;
    _pendingWarning = null;
    return w;
  }

  void _collectStorageWarnings() {
    final w = StorageService.takeWarnings();
    if (w.isNotEmpty) {
      _pendingWarning = [?_pendingWarning, ...w].join('\n');
    }
  }

  // ------------------------------------------
  // 顯示方式與排序 (會記錄在全域設定檔，重開 App 後還原)
  // ------------------------------------------
  final AppSettings? _settings;
  late ShelfViewMode viewMode;
  late ShelfSortKey sortKey;
  late bool sortAscending; // 預設：最近修改的在前

  void _persistView() => _settings?.saveShelfView(
        viewMode: viewMode,
        sortKey: sortKey,
        ascending: sortAscending,
      );

  void setViewMode(ShelfViewMode mode) {
    if (viewMode == mode) return;
    viewMode = mode;
    _persistView();
    notifyListeners();
  }

  void setSort({ShelfSortKey? key, bool? ascending}) {
    final newKey = key ?? sortKey;
    final newAsc = ascending ?? sortAscending;
    if (newKey == sortKey && newAsc == sortAscending) return;
    sortKey = newKey;
    sortAscending = newAsc;
    _persistView();
    notifyListeners();
  }

  /// 點擊清單欄位標題：同一欄 → 反轉方向；換欄 → 名稱預設升序、時間預設降序
  void toggleSortByColumn(ShelfSortKey key) {
    if (sortKey == key) {
      sortAscending = !sortAscending;
    } else {
      sortKey = key;
      sortAscending = key == ShelfSortKey.name;
    }
    _persistView();
    notifyListeners();
  }

  /// 自然排序：數字依「數值」比較 (筆記 2 < 筆記 10)，其餘部分不分大小寫。
  /// 數字用位數 + 字串比較，不轉成 int，所以再長的數字也不會溢位。
  static int _naturalCompare(String a, String b) {
    final ra = RegExp(r'\d+|\D+').allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
    final rb = RegExp(r'\d+|\D+').allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
    final n = ra.length < rb.length ? ra.length : rb.length;
    for (int i = 0; i < n; i++) {
      final x = ra[i], y = rb[i];
      final xNum = x.codeUnitAt(0) >= 0x30 && x.codeUnitAt(0) <= 0x39;
      final yNum = y.codeUnitAt(0) >= 0x30 && y.codeUnitAt(0) <= 0x39;
      int c;
      if (xNum && yNum) {
        final xs = x.replaceFirst(RegExp(r'^0+(?=\d)'), '');
        final ys = y.replaceFirst(RegExp(r'^0+(?=\d)'), '');
        c = xs.length != ys.length ? xs.length.compareTo(ys.length) : xs.compareTo(ys);
        if (c == 0) c = x.length.compareTo(y.length); // 1 與 01：位數少的在前，結果穩定
      } else {
        c = x.compareTo(y);
      }
      if (c != 0) return c;
    }
    return ra.length.compareTo(rb.length);
  }

  int _compare(String nameA, DateTime timeA, String idA, String nameB,
      DateTime timeB, String idB) {
    int c = sortKey == ShelfSortKey.name
        ? _naturalCompare(nameA, nameB)
        : timeA.compareTo(timeB);
    if (c == 0) c = _naturalCompare(nameA, nameB);
    if (c == 0) c = idA.compareTo(idB);
    return sortAscending ? c : -c;
  }

  // 取得當前目錄下的資料夾與筆記本 (已依目前排序設定排序；資料夾永遠在筆記本前面)
  List<NoteFolder> get currentFolders {
    final list = folders.where((f) => f.parentFolderId == currentFolderId).toList();
    list.sort((a, b) => _compare(a.name, a.updatedAt, a.id, b.name, b.updatedAt, b.id));
    return list;
  }

  List<Notebook> get currentNotebooks {
    final list = notebooks.where((n) => n.folderId == currentFolderId).toList();
    list.sort((a, b) => _compare(a.title, a.updatedAt, a.id, b.title, b.updatedAt, b.id));
    return list;
  }

  /// 找不到時回傳 null (原本 firstWhere 會直接丟 StateError)
  NoteFolder? get currentFolder =>
      currentFolderId == null ? null : _folderById(currentFolderId!);

  NoteFolder? _folderById(String id) {
    for (final f in folders) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// 資料夾的完整路徑 (例如「課程 / 數學」)；null / 找不到回傳空字串 (代表最外層)
  String folderPathOf(String? folderId) {
    final names = <String>[];
    final seen = <String>{};
    var id = folderId;
    while (id != null && seen.add(id)) {
      final f = _folderById(id);
      if (f == null) break;
      names.insert(0, f.name);
      id = f.parentFolderId;
    }
    return names.join(' / ');
  }

  ShelfController({AppSettings? settings}) : _settings = settings {
    viewMode = settings?.shelfViewMode ?? ShelfViewMode.grid;
    sortKey = settings?.shelfSortKey ?? ShelfSortKey.modified;
    sortAscending = settings?.shelfSortAscending ?? false;
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    List<Notebook>? loaded;
    List<NoteFolder>? loadedFolders;
    try {
      loaded = await StorageService.loadNotebooks();
      loadedFolders = await StorageService.loadFolders();
    } catch (e, st) {
      debugPrint('讀取存檔失敗：$e\n$st');
      _readOnly = true;
      _pendingWarning = S.current.loadError(e);
    }

    if (loadedFolders != null) {
      folders = loadedFolders.where((f) => f.deletedAt == null).toList();
      trashFolders.addAll(loadedFolders.where((f) => f.deletedAt != null));
    }
    if (loaded != null && loaded.isNotEmpty) {
      notebooks = loaded.where((n) => n.deletedAt == null).toList();
      trashNotebooks.addAll(loaded.where((n) => n.deletedAt != null));
    } else {
      // 不預設建立筆記本：書架留空，由使用者自己新增 (避免刪光後重開又長出一本)
      notebooks = [];
    }
    await _purgeExpiredTrash();

    try {
      final session = await StorageService.loadSession();
      if (session != null) {
        final List<dynamic> openIds = (session['openTabIds'] as List?) ?? [];
        openTabs.clear();
        for (final id in openIds) {
          final match = notebooks.where((n) => n.id == id).firstOrNull;
          if (match != null) openTabs.add(match);
        }
        final savedIndex = session['activeTabIndex'] as int? ?? 0;
        activeTabIndex =
            openTabs.isNotEmpty ? savedIndex.clamp(0, openTabs.length - 1) : 0;
      }
    } catch (e) {
      debugPrint('讀取 session 失敗 (忽略)：$e');
    }

    // 預先開啟上次正在看的 PDF，使用者點進筆記時目前頁可以更快出現
    if (openTabs.isNotEmpty) {
      final nb = openTabs[activeTabIndex.clamp(0, openTabs.length - 1)];
      if (nb.pages.isNotEmpty) {
        final page =
            nb.pages[nb.lastViewedPageIndex.clamp(0, nb.pages.length - 1)];
        final path = page.pdfFilePath;
        if (path != null) PdfService.warmUp(path);
      }
    }

    _collectStorageWarnings();
    isLoading = false;
    notifyListeners();
  }

  // ------------------------------------------
  // 增量存檔：只重寫「有改動」的筆記本 (一本一個檔案)
  // ------------------------------------------
  final Set<String> _dirtyNotebookIds = {};
  final Set<String> _removedNotebookIds = {};

  /// 標記這些筆記本的內容 / 狀態有變，下次存檔時會重新寫入
  void markNotebooksDirty(Iterable<String> ids) => _dirtyNotebookIds.addAll(ids);

  Future<void> _persist() async {
    if (_readOnly) return;
    // 先取走待存清單 (同步)，存檔期間新增的標記留給下一輪
    final dirtyIds = Set<String>.of(_dirtyNotebookIds);
    final removed = Set<String>.of(_removedNotebookIds);
    _dirtyNotebookIds.clear();
    _removedNotebookIds.clear();
    // 垃圾桶裡的筆記本一樣存檔 (以 deletedAt 區分)，這樣重開 App 還找得回來
    final all = [...notebooks, ...trashNotebooks];
    final changed = all.where((n) => dirtyIds.contains(n.id)).toList();
    final failed = await StorageService.saveNotebooksIncremental(
      all: all,
      changed: changed,
      removedIds: removed,
    );
    _dirtyNotebookIds.addAll(failed); // 編碼失敗的下次再試
    await StorageService.saveFolders([...folders, ...trashFolders]);
    await StorageService.saveSession(
      openTabIds: openTabs.map((n) => n.id).toList(),
      activeTabIndex: activeTabIndex,
    );
    _collectStorageWarnings();
  }

  /// 只存檔、不通知 UI (畫布自動存檔用，避免書架無謂重建)
  Future<void> saveToDisk() => _persist();

  /// 只存「開啟的分頁」(很小)。開啟筆記本時用，不必重新編碼全部筆記內容
  Future<void> _persistSession() async {
    if (_readOnly) return;
    await StorageService.saveSession(
      openTabIds: openTabs.map((n) => n.id).toList(),
      activeTabIndex: activeTabIndex,
    );
    _collectStorageWarnings();
  }

  /// 通知 UI 重繪 (不存檔)
  void refresh() => notifyListeners();

  Timer? _deferredSaveTimer;

  /// 延後存檔：離開畫布時用。jsonEncode 全部筆記很重，
  /// 若在返回轉場結束的那一刻同步執行，畫面會卡住；等轉場跑完再存。
  void saveToDiskSoon([Duration delay = const Duration(milliseconds: 500)]) {
    _deferredSaveTimer?.cancel();
    _deferredSaveTimer = Timer(delay, () {
      _deferredSaveTimer = null;
      unawaited(_persist());
    });
  }

  @override
  void dispose() {
    // 還有排隊中的延後存檔就立刻補存，避免遺失
    if (_deferredSaveTimer != null) {
      _deferredSaveTimer!.cancel();
      _deferredSaveTimer = null;
      unawaited(_persist());
    }
    super.dispose();
  }

  // ------------------------------------------
  // 資料夾操作
  // ------------------------------------------
  Future<void> createFolder(String name) async {
    final newFolder = NoteFolder(
      id: 'folder_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? S.current.untitledFolder : name.trim(),
      createdAt: DateTime.now(),
      parentFolderId: currentFolderId,
    );
    folders.insert(0, newFolder);
    _touchFolder(currentFolderId); // 父資料夾內容有異動
    await _persist();
    notifyListeners();
  }

  void _touchFolder(String? id) {
    if (id == null) return;
    final f = _folderById(id);
    if (f != null) f.updatedAt = DateTime.now();
  }

  Future<void> renameFolder(String id, String newName) async {
    final idx = folders.indexWhere((f) => f.id == id);
    if (idx != -1 && newName.trim().isNotEmpty) {
      folders[idx].name = newName.trim();
      folders[idx].updatedAt = DateTime.now();
      await _persist();
      notifyListeners();
    }
  }

  /// 某資料夾底下所有子孫資料夾的 ID (含防循環)
  Set<String> _descendantFolderIds(String id) {
    final result = <String>{};
    final queue = <String>[id];
    while (queue.isNotEmpty) {
      final cur = queue.removeLast();
      for (final f in folders) {
        if (f.parentFolderId == cur && result.add(f.id)) {
          queue.add(f.id);
        }
      }
    }
    result.remove(id);
    return result;
  }

  /// 資料夾內容統計 (供刪除對話框顯示)。
  /// [recursive] 為 false 只算直接子層，true 則包含所有子孫。
  ({int notebooks, int folders}) folderContents(String id, {bool recursive = false}) {
    if (!recursive) {
      return (
        notebooks: notebooks.where((n) => n.folderId == id).length,
        folders: folders.where((f) => f.parentFolderId == id).length,
      );
    }
    final subs = _descendantFolderIds(id);
    return (
      notebooks: notebooks.where((n) => n.folderId == id || subs.contains(n.folderId)).length,
      folders: subs.length,
    );
  }

  /// 刪除資料夾 (移到垃圾桶)。
  /// 預設 ([deleteContents] = false)：裡面的筆記本與子資料夾「移到上一層」，只有資料夾本身進垃圾桶。
  /// 明確指定 [deleteContents] = true 才會連同所有子孫內容一併移到垃圾桶。
  Future<void> deleteFolder(String id, {bool deleteContents = false}) =>
      moveToTrash(folderIds: [id], deleteContents: deleteContents);

  // ------------------------------------------
  // 垃圾桶
  // ------------------------------------------
  /// 把筆記本 / 資料夾移到垃圾桶。
  /// [deleteContents] 為 false 時，資料夾裡的內容會先移到上一層，只有資料夾本身進垃圾桶。
  /// 資料夾連同內容進垃圾桶時，整棵子樹蓋同一個時間，還原 / 清除時會一起處理。
  Future<void> moveToTrash({
    Iterable<String> notebookIds = const [],
    Iterable<String> folderIds = const [],
    bool deleteContents = true,
  }) async {
    final nbSet = <String>{...notebookIds};
    final fSet = <String>{};
    for (final id in folderIds) {
      final target = _folderById(id);
      if (target == null) continue;
      fSet.add(id);
      if (deleteContents) {
        fSet.addAll(_descendantFolderIds(id));
      } else {
        for (final n in notebooks) {
          if (n.folderId == id) {
            n.folderId = target.parentFolderId;
            _dirtyNotebookIds.add(n.id);
          }
        }
        for (final f in folders) {
          if (f.parentFolderId == id) f.parentFolderId = target.parentFolderId;
        }
      }
    }
    if (deleteContents) {
      nbSet.addAll(
        notebooks.where((n) => n.folderId != null && fSet.contains(n.folderId)).map((n) => n.id),
      );
    }

    final movedNb = notebooks.where((n) => nbSet.contains(n.id)).toList();
    final movedF = folders.where((f) => fSet.contains(f.id)).toList();
    if (movedNb.isEmpty && movedF.isEmpty) return;

    // 使用者正站在被刪的資料夾裡 → 退回最近一層沒被刪的上層 (必須在移出 folders 之前算)
    String? cur = currentFolderId;
    while (cur != null && fSet.contains(cur)) {
      cur = _folderById(cur)?.parentFolderId;
    }
    currentFolderId = cur;

    // 被刪項目原本所在的資料夾：內容有異動
    for (final f in movedF) {
      if (f.parentFolderId == null || !fSet.contains(f.parentFolderId)) {
        _touchFolder(f.parentFolderId);
      }
    }
    for (final n in movedNb) {
      if (n.folderId == null || !fSet.contains(n.folderId)) _touchFolder(n.folderId);
    }

    final now = DateTime.now();
    for (final n in movedNb) {
      n.deletedAt = now;
      _dirtyNotebookIds.add(n.id);
    }
    for (final f in movedF) {
      f.deletedAt = now;
    }
    notebooks.removeWhere((n) => nbSet.contains(n.id));
    folders.removeWhere((f) => fSet.contains(f.id));
    trashNotebooks.addAll(movedNb);
    trashFolders.addAll(movedF);
    openTabs.removeWhere((n) => nbSet.contains(n.id));
    _clampActiveTab();

    await _persist();
    notifyListeners();
  }

  Set<String> _trashDescendantFolderIds(String id) {
    final result = <String>{};
    final queue = <String>[id];
    while (queue.isNotEmpty) {
      final cur = queue.removeLast();
      for (final f in trashFolders) {
        if (f.parentFolderId == cur && result.add(f.id)) queue.add(f.id);
      }
    }
    result.remove(id);
    return result;
  }

  /// 垃圾桶最上層的資料夾 / 筆記本 (父層也在垃圾桶裡的，跟著父層一起處理，不單獨列出)
  List<NoteFolder> get trashRootFolders {
    final ids = trashFolders.map((f) => f.id).toSet();
    final list = trashFolders
        .where((f) => f.parentFolderId == null || !ids.contains(f.parentFolderId))
        .toList();
    list.sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
    return list;
  }

  List<Notebook> get trashRootNotebooks {
    final ids = trashFolders.map((f) => f.id).toSet();
    final list = trashNotebooks
        .where((n) => n.folderId == null || !ids.contains(n.folderId))
        .toList();
    list.sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
    return list;
  }

  int get trashCount => trashRootFolders.length + trashRootNotebooks.length;

  /// 垃圾桶中某資料夾 (含子孫) 的內容數量
  ({int notebooks, int folders}) trashFolderContents(String id) {
    final subs = _trashDescendantFolderIds(id);
    return (
      notebooks: trashNotebooks
          .where((n) => n.folderId == id || subs.contains(n.folderId))
          .length,
      folders: subs.length,
    );
  }

  /// 距離自動永久刪除還剩幾天 (至少 0)
  int trashDaysLeft(DateTime? deletedAt) {
    if (deletedAt == null) return 0;
    final left = trashRetention - DateTime.now().difference(deletedAt);
    if (left.isNegative) return 0;
    return (left.inHours / 24).ceil();
  }

  /// 從垃圾桶還原。放回原本所在的資料夾；原資料夾已不存在就放回最外層。
  /// 資料夾會連同當初一起進垃圾桶的內容一起還原。回傳還原了幾個項目。
  Future<int> restoreFromTrash({
    Iterable<String> notebookIds = const [],
    Iterable<String> folderIds = const [],
  }) async {
    int count = 0;
    for (final id in folderIds) {
      final root = trashFolders.where((f) => f.id == id).firstOrNull;
      if (root == null) continue;
      final sub = <String>{id, ..._trashDescendantFolderIds(id)};
      final pid = root.parentFolderId;
      root.parentFolderId = (pid != null && _folderById(pid) != null) ? pid : null;
      final fs = trashFolders.where((f) => sub.contains(f.id)).toList();
      final nbs = trashNotebooks
          .where((n) => n.folderId != null && sub.contains(n.folderId))
          .toList();
      for (final f in fs) {
        f.deletedAt = null;
      }
      for (final n in nbs) {
        n.deletedAt = null;
        _dirtyNotebookIds.add(n.id);
      }
      trashFolders.removeWhere((f) => sub.contains(f.id));
      trashNotebooks.removeWhere((n) => nbs.contains(n));
      folders.addAll(fs);
      notebooks.addAll(nbs);
      _touchFolder(root.parentFolderId);
      count++;
    }
    for (final id in notebookIds) {
      final nb = trashNotebooks.where((n) => n.id == id).firstOrNull;
      if (nb == null) continue;
      final fid = nb.folderId;
      if (fid == null || _folderById(fid) == null) nb.folderId = null;
      nb.deletedAt = null;
      _dirtyNotebookIds.add(nb.id);
      trashNotebooks.remove(nb);
      notebooks.add(nb);
      _touchFolder(nb.folderId);
      count++;
    }
    if (count > 0) {
      await _persist();
      notifyListeners();
    }
    return count;
  }

  /// 永久刪除垃圾桶中的項目 (資料夾連同內容)，並回收不再被引用的 PDF
  Future<void> deleteForever({
    Iterable<String> notebookIds = const [],
    Iterable<String> folderIds = const [],
  }) async {
    final fSet = <String>{};
    for (final id in folderIds) {
      if (!trashFolders.any((f) => f.id == id)) continue;
      fSet.add(id);
      fSet.addAll(_trashDescendantFolderIds(id));
    }
    final nbSet = <String>{...notebookIds};
    nbSet.addAll(
      trashNotebooks.where((n) => n.folderId != null && fSet.contains(n.folderId)).map((n) => n.id),
    );
    final removed = trashNotebooks.where((n) => nbSet.contains(n.id)).toList();
    if (removed.isEmpty && fSet.isEmpty) return;
    trashNotebooks.removeWhere((n) => nbSet.contains(n.id));
    trashFolders.removeWhere((f) => fSet.contains(f.id));
    _removedNotebookIds.addAll(removed.map((n) => n.id));
    await _persist();
    await _evictUnusedPdfs(removed);
    notifyListeners();
  }

  Future<void> emptyTrash() => deleteForever(
        notebookIds: trashNotebooks.map((n) => n.id).toList(),
        folderIds: trashFolders.map((f) => f.id).toList(),
      );

  /// 啟動時清掉超過保留期限的項目
  Future<void> _purgeExpiredTrash() async {
    final limit = DateTime.now().subtract(trashRetention);
    bool expired(DateTime? d) => d != null && d.isBefore(limit);
    final nbs = trashNotebooks.where((n) => expired(n.deletedAt)).toList();
    final fs = trashFolders.where((f) => expired(f.deletedAt)).toList();
    if (nbs.isEmpty && fs.isEmpty) return;
    trashNotebooks.removeWhere((n) => nbs.contains(n));
    trashFolders.removeWhere((f) => fs.contains(f));
    _removedNotebookIds.addAll(nbs.map((n) => n.id));
    await _persist();
    await _evictUnusedPdfs(nbs);
  }

  // ------------------------------------------
  // 拖曳搬移
  // ------------------------------------------
  /// 筆記本能否搬到 [targetFolderId] (null = 最外層)
  bool canMoveNotebook(String id, String? targetFolderId) {
    final nb = notebooks.where((n) => n.id == id).firstOrNull;
    if (nb == null || nb.folderId == targetFolderId) return false;
    if (targetFolderId != null && _folderById(targetFolderId) == null) return false;
    return true;
  }

  /// 資料夾能否搬到 [targetParentId] (null = 最外層)。
  /// 不能搬進自己或自己的子孫 (會形成循環)，也不用搬到原本所在位置。
  bool canMoveFolder(String id, String? targetParentId) {
    final f = _folderById(id);
    if (f == null || f.parentFolderId == targetParentId) return false;
    if (targetParentId == null) return true;
    if (targetParentId == id) return false;
    if (_folderById(targetParentId) == null) return false;
    return !_descendantFolderIds(id).contains(targetParentId);
  }

  /// 搬移筆記本。不改變筆記本自己的修改時間，只更新相關資料夾的時間。
  Future<bool> moveNotebook(String id, String? targetFolderId) async {
    if (!canMoveNotebook(id, targetFolderId)) return false;
    final nb = notebooks.firstWhere((n) => n.id == id);
    _touchFolder(nb.folderId);
    nb.folderId = targetFolderId;
    _dirtyNotebookIds.add(nb.id);
    _touchFolder(targetFolderId);
    await _persist();
    notifyListeners();
    return true;
  }

  Future<bool> moveFolder(String id, String? targetParentId) async {
    if (!canMoveFolder(id, targetParentId)) return false;
    final f = _folderById(id)!;
    _touchFolder(f.parentFolderId);
    f.parentFolderId = targetParentId;
    _touchFolder(targetParentId);
    await _persist();
    notifyListeners();
    return true;
  }

  void enterFolder(String folderId) {
    currentFolderId = folderId;
    notifyListeners();
  }

  void exitFolder() {
    if (currentFolderId == null) return;
    currentFolderId = currentFolder?.parentFolderId;
    notifyListeners();
  }

  // ------------------------------------------
  // 筆記本操作
  // ------------------------------------------
  void openNotebook(Notebook notebook) {
    final existingIndex = openTabs.indexWhere((nb) => nb.id == notebook.id);
    if (existingIndex != -1) {
      activeTabIndex = existingIndex;
    } else {
      openTabs.add(notebook);
      activeTabIndex = openTabs.length - 1;
    }
    // 只記錄分頁；筆記內容沒有變，不必重新編碼存檔 (原本這裡會讓點開筆記時卡一下)
    unawaited(_persistSession());
    notifyListeners();
  }

  Future<void> createNotebook({required String title, required Color coverColor}) async {
    final newBook = Notebook(
      id: Notebook.generateId(),
      title: title.trim().isEmpty ? S.current.untitledNotebook : title.trim(),
      coverColor: coverColor,
      updatedAt: DateTime.now(),
      folderId: currentFolderId,
      // ★ 新筆記本的第一頁沿用「上次修改好的」空白頁樣式
      pages: [
        NotePage(
          id: 'page_1',
          width: CanvasPrefs.initial.blankPageWidth,
          height: CanvasPrefs.initial.blankPageHeight,
          background: CanvasPrefs.initial.lastBlankBackground,
        ),
      ],
    );
    notebooks.insert(0, newBook);
    _dirtyNotebookIds.add(newBook.id);
    _touchFolder(currentFolderId);
    await _persist();
    notifyListeners();
  }

  /// 直接把 PDF 匯入成新筆記本：每一頁 PDF 對應一頁，放在目前所在的資料夾
  Future<Notebook> createNotebookFromPdf({
    required String title,
    required List<PdfPageData> pdfPages,
  }) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final newBook = Notebook(
      id: Notebook.generateId(),
      title: title.trim().isEmpty ? S.current.untitledNotebook : title.trim(),
      coverColor: Notebook.presetCoverColors.first,
      updatedAt: DateTime.now(),
      folderId: currentFolderId,
      pages: [
        for (int i = 0; i < pdfPages.length; i++)
          NotePage(
            id: 'pdf_page_${stamp}_$i',
            cachedBackgroundImage: pdfPages[i].initialImage,
            width: pdfPages[i].width,
            height: pdfPages[i].height,
            pdfFilePath: pdfPages[i].filePath,
            pdfPageNumber: pdfPages[i].pageNumber,
            renderedScale: 1.0,
          ),
      ],
    );
    notebooks.insert(0, newBook);
    _dirtyNotebookIds.add(newBook.id);
    _touchFolder(currentFolderId);
    await _persist();
    notifyListeners();
    return newBook;
  }

  /// 把「可編輯 PDF」還原出來的筆記本加進書架 (放在目前所在的資料夾)
  Future<Notebook> addRestoredNotebook(Notebook restored) async {
    restored.folderId = currentFolderId;
    notebooks.insert(0, restored);
    _dirtyNotebookIds.add(restored.id);
    _touchFolder(currentFolderId);
    await _persist();
    notifyListeners();
    return restored;
  }

  Future<void> renameNotebook(String id, String newTitle) async {
    final index = notebooks.indexWhere((nb) => nb.id == id);
    if (index != -1 && newTitle.trim().isNotEmpty) {
      notebooks[index].title = newTitle.trim();
      notebooks[index].updatedAt = DateTime.now();
      _dirtyNotebookIds.add(notebooks[index].id);
      await _persist();
      notifyListeners();
    }
  }

  /// 複製筆記本：新 id + 頁面/筆劃深層複製，副本與原本完全獨立
  Future<void> duplicateNotebook(Notebook target) async {
    final cloned =
        target.duplicate(title: '${target.title} ${S.current.copySuffix}');
    notebooks.insert(0, cloned);
    _dirtyNotebookIds.add(cloned.id);
    await _persist();
    notifyListeners();
  }

  /// 刪除筆記本 (移到垃圾桶)
  Future<void> deleteNotebook(String id) => moveToTrash(notebookIds: [id]);

  Future<void> notifyNotebookUpdated() async {
    markNotebooksDirty(openTabs.map((n) => n.id));
    await _persist();
    notifyListeners();
  }

  // ------------------------------------------
  // 內部輔助
  // ------------------------------------------
  void _clampActiveTab() {
    if (openTabs.isEmpty) {
      activeTabIndex = 0;
    } else if (activeTabIndex >= openTabs.length) {
      activeTabIndex = openTabs.length - 1;
    }
  }

  /// 已不再被任何筆記本引用的 PDF → 關閉已開啟的 PdfDocument，釋放原生記憶體
  Future<void> _evictUnusedPdfs(List<Notebook> removed) async {
    if (removed.isEmpty) return;
    final stillUsed = <String>{
      for (final nb in [...notebooks, ...trashNotebooks])
        for (final p in nb.pages)
          ?p.pdfFilePath,
    };
    final candidates = <String>{
      for (final nb in removed)
        for (final p in nb.pages)
          ?p.pdfFilePath,
    };
    for (final path in candidates.difference(stillUsed)) {
      await PdfService.evictDocument(path);
      await PdfService.deleteManaged(path); // 倉庫內已沒人引用 → 刪檔回收空間
    }
  }
}