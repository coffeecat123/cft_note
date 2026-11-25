// lib/features/document/data/storage_service.dart
//
// 安全儲存：
//  1. 原子寫入：先寫 .tmp 並 flush，再 rename 覆蓋，中途當機不會留下寫一半的檔案
//  2. 滾動備份：每次覆蓋前把上一個完好版本複製成 .bak
//  3. 損毀隔離：主檔解析失敗時不覆蓋，改名為 .corrupt-<時間>，並從 .bak 還原
//  4. 寫入序列化 + 合併：同一檔案的寫入排隊執行，排隊中的舊內容會被較新的取代
//  5. 單本損壞不影響其他：壞掉的筆記本另存 .skipped-<時間> 供人工救援
//  6. 不再靜默吞錯：失敗會記錄並累積警告供 UI 顯示
//  7. 筆記本「一本一個檔案」(notebooks/<id>.json) + 索引檔 (cft_notebook_index.json，記錄順序)：
//     存檔只重新編碼、重寫有改動的那幾本；舊版單一大檔 cft_notebooks.json 首次啟動時自動拆分
import 'dart:convert';
import 'dart:io';

import 'package:cft_note/core/i18n/app_strings.dart';
import 'package:cft_note/features/shelf/domain/models/note_folder.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';

import '../../shelf/domain/models/notebook.dart';

class StorageService {
  static const String _foldersFileName = 'cft_folders.json';
  static const String _fileName = 'cft_notebooks.json'; // 舊版 (單一大檔)，僅用於遷移
  static const String _indexFileName = 'cft_notebook_index.json';
  static const String _notebookDir = 'notebooks';
  static const String _sessionFileName = 'cft_session.json'; // 記錄開啟的 Tab
  static const String _canvasPrefsFileName = 'cft_canvas_prefs.json'; // 畫筆 / 顏色 / 頁面顯示方式 / 空白頁背景
  static const String _appSettingsFileName = 'cft_app_settings.json'; // 全域設定 (主題 / 語言)

  // ------------------------------------------------------------
  // 警告收集 (供 UI 顯示)
  // ------------------------------------------------------------
  static final List<String> _warnings = [];

  /// 取出並清空目前累積的警告
  static List<String> takeWarnings() {
    final w = List<String>.from(_warnings);
    _warnings.clear();
    return w;
  }

  static void _warn(String message) {
    debugPrint('[Storage] $message');
    _warnings.add(message);
  }

