// lib/features/document/domain/note_page.dart
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:cft_note/features/canvas/domain/models/stroke.dart';
import 'package:cft_note/features/canvas/domain/commands/canvas_command.dart';
import 'package:cft_note/features/document/domain/page_image.dart';
import 'package:cft_note/features/document/domain/page_background.dart';

class NotePage {
  final String id;
  List<Stroke> strokes;

  /// 頁面上的圖片 (畫在底圖之上、筆劃之下)。list 物件本身不會被換掉，
  /// Undo 命令直接持有它。
  final List<PageImage> images;
  List<CanvasCommand> undoStack;
  List<CanvasCommand> redoStack;

  Uint8List? pdfImageBytes;
  ui.Image? cachedBackgroundImage;

  String? pdfFilePath;
  int? pdfPageNumber;
  double renderedScale;

  // ★ 分塊渲染：只覆蓋可視區域的高解析度圖塊 (座標為頁面座標)
  ui.Image? detailImage;
  ui.Rect? detailRect;
  double detailScale = 0; // 圖塊每個頁面單位對應的像素數

  double width;
  double height;

  /// 空白頁的背景 (紙張顏色 + 格線)。PDF 頁面不使用這個欄位。
  PageBackground background;

  /// 書籤：標記重要頁面，頁面列表可只顯示有書籤的頁
  bool bookmarked;

  NotePage({
    required this.id,
    List<Stroke>? strokes,
    List<PageImage>? images,
    List<CanvasCommand>? undoStack,
    List<CanvasCommand>? redoStack,
    this.pdfImageBytes,
    this.cachedBackgroundImage,
    this.pdfFilePath,
    this.pdfPageNumber,
    this.renderedScale = 4.0,
    this.width = 595.0,
    this.height = 842.0,
    this.background = PageBackground.standard,
    this.bookmarked = false,
  })  : strokes = strokes ?? [],
        images = images ?? [],
        undoStack = undoStack ?? [],
        redoStack = redoStack ?? [];

  /// 沒有綁定 PDF = 空白頁 (可套用背景設定)
  bool get isBlank => pdfFilePath == null;

  /// 深層複製：筆劃完全獨立。
  /// 不複製 undo/redo (命令物件指向原筆劃)，也不複製 ui.Image
  /// (影像需各自持有、各自 dispose，之後由 PDF 重新渲染)。
  ///
  /// [id] 給新頁面一個新的 id (貼上頁面時用)；[imageId] 不為 null 時，
  /// 每張圖片也會換新的 id (圖檔本身仍共用)。
  NotePage copy({String? id, String Function()? imageId}) => NotePage(
    id: id ?? this.id,
    strokes: strokes.map((s) => s.copy()).toList(),
    images: images.map((i) => i.copy(id: imageId?.call())).toList(),
    pdfFilePath: pdfFilePath,
    pdfPageNumber: pdfPageNumber,
    renderedScale: renderedScale,
    width: width,
    height: height,
    background: background,
    bookmarked: bookmarked,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'width': width,
    'height': height,
    'background': background.toJson(),
    'pdfFilePath': pdfFilePath,
    'pdfPageNumber': pdfPageNumber,
    'strokes': strokes.map((s) => s.toJson()).toList(),
    'images': images.map((i) => i.toJson()).toList(),
    if (bookmarked) 'bookmarked': true,
  };

  factory NotePage.fromJson(Map<String, dynamic> json) {
    return NotePage(
      id: json['id'] as String,
      width: (json['width'] as num?)?.toDouble() ?? 595.0,
      height: (json['height'] as num?)?.toDouble() ?? 842.0,
      background: PageBackground.fromJson(json['background']),
      pdfFilePath: json['pdfFilePath'] as String?,
      pdfPageNumber: json['pdfPageNumber'] as int?,
      bookmarked: json['bookmarked'] as bool? ?? false,
      strokes: (json['strokes'] as List? ?? [])
          .map((s) => Stroke.fromJson(s as Map<String, dynamic>))
          .toList(),
      images: [
        for (final j in (json['images'] as List? ?? []))
          PageImage.fromJson(Map<String, dynamic>.from(j as Map)),
      ],
    );
  }
}