// lib/features/canvas/presentation/toolbars/blank_page_size_dialog.dart
//
// 「空白頁大小」設定：預設尺寸 (A4 / A5 / B5 / A4 橫向) 或自訂 (mm)。
// 只影響之後新增的空白頁；頁面單位為 pt (1 pt = 1/72 inch)。
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/i18n/app_strings.dart';

class _Preset {
  final String name;
  final bool landscape;
  final double w, h; // pt
  final String mm;
  const _Preset(this.name, this.w, this.h, this.mm, {this.landscape = false});
}

class BlankPageSizeDialog extends StatefulWidget {
  final double width;
  final double height;

  const BlankPageSizeDialog({
    super.key,
    required this.width,
    required this.height,
  });

  static const double _ptPerMm = 72 / 25.4;

  static const List<_Preset> _presets = [
    _Preset('A4', 595, 842, '210 × 297 mm'),
    _Preset('A5', 420, 595, '148 × 210 mm'),
    _Preset('B5', 499, 709, '176 × 250 mm'),
    _Preset('A4', 842, 595, '297 × 210 mm', landscape: true),
  ];

  static _Preset? _match(double w, double h) {
    for (final p in _presets) {
      if ((p.w - w).abs() < 1 && (p.h - h).abs() < 1) return p;
    }
    return null;
  }

  /// 選單上顯示的簡短文字：預設尺寸顯示名稱，自訂顯示 mm
  static String labelFor(S s, double w, double h) {
    final p = _match(w, h);
    if (p != null) {
      return p.landscape ? '${p.name} ${s.pageSizeLandscape}' : p.name;
    }
    return '${(w / _ptPerMm).round()} × ${(h / _ptPerMm).round()} mm';
  }

  /// 回傳選好的大小 (pt)；取消回傳 null
  static Future<Size?> show(
    BuildContext context, {
    required double width,
    required double height,
  }) {
    return showDialog<Size>(
      context: context,
      builder: (_) => BlankPageSizeDialog(width: width, height: height),
    );
  }

  @override
  State<BlankPageSizeDialog> createState() => _BlankPageSizeDialogState();
}

class _BlankPageSizeDialogState extends State<BlankPageSizeDialog> {
  late int _sel; // -1 = 自訂
  late final TextEditingController _wCtl;
  late final TextEditingController _hCtl;

  @override
  void initState() {
    super.initState();
    final m = BlankPageSizeDialog._match(widget.width, widget.height);
    _sel = m == null ? -1 : BlankPageSizeDialog._presets.indexOf(m);
    _wCtl = TextEditingController(text: _mmText(widget.width));
    _hCtl = TextEditingController(text: _mmText(widget.height));
  }

  @override
  void dispose() {
    _wCtl.dispose();
    _hCtl.dispose();
    super.dispose();
  }

  String _mmText(double pt) =>
      (pt / BlankPageSizeDialog._ptPerMm).toStringAsFixed(0);

  Widget _option({
    required bool selected,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? Colors.blueAccent : Colors.grey,
            ),
            const SizedBox(width: 12),
            Text(title, style: const TextStyle(fontSize: 14)),
            if (subtitle != null) ...[
              const SizedBox(width: 10),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: context.cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _confirm() {
    if (_sel >= 0) {
      final p = BlankPageSizeDialog._presets[_sel];
      Navigator.pop(context, Size(p.w, p.h));
      return;
    }
    final wMm = double.tryParse(_wCtl.text.trim());
    final hMm = double.tryParse(_hCtl.text.trim());
    if (wMm == null || hMm == null || wMm <= 0 || hMm <= 0) return;
    const k = BlankPageSizeDialog._ptPerMm;
    Navigator.pop(
      context,
      Size(
        (wMm * k).clamp(100.0, 3000.0).toDouble(),
        (hMm * k).clamp(100.0, 3000.0).toDouble(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.blankPageSize, style: const TextStyle(fontSize: 16)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < BlankPageSizeDialog._presets.length; i++)
              _option(
                selected: _sel == i,
                title: BlankPageSizeDialog._presets[i].landscape
                    ? '${BlankPageSizeDialog._presets[i].name} ${s.pageSizeLandscape}'
                    : BlankPageSizeDialog._presets[i].name,
                subtitle: BlankPageSizeDialog._presets[i].mm,
                onTap: () => setState(() => _sel = i),
              ),
            _option(
              selected: _sel == -1,
              title: s.pageSizeCustom,
              onTap: () => setState(() => _sel = -1),
            ),
            if (_sel == -1)
              Padding(
                padding: const EdgeInsets.only(left: 32, top: 4, bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _wCtl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: s.pageSizeWidthMm,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _hCtl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: s.pageSizeHeightMm,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Text(
              s.blankPageSizeHint,
              style: TextStyle(fontSize: 11, color: context.cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        TextButton(onPressed: _confirm, child: Text(s.confirm)),
      ],
    );
  }
}
