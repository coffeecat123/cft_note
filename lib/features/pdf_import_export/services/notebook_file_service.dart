// lib/features/pdf_import_export/services/notebook_file_service.dart
//
// 獨立的筆記備份檔 (.cftnote)：整本筆記 (筆跡 / 背景 / 圖片 / 原始 PDF) 打包成單一檔案，
// 可分享、備份，再匯入還原成完全可編輯的筆記本。內容格式見 notebook_bundle.dart。
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../core/i18n/app_strings.dart';
import '../../shelf/domain/models/notebook.dart';
import 'notebook_bundle.dart';

class NotebookFileService {
  static const String extension = 'cftnote';

  /// 匯出成 .cftnote；使用者取消回傳 false
  static Future<bool> exportNotebook(Notebook notebook) async {
    final bundle = await NotebookBundle.fromNotebook(notebook);
    final bytes = bundle.encode();

    final Uri? saveUri = await FilePicker.saveFile(
      dialogTitle: S.current.exportNoteDialogTitle,
      fileName: '${notebook.title}.$extension',
      bytes: Uint8List.fromList(bytes),
    );
    if (saveUri == null) return false;

    // 桌面平台 saveFile 不一定會自己寫入，沿用 PDF 匯出的防護寫法
    try {
      final file = File(saveUri.toFilePath());
      if (!await file.exists() || await file.length() == 0) {
        await file.writeAsBytes(bytes);
      }
    } catch (_) {}
    return true;
  }

  /// 挑選 .cftnote 並還原成新筆記本 (尚未加進書架)；取消回傳 null，檔案無效丟出 FormatException。
  /// 用 FileType.any 再自己驗證內容：自訂副檔名在 iOS 上常常被選擇器反灰而選不到。
  static Future<Notebook?> pickAndRestore({String? folderId}) async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty || files.first.path == null) return null;

    final bundle = NotebookBundle.decode(
      await File(files.first.path!).readAsBytes(),
    );
    if (bundle == null) throw const FormatException('not a .cftnote file');
    return bundle.restore(folderId: folderId);
  }
}
