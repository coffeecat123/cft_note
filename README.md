# CFT Note

<p align="center">
  <a href="https://github.com/coffeecat123/cft_note/releases/latest">
    <img src="https://img.shields.io/github/v/release/coffeecat123/cft_note?style=for-the-badge&label=Release&logo=github" alt="Latest Release">
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge" alt="MIT License">
  </a>
</p>

使用 Flutter 打造的手寫筆記 App，支援 Apple Pencil / 觸控筆，可匯入 PDF 批註、插入圖片，並匯出為向量 PDF（可再編輯）。

> A handwriting note app built with Flutter, designed for stylus and Apple Pencil. Annotate PDFs, insert images, and export to vector PDF that stays editable.

## 下載

到 [Releases](https://github.com/coffeecat123/cft_note/releases/latest) 頁面下載最新版本。

## 功能特色

### 筆記櫃 (Shelf)
- 以筆記本、資料夾整理筆記，支援巢狀資料夾，長按即可拖曳移動
- 筆記本可選擇封面顏色；重新命名、製作副本、刪除（資料夾可選擇連同內容刪除）
- 多選：點右上角「選取」進入選取模式，可一次選多個筆記本 / 資料夾，支援全選、批次移動到指定資料夾與批次刪除
- 可依修改時間排序（升序 / 降序），並在小圖示與精簡清單間切換，設定會被記住
- 同時開啟多本筆記（分頁），重新開啟 App 後會回到上次開啟的筆記
- 分頁詳細資訊：再點一次已選取的分頁（滑鼠可直接懸停），會顯示完整標題、所在資料夾與最後編輯時間；4 秒後自動消失，再點一次、切換分頁或點畫布也會立即收起
- 匯出為 PDF，或匯出 / 匯入 `.cftnote` 筆記檔

### 畫布 (Canvas)
- **筆刷工作室**：鋼筆（書法）、原子筆（筆記）、麥克筆（繪圖）預設，可調整粗細、壓感、防手抖與平滑度（基於 `perfect_freehand`）
- **螢光筆**：半透明疊色，有獨立的顏色、粗細與透明度設定
- **完美形狀**：畫到一半停住不放，自動變成直線、曲線、折線、圓 / 橢圓、矩形或 3～6 邊形
- **端點吸附**：直線 / 曲線 / 折線的端點可自動吸附到附近的其他筆跡
- **筆畫橡皮擦**：可調整半徑，並選擇可擦除的對象（一般筆 / 螢光筆）
- **套索工具**：可選擇圈選對象（一般筆 / 螢光筆 / 圖片）；圈選後可移動、調整大小與旋轉，並剪下、複製、刪除、截圖，也能貼上筆跡或圖片
- **色彩工作台**：HSB 調色、收藏顏色、最近使用顏色
- **復原 / 重做**：每一頁各自有獨立的復原紀錄（見下方「手勢」）
- **防誤觸 (Palm rejection)**：開啟後只有 Pencil / 觸控筆可以書寫與操作，單指改為平移畫面
- **頁面顯示方式**：單頁、往下連續捲動、往右連續捲動
- **頁面背景**：紙張顏色（含自訂顏色）、橫線 / 直線 / 方格、格線間隔；可套用到目前頁面或所有空白頁，並記錄最近使用的背景
- **新增空白頁的樣式**：沿用「上次修改的」或「與目前頁面相同」
- **頁面管理**：
  - 頁面列表（縮圖格狀排列，點選即跳頁）
  - 書籤：加入 / 移除書籤，可只顯示書籤頁
  - 在目前頁面的前面或後面插入空白頁或 PDF
  - 選取多頁後一次刪除、清除目前頁面內容
- 筆跡或圖片超出頁面範圍時會提示，超出的部分不會顯示

### 手勢
- **雙指輕點**：復原
- **三指輕點**：重做
- **雙指縮放 / 平移**：縮放與移動畫面
- 可在畫布中開關手勢（預設開啟）
- 連續捲動模式下，復原 / 重做作用在哪一頁，是這樣決定的：
  - 落在頁面內的手指決定頁面，這些手指必須都在同一頁
  - 落在頁面外的手指不參與決定，但仍算入手指數量
  - 頁面內的手指分屬不同頁時，不會觸發
  - 所有手指都在頁面外時，作用在離手指重心最近的頁面
- 單頁模式下，作用在目前頁面

### PDF 與圖片
- 匯入 PDF 並在上面批註（基於 `pdfrx`），縮放時只對可視區域渲染高解析度圖塊
- 在任意頁面前後插入空白頁或 PDF
- 從相簿、檔案或剪貼簿插入圖片；圖片模式下可平移、縮放、旋轉、刪除
- 截圖：圈選範圍後複製到剪貼簿、存到相簿或儲存為檔案；解析度可選「自動」（依畫面縮放）或固定的 1、2、3、4、6 倍（每個頁面單位對應 N 個像素，例如 6x = 每單位 6 像素），PDF 底圖直接以高解析度渲染
- 匯出為向量 PDF（基於 `syncfusion_flutter_pdf`）
- **可再編輯的 PDF**：匯出的 PDF 在任何閱讀器都能正常開啟；同時把整本筆記的原始資料嵌入 PDF 附件。用本 App 重新匯入這種 PDF 時，會還原成原本的筆記本，筆跡仍可選取、擦除、修改
- **筆記檔 (`.cftnote`)**：把整本筆記（筆跡、背景、圖片、原始 PDF）打包成單一檔案，方便備份與分享，匯入後還原為完整可編輯的筆記本

### 資料安全
- 原子寫入：先寫暫存檔再覆蓋，中途當機不會留下寫一半的檔案
- 滾動備份：每次覆蓋前保留上一個完好版本，主檔損毀時自動從備份還原
- 每本筆記獨立存成一個檔案，只重寫有改動的筆記本；單本損壞不影響其他筆記本（損壞的檔案會另存以供救援）

### 設定
- **主題**：跟隨系統 / 淺色 / 深色
- **文字大小**：小 / 標準 / 大 / 特大
- **語言**：跟隨系統 / 繁體中文 / English，切換後立即生效
- **App 資訊**：版本與 GitHub 連結
- 畫筆、顏色、頁面顯示方式、橡皮擦與套索對象、截圖解析度等畫布偏好會自動儲存，下次開啟時還原

## 專案結構

```
lib/
├── main.dart                      # Entry point: load settings, restore canvas prefs
├── app/
│   ├── settings/                  # Global settings (theme, language, text size) and app info
│   │   ├── app_settings.dart
│   │   ├── app_info.dart
│   │   └── settings_dialog.dart
│   └── theme/                     # Light / dark themes
├── core/
│   ├── algorithms/                # Geometry: ray casting, segment math, rotated frames, shape recognizer
│   ├── engine/                    # Repaint signal, tile planner
│   └── i18n/app_strings.dart      # Lightweight i18n (no codegen)
└── features/
    ├── canvas/                    # Models, commands (undo/redo), controllers, toolbars, painters
    ├── document/                  # Pages, backgrounds, images, storage (atomic writes, backups)
    ├── pdf_import_export/         # PDF import/export, .cftnote bundle, image picking, clipboard, screenshots
    └── shelf/                     # Notebooks, folders, list and card views
```

## 開發環境

- [Flutter SDK](https://docs.flutter.dev/get-started/install)（Dart 3 以上）
- iOS：Xcode；Android：Android Studio / Android SDK

### 主要套件

| 套件 | 用途 |
| --- | --- |
| `perfect_freehand` | 壓感筆跡輪廓 |
| `pdfrx` | PDF 渲染 |
| `syncfusion_flutter_pdf` | 向量 PDF 匯出 |
| `file_picker` / `image_picker` | 選取檔案 / 圖片 |
| `path_provider` | 取得儲存路徑 |
| `super_clipboard` | 剪貼簿圖片讀寫 |
| `share_plus` | 分享檔案 |
| `gal` | 儲存到相簿 |
| `package_info_plus` | 讀取 App 版本號（App 資訊視窗） |
| `url_launcher` | 開啟 GitHub 連結 |

## 執行

```bash
flutter pub get
flutter run
```

建置發佈版本：

```bash
flutter build apk --release      # Android
flutter build ios --release      # iOS
```

## 多語系

字串集中在 `lib/core/i18n/app_strings.dart`，每個字串在同一處同時寫繁體中文與 English：

```dart
String get appInfo => _t('App 資訊', 'App info');
```

- Widget 內使用 `S.of(context)`，語言切換時會自動重建
- 沒有 `context` 的地方（controller / service）使用 `S.current`

## 新增設定項目

1. 在 `AppSettings` 加欄位，並補上 `toJson` / `fromJson`
2. 在 `settings_dialog.dart` 的 `_SettingsBody` 多放一個 `_Section`

設定會存成 `cft_app_settings.json`，讀取失敗時使用預設值，不影響啟動。畫布偏好（畫筆、顏色、頁面顯示方式等）另存為 `cft_canvas_prefs.json`，定義在 `CanvasPrefs`。

## 版本號

App 資訊視窗的版本由 `package_info_plus` 在執行時讀取，來源是 `pubspec.yaml`：

```yaml
version: 1.0.0+1   # 1.0.0 = 版本，1 = 建置編號
```

發佈新版時只需修改 `pubspec.yaml`，不用改程式碼。

## 授權

本專案以 [MIT License](LICENSE) 授權。