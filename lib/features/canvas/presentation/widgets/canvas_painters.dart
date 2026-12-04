// lib/features/canvas/presentation/widgets/canvas_painters.dart
import 'dart:math';
import 'package:cft_note/features/canvas/domain/models/tools.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/algorithms/rot_frame.dart';
import '../../../document/domain/page_background.dart';
import '../../domain/models/stroke.dart';
import '../../domain/models/stroke_geometry.dart';
import '../controllers/canvas_controller.dart';

class HistoryLayerPainter extends CustomPainter {
  // 紙張陰影：由外到內共 5 層 (頁面座標單位)，疊起來近似原本 sigma=16 的模糊陰影
  static const List<double> _shadowInflate = [32, 22, 14, 8, 3];
  static const List<int> _shadowAlpha = [4, 5, 6, 6, 6];
  static final List<Paint> _shadowPaints = [
    for (final a in _shadowAlpha) Paint()..color = Color.fromARGB(a, 0, 0, 0),
  ];

  // 暗色紙的光暈：紙張顏色和畫布底色太接近時，黑色陰影看不出來，
  // 改在紙張外圍疊幾層漸淡的半透明白色實色矩形 (由外到內，和陰影一樣純填色、成本很低)
  static const List<double> _glowInflate = [24, 16, 10, 5, 2];
  static const List<int> _glowAlpha = [6, 8, 10, 12, 14];
  static final List<Paint> _glowPaints = [
    for (final a in _glowAlpha) Paint()..color = Color.fromARGB(a, 255, 255, 255),
  ];

  final CanvasController controller;

  /// 畫布四周的底色：紙張顏色和它太接近時，要在頁面外圍畫淡色光暈，否則看不出頁面範圍
  final Color workspaceColor;

  // 監聽控制器本身 + 縮放/平移訊號 (雙指縮放時整頁不重建，只重繪畫布)
  HistoryLayerPainter(this.controller, {required this.workspaceColor})
    : super(repaint: Listenable.merge([controller, controller.viewSignal]));

  @override
  void paint(Canvas canvas, Size size) {
    // ★ 先裁在畫布範圍內：否則超出畫布左 / 上緣的紙張與高清圖塊 margin 也會被畫出來，
    // 平常在螢幕外看不到，返回書架 (編輯頁整頁滑出) 時就會露出來變成殘留
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.save();
    canvas.transform(controller.transformation.storage);

    // 單頁模式只畫目前頁；連續模式畫所有與畫面重疊的頁面
    final Rect view = MatrixUtils.inverseTransformRect(
      controller.transformation,
      Offset.zero & size,
    );
    final indices = controller.visiblePageIndices(view);
    final continuous = controller.isContinuous;

    // ★ 光暈要在「所有頁面的紙」之前先畫完：
    // 以前每頁是「自己的光暈 → 自己的紙」，下一頁的光暈會壓在上一頁的紙上，
    // 兩頁間隙裡的光暈也會互相疊加變亮。分成兩輪後，紙一律蓋在所有光暈上面。
    for (final i in indices) {
      final origin = controller.pageOrigin(i);
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      _paintGlow(canvas, i, continuous);
      canvas.restore();
    }

    for (final i in indices) {
      final origin = controller.pageOrigin(i);
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      _paintPage(canvas, i, continuous, view.shift(-origin));
      canvas.restore();
    }

    canvas.restore();
    canvas.restore(); // 畫布範圍裁切

    if (continuous) controller.trimPictureCache(indices.toSet());
  }

