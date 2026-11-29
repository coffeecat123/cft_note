// lib/features/shelf/presentation/widgets/notebook_thumbnail.dart
//
// 筆記本的「第一頁預覽圖」：書架方格卡片與精簡清單共用。
// - 空白頁：紙張顏色 + 格線 + 筆劃
// - PDF 頁：優先用頁面已有的底圖；沒有就按需渲染一張小圖 (本元件自己持有、自己釋放)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../document/data/page_image_store.dart';
import '../../../document/domain/note_page.dart';
import '../../../document/domain/page_image.dart';
import '../../../document/domain/page_background.dart';
import '../../../pdf_import_export/services/pdf_service.dart';
import '../../domain/models/notebook.dart';

class NotebookThumbnail extends StatefulWidget {
  final Notebook notebook;

  /// 縮圖的邏輯寬度 (用來決定 PDF 渲染解析度)。
  final double logicalWidth;

  const NotebookThumbnail({
    super.key,
    required this.notebook,
    required this.logicalWidth,
  });

  /// 第一頁的寬高比 (沒有頁面時用 A4)
  static double aspectOf(Notebook nb) {
    if (nb.pages.isEmpty) return 595.0 / 842.0;
    final p = nb.pages.first;
    if (p.height <= 0) return 595.0 / 842.0;
    return p.width / p.height;
  }

  @override
  State<NotebookThumbnail> createState() => _NotebookThumbnailState();
}

class _NotebookThumbnailState extends State<NotebookThumbnail> {
  ui.Image? _rendered; // 自己渲染的 PDF 縮圖 (需自行釋放)
  String? _renderedKey;
  String? _renderedPageKey; // _rendered 屬於哪一頁 (pdf 檔#頁碼)；換頁 / 換筆記本後不可沿用
  String? _loadingKey;

  // 第一頁上的圖片 (例如「圖片當背景」的頁面)：自己解碼縮小版，不借用編輯頁的 ui.Image
  // (那些會被編輯頁釋放，借來畫會變空白)。
  final Map<String, ui.Image> _imgs = {};
  final Set<String> _imgLoading = {};
  final Set<String> _imgFailed = {};
  String? _imgsPageId; // _imgs 屬於哪一頁

  static String? _pageKeyOf(NotePage? p) =>
      (p == null || p.pdfFilePath == null || p.pdfPageNumber == null)
          ? null
          : '${p.pdfFilePath}#${p.pdfPageNumber}';

  @override
  void didUpdateWidget(covariant NotebookThumbnail old) {
    super.didUpdateWidget(old);
    // 書架重排 / 新增副本時，State 可能被位置重用給另一本筆記本：
    // 舊的縮圖不屬於新的第一頁就立刻丟掉，避免顯示成別本的圖示
    if (_renderedPageKey != _pageKeyOf(_first)) {
      _rendered?.dispose();
      _rendered = null;
      _renderedKey = null;
      _renderedPageKey = null;
      _loadingKey = null;
    }
    // 第一頁換了 (書架重排 / State 被重用) → 舊的圖片縮圖不能沿用
    if (_imgsPageId != _first?.id) _clearImages();
  }

  void _clearImages() {
    for (final im in _imgs.values) {
      im.dispose();
    }
    _imgs.clear();
    _imgLoading.clear();
    _imgFailed.clear();
    _imgsPageId = null;
  }

  NotePage? get _first =>
      widget.notebook.pages.isEmpty ? null : widget.notebook.pages.first;

  @override
  void dispose() {
    _rendered?.dispose();
    _rendered = null;
    _clearImages();
    super.dispose();
  }

  /// 第一頁有圖片但還沒有縮小版 → 背景載入
  void _ensureImages(NotePage page) {
    if (_imgsPageId != page.id) {
      _clearImages();
      _imgsPageId = page.id;
    }
    for (final pi in page.images) {
      if (_imgs.containsKey(pi.fileName) ||
          _imgFailed.contains(pi.fileName) ||
          !_imgLoading.add(pi.fileName)) {
        continue;
      }
      _loadImageThumb(page.id, pi);
    }
  }