  static Future<File> _getLocalFile(String name) async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/$name');
  }

  // ------------------------------------------------------------
  // 寫入 (序列化 + 合併 + 原子)
  // ------------------------------------------------------------
  static final Map<String, int> _version = {};
  static final Map<String, Future<void>> _tail = {};

  static Future<void> _write(String name, String content) {
    final v = (_version[name] ?? 0) + 1;
    _version[name] = v;
    final prev = _tail[name] ?? Future<void>.value();
    final next = prev
        .then<void>((_) async {
          // 排隊期間若已有更新的內容，這份就不用寫了
          if (_version[name] != v) return;
          await _atomicWrite(name, content);
        })
        .catchError((Object e, StackTrace st) {
          _warn(S.current.saveFailed(name, e));
        });
    _tail[name] = next;
    return next;
  }

  static Future<void> _atomicWrite(String name, String content) async {
    final file = await _getLocalFile(name);
    final tmp = File('${file.path}.tmp');
    final bak = File('${file.path}.bak');

    // 檔名可能含子資料夾 (notebooks/xxx.json)
    await file.parent.create(recursive: true);
    await tmp.writeAsString(content, flush: true);

    // 上一個完好版本留作備份
    if (await file.exists() && await file.length() > 0) {
      try {
        await file.copy(bak.path);
      } catch (e) {
        debugPrint('[Storage] 備份失敗：$e');
      }
    }

    try {
      await tmp.rename(file.path);
    } on FileSystemException {
      // 部分平台不允許 rename 覆蓋既有檔案
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    }
  }

  // ------------------------------------------------------------
  // 讀取 (含損毀偵測與備份還原)
  // ------------------------------------------------------------
  static Object? _tryDecode(String text, bool Function(Object?) isValid) {
    try {
      final decoded = jsonDecode(text);
      return isValid(decoded) ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String _stamp() => DateTime.now().millisecondsSinceEpoch.toString();

  /// 回傳解碼後的內容；檔案不存在回傳 null。
  /// I/O 錯誤 (權限、磁碟) 會直接丟出例外 → 呼叫端必須視為「讀取失敗」而非「沒有資料」。
  static Future<Object?> _readJson(
    String name,
    bool Function(Object?) isValid,
  ) async {
    final file = await _getLocalFile(name);
    final bak = File('${file.path}.bak');

    if (await file.exists()) {
      final contents = await file.readAsString();
      if (contents.trim().isNotEmpty) {
        final decoded = _tryDecode(contents, isValid);
        if (decoded != null) return decoded;

        // 主檔損毀 → 保留證據，絕不覆蓋
        final aside = '${file.path}.corrupt-${_stamp()}';
        try {
          await file.rename(aside);
          _warn(S.current.fileCorruptMovedAside(
              name, aside.split(Platform.pathSeparator).last));
        } catch (e) {
          _warn(S.current.fileCorruptCantMove(name, e));
        }
      }
      // 空檔案 (例如舊版寫入中斷) 直接走備份流程
    } else if (!await bak.exists()) {
      return null; // 全新安裝
    }

    if (await bak.exists()) {
      final decoded = _tryDecode(await bak.readAsString(), isValid);
      if (decoded != null) {
        try {
          await bak.copy(file.path);
        } catch (_) {}
        _warn(S.current.restoredFromBackup);
        return decoded;
      }
    }
    _warn(S.current.noUsableBackup);
    return null;
  }

  // ------------------------------------------------------------
  // 資料夾
  // ------------------------------------------------------------
  static Future<void> saveFolders(List<NoteFolder> folders) async {
    final String json;
    try {
      json = jsonEncode(folders.map((f) => f.toJson()).toList());
    } catch (e) {
      _warn(S.current.foldersEncodeFailed(e));
      return;
    }
    await _write(_foldersFileName, json);
  }

  static Future<List<NoteFolder>?> loadFolders() async {
    final decoded = await _readJson(_foldersFileName, (d) => d is List);
    if (decoded == null) return null;
    final result = <NoteFolder>[];
    for (final j in decoded as List) {
      try {
        result.add(NoteFolder.fromJson(j as Map<String, dynamic>));
      } catch (e) {
        debugPrint('[Storage] 略過損壞的資料夾項目：$e');
      }
    }
    return result;
  }

  // ------------------------------------------------------------
  // 筆記本 (一本一個檔案 + 索引)
  // ------------------------------------------------------------
  static String _nbFile(String id) =>
      '$_notebookDir/${id.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_')}.json';

  /// 增量存檔：只編碼、只寫入 [changed] 這幾本；[all] 決定索引 (順序)；[removedIds] 會刪檔。
  /// 回傳「編碼失敗」的筆記本 id，呼叫端應保留它們的「待存」標記以便下次重試。
  /// 編碼在呼叫當下同步完成 → 取得一致的快照，之後的修改不會混進來。
  static Future<Set<String>> saveNotebooksIncremental({
    required List<Notebook> all,
    required Iterable<Notebook> changed,
    Iterable<String> removedIds = const [],
  }) async {
    final failed = <String>{};
    final writes = <Future<void>>[];
    for (final n in changed) {
      final String json;
      try {
        json = jsonEncode(n.toJson());
      } catch (e) {
        // 編碼失敗時絕對不能動磁碟上的舊檔
        _warn(S.current.notebooksEncodeFailed(e));
        failed.add(n.id);
        continue;
      }
      writes.add(_write(_nbFile(n.id), json));
    }
    // 順序：先寫筆記本檔，再寫索引，最後才刪檔 → 任何時刻當機都不會留下指向不存在檔案的索引
    await Future.wait(writes);
    await _write(
      _indexFileName,
      jsonEncode({'version': 2, 'order': all.map((n) => n.id).toList()}),
    );
    for (final id in removedIds) {
      await _deleteNotebookFile(id);
    }
    return failed;
  }

  static Future<void> _deleteNotebookFile(String id) async {
    final name = _nbFile(id);
    try {
      await (_tail[name] ?? Future<void>.value()); // 等排隊中的寫入完成，避免刪完又被寫回
      final f = await _getLocalFile(name);
      for (final x in [f, File('${f.path}.bak'), File('${f.path}.tmp')]) {
        if (await x.exists()) await x.delete();
      }
    } catch (e) {
      debugPrint('[Storage] 刪除筆記本檔案失敗 ($id)：$e');
    }
  }

  /// 把解析不了的原始資料另存，避免下次儲存時被永久丟掉
  static Future<void> _dumpSkipped(String baseName, List<Object?> skipped) async {
    try {
      final file = await _getLocalFile(baseName);
      await file.parent.create(recursive: true);
      final out = File('${file.path}.skipped-${_stamp()}');
      await out.writeAsString(jsonEncode(skipped), flush: true);
      _warn(S.current.notebooksSkipped(
          skipped.length, out.path.split(Platform.pathSeparator).last));
    } catch (e) {
      _warn(S.current.notebooksSkippedNoDump(skipped.length, e));
    }
  }

  static Future<List<Notebook>?> loadNotebooks() async {
    final index = await _readJson(
      _indexFileName,
      (d) => d is Map && d['order'] is List,
    );
    if (index == null) {
      // 沒有索引：可能是舊版存檔 (需要遷移)、全新安裝，或索引損毀 (從資料夾救回)
      return _loadWithoutIndex();
    }

    final order = (index as Map)['order'] as List;
    final result = <Notebook>[];
    final skipped = <Object?>[];
    int missing = 0;
    for (final id in order) {
      if (id is! String) continue;
      final decoded = await _readJson(_nbFile(id), (d) => d is Map);
      if (decoded == null) {
        missing++;
        continue;
      }
      try {
        result.add(Notebook.fromJson(Map<String, dynamic>.from(decoded as Map)));
      } catch (e) {
        debugPrint('[Storage] 略過損壞的筆記本 $id：$e');
        skipped.add(decoded);
      }
    }
    if (skipped.isNotEmpty) await _dumpSkipped('$_notebookDir/skipped', skipped);
    if (missing > 0) {
      _warn(S.current.notebooksSkippedNoDump(missing, 'missing file'));
    }
    return result;
  }

  static Future<List<Notebook>?> _loadWithoutIndex() async {
    // 1) 舊版單一大檔 → 遷移成新格式
    final legacy = await _loadLegacyNotebooks();
    if (legacy != null) {
      await _migrateLegacy(legacy);
      return legacy;
    }
    // 2) 索引遺失但筆記本檔案還在 → 全部救回來 (依修改時間新到舊)
    final recovered = await _recoverFromDirectory();
    if (recovered.isNotEmpty) {
      _warn(S.current.restoredFromBackup);
      return recovered;
    }
    return null; // 全新安裝
  }

  /// 舊版格式讀取 (沿用原本的損毀偵測 / 備份還原 / 單本略過邏輯)
  static Future<List<Notebook>?> _loadLegacyNotebooks() async {
    final decoded = await _readJson(_fileName, (d) => d is List);
    if (decoded == null) return null;

    final result = <Notebook>[];
    final skipped = <Object?>[];
    for (final j in decoded as List) {
      try {
        result.add(Notebook.fromJson(j as Map<String, dynamic>));
      } catch (e) {
        debugPrint('[Storage] 略過損壞的筆記本：$e');
        skipped.add(j);
      }
    }
    if (skipped.isNotEmpty) await _dumpSkipped(_fileName, skipped);
    return result;
  }

  /// 把舊版資料拆成一本一檔。索引最後才寫；中途失敗下次啟動會重新遷移 (舊檔還在)。
  /// 成功後舊檔改名保留 (cft_notebooks.json.v1)，不刪除。
  static Future<void> _migrateLegacy(List<Notebook> notebooks) async {
    try {
      final failed = await saveNotebooksIncremental(
        all: notebooks,
        changed: notebooks,
      );
      if (failed.isNotEmpty) return; // 有編碼失敗的 → 不動舊檔，下次再試
      final old = await _getLocalFile(_fileName);
      if (await old.exists()) {
        await old.rename('${old.path}.v1');
      }
      // 舊版 .bak 也一併改名，否則日後索引損毀時會被誤當成「備份」讀回過期資料
      final oldBak = File('${old.path}.bak');
      if (await oldBak.exists()) {
        await oldBak.rename('${old.path}.v1.bak');
      }
    } catch (e) {
      debugPrint('[Storage] 遷移舊版存檔失敗 (舊檔保留，下次啟動重試)：$e');
    }
  }

  static Future<List<Notebook>> _recoverFromDirectory() async {
    final base = await _getLocalFile(_notebookDir);
    final dir = Directory(base.path);
    if (!await dir.exists()) return [];
    final found = <Notebook>[];
    await for (final e in dir.list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      try {
        final d = jsonDecode(await e.readAsString());
        if (d is Map) {
          found.add(Notebook.fromJson(Map<String, dynamic>.from(d)));
        }
      } catch (err) {
        debugPrint('[Storage] 救援時略過 ${e.path}：$err');
      }
    }
    found.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return found;
  }

  // ------------------------------------------------------------
  // 標籤階段 (Session)
  // ------------------------------------------------------------
  static Future<void> saveSession({
    required List<String> openTabIds,
    required int activeTabIndex,
  }) async {
    await _write(
      _sessionFileName,
      jsonEncode({'openTabIds': openTabIds, 'activeTabIndex': activeTabIndex}),
    );
  }

  static Future<Map<String, dynamic>?> loadSession() async {
    final decoded = await _readJson(_sessionFileName, (d) => d is Map);
    if (decoded == null) return null;
    return Map<String, dynamic>.from(decoded as Map);
  }

  // ------------------------------------------------------------
  // 畫布偏好 (畫筆、顏色、頁面顯示方式)
  // ------------------------------------------------------------
  static Future<void> saveCanvasPrefs(Map<String, dynamic> prefs) async {
    final String json;
    try {
      json = jsonEncode(prefs);
    } catch (e) {
      _warn(S.current.canvasPrefsEncodeFailed(e));
      return;
    }
    await _write(_canvasPrefsFileName, json);
  }

  static Future<Map<String, dynamic>?> loadCanvasPrefs() async {
    final decoded = await _readJson(_canvasPrefsFileName, (d) => d is Map);
    if (decoded == null) return null;
    return Map<String, dynamic>.from(decoded as Map);
  }

  // ------------------------------------------------------------
  // 全域設定 (主題、語言…)
  // ------------------------------------------------------------
  static Future<void> saveAppSettings(Map<String, dynamic> settings) async {
    final String json;
    try {
      json = jsonEncode(settings);
    } catch (e) {
      _warn(S.current.appSettingsEncodeFailed(e));
      return;
    }
    await _write(_appSettingsFileName, json);
  }

  static Future<Map<String, dynamic>?> loadAppSettings() async {
    final decoded = await _readJson(_appSettingsFileName, (d) => d is Map);
    if (decoded == null) return null;
    return Map<String, dynamic>.from(decoded as Map);
  }
}
