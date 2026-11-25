// lib/features/pdf_import_export/services/notebook_bundle.dart
//
// 「可再編輯的 PDF」：
//  匯出的 PDF 外觀照舊 (任何閱讀器都能開、向量、可反白)，另外把整本筆記的
//  原始資料 (筆跡 JSON + 用到的原始 PDF + 圖片) 打包成一個附件嵌進 PDF。
//  本 App 匯入這種 PDF 時偵測到附件 → 還原成原本的筆記本，筆跡仍是可選取 / 可擦除 /
//  可修改的向量筆跡，而不是被壓扁的底圖。其他 App 開啟則只是普通 PDF。
//
// 附件格式 (.cftnote)：
//   8 bytes   magic "CFTNOTE1"
//   4 bytes   manifest (gzip) 長度，big-endian
//   N bytes   gzip(manifest JSON)：{version, notebook, files:[{kind,name,len}]}
//   其後依序  各檔案原始位元組 (PDF / PNG 本身已壓縮，不再重複壓縮)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../document/data/page_image_store.dart';
import '../../shelf/domain/models/notebook.dart';
import 'pdf_service.dart';

class NotebookBundle {
  static const String attachmentName = 'cft_notebook.cftnote';
  static const String mimeType = 'application/x-cftnote';
  static const int formatVersion = 1;
  static const String _magic = 'CFTNOTE1';

  /// 筆記本的 JSON (Notebook.toJson)
  final Map<String, dynamic> notebookJson;

  /// 筆記裡引用的原始 PDF：倉庫檔名 → 位元組
  final Map<String, Uint8List> pdfs;

  /// 筆記裡引用的圖片：圖檔檔名 → 位元組
  final Map<String, Uint8List> images;

  const NotebookBundle({
    required this.notebookJson,
    required this.pdfs,
    required this.images,
  });

  // ------------------------------------------------------------
  // 打包 (匯出)
  // ------------------------------------------------------------
  static Future<NotebookBundle> fromNotebook(Notebook nb) async {
    final pdfs = <String, Uint8List>{};
    final images = <String, Uint8List>{};
    for (final page in nb.pages) {
      final stored = page.pdfFilePath;
      if (stored != null && !pdfs.containsKey(stored)) {
        final f = File(await PdfService.resolvePath(stored));
        if (await f.exists()) pdfs[stored] = await f.readAsBytes();
      }
      for (final img in page.images) {
        if (images.containsKey(img.fileName)) continue;
        final f = await PageImageStore.fileFor(img);
        if (await f.exists()) images[img.fileName] = await f.readAsBytes();
      }
    }
    return NotebookBundle(
      notebookJson: nb.toJson(),
      pdfs: pdfs,
      images: images,
    );
  }

  Uint8List encode() {
    final entries = <({String kind, String name, Uint8List data})>[
      for (final e in pdfs.entries) (kind: 'pdf', name: e.key, data: e.value),
      for (final e in images.entries) (kind: 'img', name: e.key, data: e.value),
    ];
    final manifest = jsonEncode({
      'version': formatVersion,
      'notebook': notebookJson,
      'files': [
        for (final e in entries)
          {'kind': e.kind, 'name': e.name, 'len': e.data.length},
      ],
    });
    final gz = gzip.encode(utf8.encode(manifest));

    final out = BytesBuilder(copy: false);
    out.add(ascii.encode(_magic));
    final len = ByteData(4)..setUint32(0, gz.length, Endian.big);
    out.add(len.buffer.asUint8List());
    out.add(gz);
    for (final e in entries) {
      out.add(e.data);
    }
    return out.toBytes();
  }

  // ------------------------------------------------------------
  // 解包 (匯入)
  // ------------------------------------------------------------
  static NotebookBundle? decode(Uint8List bytes) {
    try {
      if (bytes.length < 12) return null;
      if (ascii.decode(bytes.sublist(0, 8)) != _magic) return null;
      final gzLen = ByteData.sublistView(bytes, 8, 12).getUint32(0, Endian.big);
      var pos = 12;
      if (pos + gzLen > bytes.length) return null;
      final manifest = jsonDecode(
        utf8.decode(gzip.decode(bytes.sublist(pos, pos + gzLen))),
      ) as Map<String, dynamic>;
      pos += gzLen;

      final pdfs = <String, Uint8List>{};
      final images = <String, Uint8List>{};
      for (final f in (manifest['files'] as List)) {
        final m = f as Map;
        final len = m['len'] as int;
        if (pos + len > bytes.length) return null;
        final data = Uint8List.sublistView(bytes, pos, pos + len);
        pos += len;
        (m['kind'] == 'pdf' ? pdfs : images)[m['name'] as String] = data;
      }
      return NotebookBundle(
        notebookJson: Map<String, dynamic>.from(manifest['notebook'] as Map),
        pdfs: pdfs,
        images: images,
      );
    } catch (e) {
      debugPrint('NotebookBundle.decode failed: $e');
      return null;
    }
  }

  /// 從 PDF 位元組裡找出內嵌的筆記資料；不是本 App 匯出的 PDF 回傳 null
  static NotebookBundle? tryExtract(Uint8List pdfBytes) {
    PdfDocument? doc;
    try {
      doc = PdfDocument(inputBytes: pdfBytes);
      final atts = doc.attachments;
      for (int i = 0; i < atts.count; i++) {
        final a = atts[i];
        if (a.fileName == attachmentName) {
          return decode(Uint8List.fromList(a.data));
        }
      }
    } catch (e) {
      debugPrint('NotebookBundle.tryExtract: $e');
    } finally {
      doc?.dispose();
    }
    return null;
  }

  // ------------------------------------------------------------
  // 還原成筆記本 (新 id；PDF / 圖片寫進 App 倉庫並重新對應檔名)
  // ------------------------------------------------------------
  Future<Notebook> restore({String? folderId}) async {
    final json = jsonDecode(jsonEncode(notebookJson)) as Map<String, dynamic>;

    // 原始 PDF：內容相同的會沿用倉庫內既有檔案
    final pdfMap = <String, String>{};
    for (final e in pdfs.entries) {
      pdfMap[e.key] = await PdfService.importManagedBytes(e.value);
    }
    // 圖片：一律換新檔名，避免跟既有圖檔撞名
    final imgMap = <String, String>{};
    for (final e in images.entries) {
      imgMap[e.key] = await PageImageStore.saveBytes(e.value);
    }

    for (final p in (json['pages'] as List? ?? [])) {
      final page = p as Map<String, dynamic>;
      final pdf = page['pdfFilePath'] as String?;
      if (pdf != null && pdfMap.containsKey(pdf)) {
        page['pdfFilePath'] = pdfMap[pdf];
      }
      for (final i in (page['images'] as List? ?? [])) {
        final img = i as Map<String, dynamic>;
        final f = img['file'] as String?;
        if (f != null && imgMap.containsKey(f)) img['file'] = imgMap[f];
      }
    }

    json['id'] = Notebook.generateId();
    json['folderId'] = folderId;
    json['updatedAt'] = DateTime.now().toIso8601String();
    return Notebook.fromJson(json);
  }
}