  Future<void> _loadImageThumb(String pageId, PageImage pi) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? desc;
    ui.Codec? codec;
    ui.Image? result;
    try {
      final File file = await PageImageStore.fileFor(pi);
      if (!await file.exists()) {
        _imgFailed.add(pi.fileName);
        return;
      }
      buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      desc = await ui.ImageDescriptor.encoded(buffer);
      final dpr = mounted ? MediaQuery.of(context).devicePixelRatio : 2.0;
      // 圖片可能佔滿整頁，解碼寬度以縮圖寬度為準 (留一點餘裕)
      final tw = (widget.logicalWidth * dpr * 1.5).round().clamp(64, 1024);
      codec = await desc.instantiateCodec(
        targetWidth: desc.width > tw ? tw : null,
      );
      result = (await codec.getNextFrame()).image;
    } catch (_) {
      _imgFailed.add(pi.fileName);
    } finally {
      codec?.dispose();
      desc?.dispose();
      buffer?.dispose();
      _imgLoading.remove(pi.fileName);
    }
    if (result == null) return;
    // 等待期間 State 已銷毀 / 第一頁已換成別頁 → 這張圖沒人要了
    if (!mounted || _imgsPageId != pageId || _first?.id != pageId) {
      result.dispose();
      return;
    }
    setState(() => _imgs[pi.fileName] = result!);
  }

  Future<void> _ensureRendered() async {
    final page = _first;
    if (page == null ||
        page.cachedBackgroundImage != null ||
        page.pdfFilePath == null ||
        page.pdfPageNumber == null) {
      return;
    }
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final pageKey = _pageKeyOf(page)!;
    final key = '$pageKey'
        '@${widget.logicalWidth.round()}x${dpr.toStringAsFixed(1)}';
    if (_renderedKey == key || _loadingKey == key) return;
    _loadingKey = key;

    final scale = (widget.logicalWidth * dpr / page.width).clamp(0.05, 2.0);
    final img = await PdfService.renderPageImage(
      page.pdfFilePath!,
      page.pdfPageNumber!,
      scale,
    );
    if (_loadingKey == key) _loadingKey = null;
    if (img == null) return;
    if (!mounted) {
      img.dispose();
      return;
    }
    // 等待渲染期間第一頁已換成別的 → 這張圖沒人要了
    if (_pageKeyOf(_first) != pageKey) {
      img.dispose();
      return;
    }
    final old = _rendered;
    setState(() {
      _rendered = img;
      _renderedKey = key;
      _renderedPageKey = pageKey;
    });
    old?.dispose();
  }

  /// 圖片載入狀態簽章 (變了縮圖才重畫)
  int _imageSig(NotePage page) {
    int loaded = 0;
    for (final pi in page.images) {
      if (_imgs.containsKey(pi.fileName)) loaded++;
    }
    return page.images.length * 1000 + loaded;
  }

  @override
  Widget build(BuildContext context) {
    final page = _first;
    if (page == null) {
      return const ColoredBox(color: Colors.white);
    }
    _ensureRendered();
    _ensureImages(page);
    // 只有「屬於這一頁」的自繪縮圖才能用；空白頁絕不使用
    final own = _renderedPageKey == _pageKeyOf(page) ? _rendered : null;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _FirstPagePainter(
          page: page,
          bg: page.cachedBackgroundImage ?? own,
          strokeCount: page.strokes.length,
          stamp: widget.notebook.updatedAt,
          imageOf: (pi) => _imgs[pi.fileName],
          imageSig: _imageSig(page),
          imageFailed: (pi) => _imgFailed.contains(pi.fileName),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// 第一頁縮圖：紙張 + 底圖 (或空白頁格線) + 筆劃，整體等比縮小
class _FirstPagePainter extends CustomPainter {
  final NotePage page;
  final ui.Image? bg;
  final int strokeCount;
  final DateTime stamp;
  final ui.Image? Function(PageImage) imageOf;
  final bool Function(PageImage) imageFailed;
  final int imageSig;

  /// 建立時的背景快照 (page 是同一個物件，單靠 page 比較偵測不到背景改變)
  final PageBackground background;

  _FirstPagePainter({
    required this.page,
    required this.bg,
    required this.strokeCount,
    required this.stamp,
    required this.imageOf,
    required this.imageFailed,
    required this.imageSig,
  }) : background = page.background;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pageRect = Rect.fromLTWH(0, 0, page.width, page.height);

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / page.width, size.height / page.height);

    final bool isBlank = page.isBlank;
    canvas.drawRect(
      pageRect,
      Paint()..color = isBlank ? background.color : Colors.white,
    );

    final image = bg;
    if (image != null) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        pageRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else if (isBlank) {
      PageBackgroundPainter.paintGrid(
        canvas,
        Size(page.width, page.height),
        background,
        strokeWidth: 2.0, // 縮圖縮很小，線條加粗才看得到
      );
    }

    canvas.clipRect(pageRect);

    // 使用者放上去的圖片 (在底圖之上、筆劃之下，與畫布相同的疊放順序)
    final photoPaint = Paint()..filterQuality = FilterQuality.medium;
    for (final pi in page.images) {
      final bmp = imageOf(pi);
      canvas.save();
      if (pi.rotation != 0) {
        final c = pi.rect.center;
        canvas.translate(c.dx, c.dy);
        canvas.rotate(pi.rotation);
        canvas.translate(-c.dx, -c.dy);
      }
      if (bmp == null) {
        canvas.drawRect(
          pi.rect,
          Paint()..color = Colors.grey.withAlpha(imageFailed(pi) ? 90 : 50),
        );
      } else {
        canvas.drawImageRect(
          bmp,
          Rect.fromLTWH(0, 0, bmp.width.toDouble(), bmp.height.toDouble()),
          pi.rect,
          photoPaint,
        );
      }
      canvas.restore();
    }

    for (final stroke in page.strokes) {
      canvas.drawPath(stroke.outlinePath, stroke.fillPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FirstPagePainter old) =>
      old.page != page ||
      old.bg != bg ||
      old.strokeCount != strokeCount ||
      old.imageSig != imageSig ||
      old.stamp != stamp ||
      old.background != background;
}