  /// 暗色紙的白色光暈 (紙張和畫布底色亮度差 < 0.1 時才畫)。
  /// 只畫光暈，不畫紙；由 [paint] 在所有頁面的紙之前統一呼叫。
  void _paintGlow(Canvas canvas, int index, bool continuous) {
    final page = controller.pages[index];
    if (page.pdfFilePath != null) return; // PDF 頁面是純白紙，不需要
    final background = page.background;
    final double diff =
        (background.color.computeLuminance() -
                workspaceColor.computeLuminance())
            .abs();
    if (diff >= 0.1) return;

    // 連續模式：光暈最大外擴不得超過頁距的一半，
    // 相鄰兩頁的光暈才不會在間隙裡重疊而加深。單頁模式沒有鄰頁，維持原大小。
    final double scale = continuous
        ? min(1.0, (CanvasController.pageGap / 2) / _glowInflate.first)
        : 1.0;

    final Rect pageRect = Rect.fromLTWH(0, 0, page.width, page.height);
    for (int k = 0; k < _glowInflate.length; k++) {
      canvas.drawRect(pageRect.inflate(_glowInflate[k] * scale), _glowPaints[k]);
    }
  }

  void _paintPage(Canvas canvas, int index, bool continuous, Rect viewInPage) {
    final page = controller.pages[index];
    final double pageWidth = page.width;
    final double pageHeight = page.height;
    final Rect pageRect = Rect.fromLTWH(0, 0, pageWidth, pageHeight);

    // 1. 底層陰影 (連續模式頁面很多，且有間隔襯底，不畫模糊陰影以保持順暢)
    // 放大後紙張邊緣多半在畫面外，且模糊半徑會跟著放大 → 高倍率時略過，避免超大離屏緩衝
    // 以前用 MaskFilter.blur：每一幀都要整頁離屏模糊，平移 / 縮放時很吃 GPU。
    // 現在改成幾層漸淡的實色矩形疊出一樣的柔邊 (純填色，幾乎沒有成本)。
    if (!continuous && controller.zoomPercentage < 250) {
      final shadowRect = pageRect.shift(const Offset(0, 6));
      for (int k = 0; k < _shadowInflate.length; k++) {
        canvas.drawRect(shadowRect.inflate(_shadowInflate[k]), _shadowPaints[k]);
      }
    }

    // 2. 實心底紙：空白頁用自己的紙張顏色；PDF 頁面維持純白 (底圖會蓋在上面)
    final bool isBlank = page.pdfFilePath == null;
    final PageBackground background = page.background;

    canvas.drawRect(
      pageRect,
      Paint()..color = isBlank ? background.color : Colors.white,
    );

    // 3. 繪製高解析度 PDF
    final bgImage = page.cachedBackgroundImage;
    if (bgImage != null) {
      // ★ 改用 FilterQuality.medium，消除文字邊緣的糊化效果，邊緣字體極為銳利
      final imagePaint = Paint()..filterQuality = FilterQuality.medium;

      canvas.drawImageRect(
        bgImage,
        Rect.fromLTWH(0, 0, bgImage.width.toDouble(), bgImage.height.toDouble()),
        pageRect,
        imagePaint,
      );
    } else if (isBlank) {
      // 空白頁格線：橫線 / 直線 / 方格 (PDF 頁面底圖載入中時保持純白，不閃線)
      PageBackgroundPainter.paintGrid(
        canvas,
        Size(pageWidth, pageHeight),
        background,
      );
    }

    // 3.5 ★ 分塊高清圖塊：只覆蓋可視區域，疊在低解析度底圖之上
    final detail = page.detailImage;
    final detailRect = page.detailRect;
    if (detail != null && detailRect != null) {
      canvas.drawImageRect(
        detail,
        Rect.fromLTWH(0, 0, detail.width.toDouble(), detail.height.toDouble()),
        detailRect,
        Paint()..filterQuality = FilterQuality.low, // 圖塊與螢幕約 1:1，不需 mipmap
      );
    }

    // 3.8 使用者放上去的圖片 (在底圖之上、筆劃之下；超出紙張的部分裁掉)
    if (page.images.isNotEmpty) {
      canvas.save();
      canvas.clipRect(pageRect);
      final photoPaint = Paint()..filterQuality = FilterQuality.medium;
      for (final img in page.images) {
        final bmp = img.image;
        if (bmp == null) {
          controller.requestImage(img); // 尚未解碼 → 背景載入 (載入中 / 檔案遺失先畫灰底)
          canvas.save();
          _rotateAboutCenter(canvas, img.rect, img.rotation);
          canvas.drawRect(
            img.rect,
            Paint()..color = Colors.grey.withAlpha(img.missing ? 90 : 40),
          );
          if (img.missing) {
            final x = Paint()
              ..color = Colors.grey
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke;
            canvas.drawLine(img.rect.topLeft, img.rect.bottomRight, x);
            canvas.drawLine(img.rect.topRight, img.rect.bottomLeft, x);
          }
          canvas.restore();
          continue;
        }
        canvas.save();
        _rotateAboutCenter(canvas, img.rect, img.rotation);
        canvas.drawImageRect(
          bmp,
          Rect.fromLTWH(0, 0, bmp.width.toDouble(), bmp.height.toDouble()),
          img.rect,
          photoPaint,
        );
        canvas.restore();
      }
      canvas.restore();
    }

    // 4. ★ 核心硬體裁切：筆劃超出紙張部分由 GPU 自然切除，不顯現在工作桌上
    canvas.save();
    canvas.clipRect(pageRect);

    // 5. 繪製歷史手寫筆畫
    // 縮放 / 平移中：筆劃多的頁面改畫點陣快取 (成本與筆劃數量無關)；
    // 停手後 rasterFor 回傳 null，自動切回向量，靜止時依然銳利。
    final raster = controller.rasterFor(index, viewInPage.intersect(pageRect));
    if (raster != null) {
      final im = raster.image;
      canvas.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        raster.rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      final picture = controller.pictureFor(index);
      if (picture != null) {
        canvas.drawPicture(picture);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class ActiveLayerPainter extends CustomPainter {
  final CanvasController controller;
  // ★ 關鍵：只監聽 activeRepaintNotifier，下筆時完全不驚動底下的 PDF！
  // 同時監聽 viewSignal：縮放時套索框、橡皮擦圈才會跟著畫布移動
  ActiveLayerPainter(this.controller)
    : super(
        repaint: Listenable.merge([
          controller.activeRepaintNotifier,
          controller.viewSignal,
        ]),
      );

  @override
  void paint(Canvas canvas, Size size) {
    // ★ 先裁在畫布範圍內：否則超出畫布左 / 上緣的紙張與高清圖塊 margin 也會被畫出來，
    // 平常在螢幕外看不到，返回書架 (編輯頁整頁滑出) 時就會露出來變成殘留
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.save();
    canvas.transform(controller.transformation.storage);
    // 連續模式：筆劃、套索、橡皮擦都是「目前編輯頁」的座標，移到該頁的位置再畫
    final Offset pageOrigin = controller.currentPageOrigin;
    canvas.translate(pageOrigin.dx, pageOrigin.dy);

    final Rect pageRect = Rect.fromLTWH(0, 0, controller.currentPage.width, controller.currentPage.height);

    // ★ 裁切筆劃在紙張內 (圖片選取框不裁切：握把可能在紙張邊緣外)
    canvas.save();
    canvas.clipRect(pageRect);

    // 正在書寫的筆劃
    if (controller.currentPoints.isNotEmpty) {
      final strokePath = StrokeGeometry.pathFor(
        controller.currentPoints,
        controller.brush,
      );

      // 螢光筆：半透明疊色 (與完成後的筆劃同一份 Paint 規則)
      final paint = Stroke.paintFor(controller.strokeColor, controller.brush);

      // 與完成後的筆劃共用同一個產生器，放開筆時外觀不會跳
      canvas.drawPath(strokePath, paint);
    }

    // 正在畫的套索
    if (controller.currentLassoDrawing.isNotEmpty) {
      final paint = Paint()
        ..color = Colors.blueAccent.withAlpha(150)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final path = Path()..moveTo(controller.currentLassoDrawing.first.dx, controller.currentLassoDrawing.first.dy);
      for (int i = 1; i < controller.currentLassoDrawing.length; i++) {
        path.lineTo(controller.currentLassoDrawing[i].dx, controller.currentLassoDrawing[i].dy);
      }
      canvas.drawPath(path, paint);
    }

    // 已閉合的套索 (調整大小模式下改畫外框 + 握把)
    if (controller.selectedLassoPolygon.isNotEmpty &&
        !controller.selectionTransformMode) {
      final dashedPaint = Paint()
        ..color = Colors.blueAccent
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(controller.selectedLassoPolygon.first.dx, controller.selectedLassoPolygon.first.dy);
      for (int i = 1; i < controller.selectedLassoPolygon.length; i++) {
        path.lineTo(controller.selectedLassoPolygon[i].dx, controller.selectedLassoPolygon[i].dy);
      }
      path.close();
      _drawDashedPath(canvas, path, dashedPaint, dashWidth: 6.0, dashSpace: 4.0);
    }
    if (controller.currentTool == DrawingTool.eraser &&
        controller.eraserPosition != null) {
      final cp = controller.currentPage;
      _paintEraserRing(
        canvas,
        controller.eraserPosition!,
        controller.currentEraseRadius,
        cp.isBlank && cp.background.color.computeLuminance() < 0.5,
      );
    }
    canvas.restore(); // 結束紙張裁切

    // 懸停預覽 (橡皮擦圈 / 螢光筆筆頭)：畫在懸停所在的那一頁，不一定是目前編輯頁
    final hoverAt = controller.hoverScene;
    if (hoverAt != null &&
        controller.eraserPosition == null &&
        controller.hoverPageIndex < controller.pages.length &&
        (controller.currentTool == DrawingTool.eraser ||
            controller.currentTool == DrawingTool.highlighter)) {
      final hp = controller.hoverPageIndex;
      final hPage = controller.pages[hp];
      final shift = controller.pageOrigin(hp) - controller.currentPageOrigin;
      final bool dark =
          hPage.isBlank && hPage.background.color.computeLuminance() < 0.5;
      canvas.save();
      canvas.translate(shift.dx, shift.dy);
      canvas.clipRect(Rect.fromLTWH(0, 0, hPage.width, hPage.height));
      if (controller.currentTool == DrawingTool.eraser) {
        _paintEraserRing(canvas, hoverAt, controller.currentEraseRadius, dark);
      } else {
        _paintHighlighterTip(canvas, hoverAt, dark);
      }
      canvas.restore();
    }

    // 圖片模式：選取框 + 握把
    final selected = controller.selectedImage;
    if (controller.currentTool == DrawingTool.image && selected != null) {
      _paintFrameHandles(canvas, selected.frame);
    }
    // 套索「調整大小」：和圖片編輯一樣的外框 + 握把
    if (controller.currentTool == DrawingTool.lasso &&
        controller.selectionTransformMode) {
      _paintFrameHandles(canvas, controller.selectionFrame);
    }
    canvas.restore();
    canvas.restore(); // 畫布範圍裁切
  }


  /// 橡皮擦圈：填色 + 反色外暈 + 深色 / 白色主邊框，任何底色都看得到
  void _paintEraserRing(
    Canvas canvas,
    Offset center,
    double radius,
    bool onDarkPaper,
  ) {
    final double px = 1.0 / (controller.zoomPercentage / 100); // 1 個螢幕像素

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = (onDarkPaper ? Colors.white : Colors.black).withAlpha(40)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = (onDarkPaper ? Colors.black : Colors.white).withAlpha(200)
        ..strokeWidth = 2.0 * px
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = onDarkPaper
            ? Colors.white.withAlpha(235)
            : const Color(0xE6202124)
        ..strokeWidth = 1.0 * px
        ..style = PaintingStyle.stroke,
    );
  }

  /// 螢光筆懸停筆頭：用和筆劃相同的顏色 / 透明度畫一顆實際粗細的圓，
  /// 外圈細邊框確保白紙上也看得到。太小時至少保留約 4 個螢幕像素的半徑。
  void _paintHighlighterTip(Canvas canvas, Offset center, bool onDarkPaper) {
    final double px = 1.0 / (controller.zoomPercentage / 100);
    final brush = controller.brush;
    final double radius = max(brush.size / 2, 4.0 * px);

    canvas.drawCircle(
      center,
      radius,
      Stroke.paintFor(controller.strokeColor, brush),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = onDarkPaper
            ? Colors.white.withAlpha(200)
            : const Color(0x99202124)
        ..strokeWidth = 1.5 * px
        ..style = PaintingStyle.stroke,
    );
  }

  /// 旋轉外框；右下角 = 縮放握把 (以中心為基準)，上方圓形 = 旋轉握把，右上角 = 刪除握把
  /// (大小以螢幕像素為準)
  void _paintFrameHandles(Canvas canvas, RotFrame frame) {
    final z = controller.zoomPercentage / 100;
    final r = CanvasController.imageHandleDrawScreen / z;
    final hair = 1.0 / z;
    final corners = frame.corners;

    canvas.drawPath(
      Path()..addPolygon(corners, true),
      Paint()
        ..color = Colors.blueAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 / z,
    );

    // 旋轉握把：從上邊中點拉一條線上去
    final topMid = frame.toScene(Offset(frame.rect.center.dx, frame.rect.top));
    final rot = frame.rotateHandle(CanvasController.imageRotateHandleScreen / z);
    canvas.drawLine(
      topMid,
      rot,
      Paint()
        ..color = Colors.blueAccent
        ..strokeWidth = 1.5 / z
        ..style = PaintingStyle.stroke,
    );

    void handle(Offset c, Color color) {
      canvas.drawCircle(c, r + 1.5 * hair, Paint()..color = Colors.white);
      canvas.drawCircle(c, r, Paint()..color = color);
    }

    final icon = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.0 * hair
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final k = r * 0.42;

    // 刪除 (右上角)：紅底白叉
    final d = corners[1];
    handle(d, Colors.redAccent);
    canvas.save();
    canvas.translate(d.dx, d.dy);
    canvas.rotate(frame.rotation);
    canvas.drawLine(Offset(-k, -k), Offset(k, k), icon);
    canvas.drawLine(Offset(-k, k), Offset(k, -k), icon);
    canvas.restore();

    // 縮放 (右下角)：藍底白色斜向雙箭頭 (跟著外框轉)
    final s = corners[2];
    handle(s, Colors.blueAccent);
    canvas.save();
    canvas.translate(s.dx, s.dy);
    canvas.rotate(frame.rotation);
    final a = Offset(-k, -k), b = Offset(k, k), h = k * 0.9;
    canvas.drawLine(a, b, icon);
    canvas.drawLine(a, a + Offset(h, 0), icon);
    canvas.drawLine(a, a + Offset(0, h), icon);
    canvas.drawLine(b, b + Offset(-h, 0), icon);
    canvas.drawLine(b, b + Offset(0, -h), icon);
    canvas.restore();

    // 旋轉 (上方)：橘底白色圓弧箭頭
    handle(rot, Colors.orangeAccent);
    final arcR = r * 0.5;
    canvas.drawArc(
      Rect.fromCircle(center: rot, radius: arcR),
      -pi * 0.15,
      pi * 1.5,
      false,
      icon,
    );
    final tip = rot + Offset(cos(-pi * 0.15), sin(-pi * 0.15)) * arcR;
    canvas.drawLine(tip, tip + Offset(-k * 0.2, -k * 0.95), icon);
    canvas.drawLine(tip, tip + Offset(k * 0.95, k * 0.1), icon);
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint,
      {required double dashWidth, required double dashSpace}) {
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final double length = min(dashWidth, metric.length - distance);
        final Path extract = metric.extractPath(distance, distance + length);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// 以 [rect] 中心為原點旋轉畫布 (圖片旋轉用)
void _rotateAboutCenter(Canvas canvas, Rect rect, double rotation) {
  if (rotation == 0) return;
  final c = rect.center;
  canvas.translate(c.dx, c.dy);
  canvas.rotate(rotation);
  canvas.translate(-c.dx, -c.dy);
}