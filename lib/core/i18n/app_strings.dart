// lib/core/i18n/app_strings.dart
//
// 輕量多語系：不需要額外套件、不需要 codegen。
//  - 每個字串在同一處同時寫 繁體中文 / English，新增或修改時不會漏掉其中一邊。
//  - Widget 內用 `S.of(context)`：語言切換時會自動重建。
//  - 沒有 context 的地方 (controller / service) 用 `S.current`。
import 'package:material_ui/material_ui.dart';

import '../../app/settings/app_settings.dart';

/// 使用者可選的語言
enum AppLanguage {
  /// 跟隨系統 (系統是中文就用中文，其餘用英文)
  system,
  zhTW,
  en,
}

class S {
  final bool zh;
  const S._(this.zh);

  static const S zhTw = S._(true);
  static const S en = S._(false);

  /// 目前生效的語言。AppSettings 變更語言時會更新，供沒有 context 的程式碼使用。
  static S current = zhTw;

  /// 在 build 中呼叫 → 語言改變時 Widget 會自動重建
  static S of(BuildContext context) {
    final settings = AppSettingsScope.maybeOf(context);
    return settings?.strings ?? current;
  }

  static S forLanguage(AppLanguage lang, {Locale? systemLocale}) {
    switch (lang) {
      case AppLanguage.zhTW:
        return zhTw;
      case AppLanguage.en:
        return en;
      case AppLanguage.system:
        final code = (systemLocale ??
                WidgetsBinding.instance.platformDispatcher.locale)
            .languageCode;
        return code == 'zh' ? zhTw : en;
    }
  }

  String _t(String zhText, String enText) => zh ? zhText : enText;

  /// 英文單複數：1 page / 2 pages
  String _n(int n, String one, String many) => n == 1 ? one : many;

  // ============================================================
  // 通用
  // ============================================================
  String get appTitle => 'CFT Note';
  String get cancel => _t('取消', 'Cancel');
  String get delete => _t('刪除', 'Delete');
  String get create => _t('建立', 'Create');
  String get save => _t('儲存', 'Save');
  String get confirm => _t('確認', 'OK');
  String get rename => _t('重新命名', 'Rename');
  String get copy => _t('複製', 'Copy');
  String get cut => _t('剪下', 'Cut');
  String get resize => _t('調整大小', 'Resize');
  String get paste => _t('貼上', 'Paste');
  String get share => _t('分享', 'Share');
  String get more => _t('更多', 'More');
  String get name => _t('名稱', 'Name');
  String get listSeparator => _t('、', ', ');

  // ============================================================
  // 設定
  // ============================================================
  String get settings => _t('設定', 'Settings');
  String get appearance => _t('外觀', 'Appearance');
  String get theme => _t('主題', 'Theme');
  String get themeSystem => _t('跟隨系統', 'System');
  String get themeLight => _t('淺色', 'Light');
  String get themeDark => _t('深色', 'Dark');
  String get opacity => _t('透明度', 'Opacity');
  String get highlighter => _t('螢光筆', 'Highlighter');
  String get highlighterSettings => _t('螢光筆設定', 'Highlighter settings');
  String get textSize => _t('文字大小', 'Text size');
  String get textSizeSmall => _t('小', 'Small');
  String get textSizeStandard => _t('標準', 'Default');
  String get textSizeLarge => _t('大', 'Large');
  String get textSizeXLarge => _t('特大', 'Extra large');
  String get language => _t('語言', 'Language');
  String get languageSystem => _t('跟隨系統', 'System');
  String get languageZhTw => '繁體中文';
  String get languageEn => 'English';
  String get close => _t('關閉', 'Close');

  // App 資訊
  String get appInfo => _t('App 資訊', 'App info');
  String get appVersion => _t('版本', 'Version');

  // ============================================================
  // 書架
  // ============================================================
  String get myShelf => _t('我的筆記櫃', 'My Notebooks');
  String get untitledNotebook => _t('未命名筆記', 'Untitled Note');
  String get untitledFolder => _t('未命名資料夾', 'Untitled Folder');

  String get deleteFolder => _t('刪除資料夾', 'Delete Folder');
  String confirmDeleteEmptyFolder(String name) =>
      _t('確定要刪除空資料夾「$name」嗎？', 'Delete the empty folder “$name”?');
  String deleteFolderMovesContents(String name, int notebooks, int folders) =>
      _t(
        '刪除「$name」後，裡面的 $notebooks 本筆記本與 $folders 個子資料夾會移到上一層，不會被刪除。',
        'After deleting “$name”, its $notebooks '
            '${_n(notebooks, 'notebook', 'notebooks')} and $folders '
            '${_n(folders, 'subfolder', 'subfolders')} will move up one level. '
            'Nothing else is deleted.',
      );
  String get deleteWithContents => _t('連同內容刪除…', 'Delete with contents…');
  String get deleteWithContentsTitle =>
      _t('連同內容一併刪除？', 'Delete everything inside?');
  String permanentlyDeleteFolder(String name, int notebooks, int folders) =>
      _t(
        '將永久刪除「$name」以及其中的 $notebooks 本筆記本與 $folders 個子資料夾，無法復原。',
        'This will permanently delete “$name” along with its $notebooks '
            '${_n(notebooks, 'notebook', 'notebooks')} and $folders '
            '${_n(folders, 'subfolder', 'subfolders')}. This can’t be undone.',
      );
  String get deletePermanently => _t('永久刪除', 'Delete Permanently');

  String get newFolder => _t('新增資料夾', 'New Folder');
  String get folderName => _t('資料夾名稱', 'Folder name');
  String get renameFolder => _t('重新命名資料夾', 'Rename Folder');

  String get deleteNotebook => _t('刪除筆記本', 'Delete Notebook');
  String confirmDeleteNotebook(String title) =>
      _t('確定要刪除「$title」嗎？', 'Delete “$title”?');

  String get exportingPdf => _t('正在合成向量 PDF...', 'Building vector PDF...');
  String get pdfExported => _t('PDF 匯出成功！', 'PDF exported!');
  String get editableRestored => _t('已還原為可編輯的筆記本', 'Restored as an editable notebook');
  String get exportAsNote => _t('匯出為筆記檔 (.cftnote)', 'Export as note file (.cftnote)');
  String get exportNoteDialogTitle => _t('匯出筆記檔', 'Export note file');
  String get noteExported => _t('筆記檔匯出成功！', 'Note file exported!');
  String get importNoteFile => _t('匯入筆記檔 (.cftnote)', 'Import note file (.cftnote)');
  String get importNoteFailed => _t('這不是有效的筆記檔', 'Not a valid note file');
  String get exportAsPdf => _t('匯出為 PDF', 'Export as PDF');
  String get exportDialogTitle => _t('匯出筆記為 PDF', 'Export notebook as PDF');

  String movedTo(String item, String target) =>
      _t('已將「$item」移到「$target」', 'Moved “$item” to “$target”');

  // ---- 筆記櫃：多選 ----
  String get selectItems => _t('選取', 'Select');
  String get cancelSelection => _t('取消選取', 'Cancel selection');
  String selectedCount(int n) => _t('已選取 $n 項', '$n selected');
  String get moveSelected => _t('移動到…', 'Move to…');
  String get moveSelectedTitle => _t('移動到哪個資料夾？', 'Move to which folder?');
  String movedItemsTo(int n, String target) => _t(
        '已將 $n 個項目移到「$target」',
        'Moved $n ${_n(n, 'item', 'items')} to “$target”',
      );
  String get deleteSelectedTitle => _t('刪除選取的項目', 'Delete selected items');
  String confirmDeleteSelected(
    int notebooks,
    int folders,
    int innerNotebooks,
    int innerFolders,
  ) {
    final hasInner = innerNotebooks > 0 || innerFolders > 0;
    return _t(
      '將 $notebooks 本筆記本與 $folders 個資料夾移到垃圾桶'
          '${hasInner ? '（資料夾內另有 $innerNotebooks 本筆記本、$innerFolders 個子資料夾會一起移入）' : ''}'
          '，30 天內可以還原。',
      'Move $notebooks ${_n(notebooks, 'notebook', 'notebooks')} and $folders '
          '${_n(folders, 'folder', 'folders')} to the trash'
          '${hasInner ? ' (plus $innerNotebooks ${_n(innerNotebooks, 'notebook', 'notebooks')} and $innerFolders ${_n(innerFolders, 'subfolder', 'subfolders')} inside the folders)' : ''}'
          '. You can restore them within 30 days.',
    );
  }
  String deletedItems(int n) => movedToTrash(n);

  // ---- 垃圾桶 ----
  String get trash => _t('垃圾桶', 'Trash');
  String get moveToTrash => _t('移到垃圾桶', 'Move to Trash');
  String movedToTrash(int n) => _t(
        '已將 $n 個項目移到垃圾桶',
        'Moved $n ${_n(n, 'item', 'items')} to the trash',
      );
  String trashConfirmNotebook(String title) => _t(
        '將「$title」移到垃圾桶？30 天內可以還原。',
        'Move “$title” to the trash? You can restore it within 30 days.',
      );
  String trashConfirmEmptyFolder(String name) => _t(
        '將空資料夾「$name」移到垃圾桶？',
        'Move the empty folder “$name” to the trash?',
      );
  String trashConfirmFolderContents(String name, int notebooks, int folders) =>
      _t(
        '將「$name」以及其中的 $notebooks 本筆記本與 $folders 個子資料夾移到垃圾桶，30 天內可以還原。',
        'Move “$name” along with its $notebooks '
            '${_n(notebooks, 'notebook', 'notebooks')} and $folders '
            '${_n(folders, 'subfolder', 'subfolders')} to the trash? '
            'You can restore them within 30 days.',
      );
  String get trashEmpty => _t('垃圾桶是空的', 'The trash is empty');
  String get trashHint => _t(
        '垃圾桶中的項目會在 30 天後自動永久刪除',
        'Items in the trash are permanently deleted after 30 days',
      );
  String get restore => _t('還原', 'Restore');
  String get emptyTrash => _t('清空垃圾桶', 'Empty Trash');
  String trashInfo(String date, int daysLeft) => _t(
        '刪除於 $date・剩 $daysLeft 天',
        'Deleted $date · $daysLeft ${_n(daysLeft, 'day', 'days')} left',
      );
  String confirmDeleteForever(String name) => _t(
        '永久刪除「$name」？此操作無法復原。',
        'Permanently delete “$name”? This can’t be undone.',
      );
  String confirmEmptyTrash(int n) => _t(
        '永久刪除垃圾桶中的 $n 個項目？此操作無法復原。',
        'Permanently delete $n ${_n(n, 'item', 'items')} in the trash? This can’t be undone.',
      );
  String restoredItem(String name) => _t('已還原「$name」', 'Restored “$name”');
  String restoredItems(int n) =>
      _t('已還原 $n 個項目', 'Restored $n ${_n(n, 'item', 'items')}');
  String dropHereToMove(String parent) =>
      _t('拖到這裡，移到「$parent」', 'Drop here to move to “$parent”');

  String get sortBy => _t('排序方式', 'Sort by');
  String get modifiedTime => _t('修改時間', 'Date modified');
  String get ascending => _t('升序', 'Ascending');
  String get descending => _t('降序', 'Descending');
  String get switchToList => _t('切換為精簡清單', 'Switch to compact list');
  String get switchToGrid => _t('切換為小圖示', 'Switch to grid');
  String get backUpOneLevel => _t('返回上一層', 'Back');
  String continueEditing(int n) => _t('繼續編輯 ($n)', 'Continue editing ($n)');
  String get info => _t('內容', 'Contents');
  String get exitAppTitle => _t('離開 App？', 'Exit the app?');
  String get exitAppMessage => _t('確定要離開 CFT Note 嗎？', 'Do you want to exit CFT Note?');
  String get exit => _t('離開', 'Exit');

  String itemCount(int n) => _t('$n 個項目', '$n ${_n(n, 'item', 'items')}');
  String pageCount(int n) => _t('$n 頁', '$n ${_n(n, 'page', 'pages')}');
  String notebookSubtitle(int pages, int current, String date) => _t(
        '$pages 頁 (第 $current 頁) • $date',
        '$pages ${_n(pages, 'page', 'pages')} (page $current) • $date',
      );
  String minutesAgo(int n) =>
      _t('$n 分鐘前', '$n ${_n(n, 'min', 'mins')} ago');
  String hoursAgo(int n) => _t('$n 小時前', '$n ${_n(n, 'hr', 'hrs')} ago');

  String get addEllipsis => _t('新增...', 'New...');
  String get newNotebook => _t('新增筆記本', 'New Notebook');
  String get emptyShelfHint =>
      _t('點上方「＋」卡片開始吧', 'tap the “+” card to get started');
  String get newItem => _t('新增項目', 'New Item');
  String get importPdf => _t('匯入 PDF', 'Import PDF');
  String get importingNote => _t('匯入筆記檔中…', 'Importing note file…');
  String importingNotes(int i, int n) =>
      _t('匯入筆記檔中 ($i / $n)…', 'Importing note file ($i / $n)…');
  String importedNotes(int ok, int failed) => failed == 0
      ? _t('已匯入 $ok 個筆記檔', 'Imported $ok note files')
      : _t('已匯入 $ok 個筆記檔，$failed 個失敗', 'Imported $ok note files, $failed failed');
  String get importingPdf => _t('匯入 PDF 中…', 'Importing PDF…');
  String importingPdfs(int i, int n) =>
      _t('匯入 PDF 中 ($i / $n)…', 'Importing PDF ($i / $n)…');
  String importedPdfs(int ok, int failed) => failed == 0
      ? _t('已匯入 $ok 個 PDF', 'Imported $ok PDFs')
      : _t('已匯入 $ok 個 PDF，$failed 個失敗', 'Imported $ok PDFs, $failed failed');
  String get importPdfFailed =>
      _t('無法匯入這個 PDF', 'Could not import this PDF');
  String get notebookName => _t('筆記本名稱', 'Notebook name');
  String get chooseCoverColor => _t('選擇封面顏色', 'Choose a cover color');
  String get duplicate => _t('製作副本', 'Duplicate');
  String get copySuffix => _t('(副本)', '(Copy)');
  String get tabInfoRoot => _t('最外層', 'Top level');
  String tabInfoFolder(String path) => _t('資料夾：$path', 'Folder: $path');
  String tabInfoModified(String time) => _t('最後編輯：$time', 'Last edited: $time');

  String loadError(Object e) => _t(
        '讀取存檔時發生錯誤，為保護現有資料，本次使用期間不會寫入存檔。\n$e',
        'Couldn’t read your saved data. To protect it, nothing will be '
            'written to disk during this session.\n$e',
      );

  // ============================================================
  // 畫布 / 工具列
  // ============================================================
  String get backToShelf => _t('返回我的筆記櫃', 'Back to My Notebooks');
  String get openBrushStudio => _t('開啟筆刷工作室', 'Open Brush Studio');
  String get brush => _t('筆刷', 'Brush');
  String get eraser => _t('筆畫橡皮擦', 'Stroke eraser');
  String get eraserSettings => _t('橡皮擦大小', 'Eraser size');
  String get eraserSize => _t('半徑', 'Radius');
  String get lasso => _t('套索工具', 'Lasso');
  String get lassoSettings => _t('套索設定', 'Lasso settings');
  String get eraseTargets => _t('擦除對象', 'Erase');
  String get lassoTargets => _t('圈選對象', 'Select');
  String get targetPen => _t('一般筆', 'Pen');
  String get targetImage => _t('圖片', 'Images');
  String get keepOneTarget => _t('至少要保留一項', 'Keep at least one');
  String get insertImage => _t('插入圖片', 'Insert image');
  String get imageMode => _t('圖片模式', 'Image mode');
  String get undo => _t('復原', 'Undo');
  String get redo => _t('重做', 'Redo');
  String get pageList => _t('頁面列表', 'All pages');
  String get addBookmark => _t('加入書籤', 'Add bookmark');
  String get removeBookmark => _t('移除書籤', 'Remove bookmark');
  String get bookmarkAdded => _t('已加入書籤', 'Bookmarked');
  String get bookmarkRemoved => _t('已移除書籤', 'Bookmark removed');
  String get showBookmarksOnly => _t('只顯示書籤頁', 'Show bookmarked pages only');
  String get showAllPages => _t('顯示所有頁面', 'Show all pages');
  String bookmarkedPagesTitle(int n, int total) =>
      _t('書籤頁面 ($n / $total 頁)', 'Bookmarks ($n of $total)');
  String get noBookmarks =>
      _t('還沒有書籤頁面\n點縮圖右上角的書籤圖示即可加入', 'No bookmarked pages yet\nTap the bookmark icon on a thumbnail to add one');
  String get prevPage => _t('上一頁', 'Previous page');
  String get nextPage => _t('下一頁', 'Next page');
  String get insertAfterThisPage => _t('插入頁面...', 'Insert pages...');
  String get insertPosBefore => _t('此頁前', 'Before');
  String get insertPosAfter => _t('此頁後', 'After');
  String get insertBlank => _t('插入空白頁', 'Insert blank page');
  String get insertImagePage =>
      _t('匯入圖片 (當作背景)...', 'Import image (as background)...');
  String get insertPdf => _t('插入 PDF...', 'Insert PDF...');
  String allPagesTitle(int n) =>
      _t('所有頁面 (共 $n 頁)', 'All pages ($n)');

  String get selectPages => _t('選取多頁', 'Select pages');
  String get copySelectedPages =>
      _t('複製選取的頁面', 'Copy selected pages');
  String pagesCopied(int n) => _t(
    '已複製 $n 頁，可在「＋」選單貼上',
    'Copied $n ${_n(n, 'page', 'pages')} — paste from the ＋ menu',
  );
  String pastePagesMenu(int n) => n <= 0
      ? _t('貼上頁面', 'Paste pages')
      : _t('貼上 $n 頁', 'Paste $n ${_n(n, 'page', 'pages')}');
  String pagesPasted(int n) =>
      _t('已貼上 $n 頁', 'Pasted $n ${_n(n, 'page', 'pages')}');
  String get dragToReorderHint =>
      _t('長按縮圖並拖曳，可調整頁面順序', 'Long-press a page and drag to reorder');
  String pageMovedTo(int n) => _t('已移到第 $n 頁', 'Moved to page $n');
  String selectedPagesCount(int n) => _t('已選 $n 頁', '$n selected');
  String get selectAll => _t('全選', 'Select all');
  String get deselectAll => _t('取消全選', 'Deselect all');
  String get deleteSelectedPages => _t('刪除選取的頁面', 'Delete selected pages');
  String get keepAtLeastOnePage =>
      _t('至少要保留一頁', 'Keep at least one page');
  String confirmDeletePages(int n) => _t(
        '確定要刪除選取的 $n 頁嗎？頁面上的筆跡與圖片會一併刪除，無法復原。',
        'Delete $n selected pages? Everything on them will be deleted. This can’t be undone.',
      );

  String get sysGallery => _t('系統圖庫', 'Photo library');
  String get sysFiles => _t('系統檔案', 'Files');
  String get imageLoadFailed => _t('無法載入這張圖片', 'Couldn’t load this image');
  String imagePickFailed(Object e) =>
      _t('選取圖片失敗：$e', 'Couldn’t pick the image: $e');

  String get pageLayout => _t('頁面顯示方式', 'Page layout');
  String get layoutSingle => _t('單頁顯示', 'Single page');
  String get layoutVertical => _t('往下連續捲動', 'Continuous (vertical)');
  String get layoutHorizontal => _t('往右連續捲動', 'Continuous (horizontal)');

  String get deleteCurrentPage => _t('刪除當前頁面', 'Delete current page');
  String get deleteCurrentPageKeepOne =>
      _t('刪除當前頁面 (至少保留一頁)', 'Delete current page (keep at least one)');
  String confirmDeletePage(int n) => _t(
        '確定要刪除第 $n 頁嗎？頁面上的筆跡會一併刪除，無法復原。',
        'Delete page $n? Everything on it will be deleted. This can’t be undone.',
      );

  String get clearCurrentPage => _t('清除當前頁面內容', 'Clear current page');
  String confirmClearPage(int n) => _t(
        '確定要清除第 $n 頁的所有筆跡與圖片嗎？只會保留背景或 PDF 內容。(可用復原還原)',
        'Clear all strokes and images on page $n? Only the background or PDF stays. (You can undo this.)',
      );
  String get clear => _t('清除', 'Clear');
  String get pageCleared => _t('已清除當前頁面', 'Page cleared');
  String get pageAlreadyEmpty => _t('當前頁面沒有內容', 'Nothing to clear');

  String get palmRejection => _t('防誤觸', 'Palm rejection');
  String get palmRejectionOn => _t('防誤觸：開 (僅限 Pencil)', 'Palm rejection on (pen only)');
  String get palmRejectionOff => _t('防誤觸：關', 'Palm rejection off');
  String get gestureGuide => _t('手勢說明', 'Gestures');
  String get gesturesEnable => _t('啟用手勢', 'Enable gestures');
  String get gesturesOn => _t('手勢：開', 'Gestures on');
  String get gesturesOff => _t('手勢：關', 'Gestures off');
  String get gestureTwoFingerTap => _t('雙指輕點', 'Two-finger tap');
  String get gestureTwoFingerTapDesc =>
      _t('兩指同時輕點畫面：復原上一步', 'Tap with two fingers at once: undo');
  String get gestureThreeFingerTap => _t('三指輕點', 'Three-finger tap');
  String get gestureThreeFingerTapDesc =>
      _t('三指同時輕點畫面：重做', 'Tap with three fingers at once: redo');
  String get gesturePinchPan => _t('雙指縮放 / 平移', 'Pinch / two-finger pan');
  String get gesturePinchPanDesc =>
      _t('兩指捏合縮放畫面、一起拖動平移', 'Pinch to zoom, drag together to pan');
  String get gestureAlwaysOnHint => _t(
    '縮放與平移一律可用，不受手勢開關影響。',
    'Zoom and pan are always available regardless of this switch.',
  );
  String get screenshotQuality => _t('截圖解析度', 'Screenshot resolution');
  String get screenshotQualityAuto => _t('自動 (依畫面縮放)', 'Auto (follows zoom)');
  String screenshotQualityOption(double x) => _t(
        '${x.toStringAsFixed(0)}× (每單位 ${x.toStringAsFixed(0)} 像素)',
        '${x.toStringAsFixed(0)}× (${x.toStringAsFixed(0)} px per unit)',
      );
  String get screenshotQualityHint => _t(
        '數字越大越清晰、檔案越大；超過記憶體上限時會自動降低。',
        'Higher is sharper but larger; auto-reduced if it exceeds memory limits.',
      );
  String get stateOn => _t('開', 'On');
  String get stateAuto => _t('自動', 'Auto');
  String get stateOff => _t('關', 'Off');

  // 套索 / 截圖
  String get screenshot => _t('截圖', 'Screenshot');
  String get pasteStrokes => _t('貼上選取內容', 'Paste selection');
  String get pasteImage => _t('貼上剪貼簿圖片', 'Paste clipboard image');
  String get screenshotOutsidePage =>
      _t('截圖失敗：圈選範圍在紙張之外', 'Screenshot failed: the selection is outside the page');
  String get screenshotNamePart => _t('截圖', 'screenshot');
  String get saveScreenshotTitle => _t('儲存截圖', 'Save screenshot');
  String operationFailed(Object e) => _t('操作失敗：$e', 'Action failed: $e');
  String get imageCopied => _t('已複製圖片到剪貼簿', 'Image copied to clipboard');
  String get saveToGallery => _t('存到相簿', 'Save to Photos');
  String get noGalleryPermission => _t(
        '沒有相簿存取權限，請到系統設定開啟',
        'No photo library access. Please enable it in system settings.',
      );
  String get savedToGallery => _t('已存到相簿', 'Saved to Photos');
  String get saveFile => _t('儲存檔案', 'Save file');
  String get screenshotSaved => _t('截圖已儲存', 'Screenshot saved');

  // HUD 提示
  String get imageDeleted => _t('已刪除圖片', 'Image deleted');
  String get undone => _t('已復原', 'Undone');
  String get nothingToUndo => _t('無可復原項目', 'Nothing to undo');
  String get redone => _t('已重做', 'Redone');
  String get nothingToRedo => _t('無可重做項目', 'Nothing to redo');
  String get outOfPageWarning => _t('部分內容超出頁面，超出的部分不會顯示', 'Some content is outside the page and won\'t be shown');
  String get clipboardNoImage => _t('剪貼簿沒有圖片', 'No image on the clipboard');
  String strokesCount(int n) => _t('$n 筆', '$n ${_n(n, 'stroke', 'strokes')}');
  String imagesCount(int n) =>
      _t('$n 張圖片', '$n ${_n(n, 'image', 'images')}');
  String copiedX(String x) => _t('已複製 $x', 'Copied $x');
  String cutX(String x) => _t('已剪下 $x', 'Cut $x');
  String deletedX(String x) => _t('已刪除 $x', 'Deleted $x');
  String get pasted => _t('已貼上', 'Pasted');
  String get nothingToPaste => _t('剪貼簿沒有可貼上的內容', 'Nothing to paste');

  // 筆刷
  String get brushStudio => _t('筆刷工作室 (Brush Studio)', 'Brush Studio');
  String get presetFountain => _t('鋼筆 (書法)', 'Fountain pen');
  String get presetBallpoint => _t('原子筆 (筆記)', 'Ballpoint');
  String get presetMarker => _t('麥克筆 (繪圖)', 'Marker');
  String get brushSize => _t('粗細 (Size)', 'Size');
  String get brushThinning => _t('壓感變化 (Thinning)', 'Pressure');
  String get brushStreamline => _t('防手抖牽引 (Streamline)', 'Stabilizer');
  String get shapeSnapTitle => _t('按住自動變完美形狀', 'Hold to perfect shape');
  String get shapeSnapDesc => _t(
    '畫完先不要放開，停住約 0.6 秒，直線、曲線、折線、圓、橢圓、矩形、三角形等會自動變整齊；手不放開繼續拖曳可以調整 (圓與橢圓以中心縮放旋轉，折線只調整最後一段)',
    'Pause about 0.6 s before lifting the pen to clean up a line, curve, polyline, circle, ellipse, rectangle or triangle. Keep dragging to adjust (circles and ellipses scale and rotate about their center; a polyline only adjusts its last segment).',
  );
  String get strokeSnapTitle => _t('端點吸附其他筆跡', 'Snap ends to other strokes');
  String get strokeSnapDesc => _t(
    '直線、曲線、折線變整齊後，起點與拖曳中的終點靠近其他筆跡時，會自動吸附到該筆跡上',
    'When a cleaned-up line, curve or polyline starts or ends close to another stroke, its endpoint snaps onto that stroke.',
  );
  String get brushSmoothing => _t('平滑修正 (Smoothing)', 'Smoothing');

  // 顏色
  String get removeFavoriteTitle => _t('刪除收藏顏色', 'Remove favorite color');
  String get removeFavoriteMessage =>
      _t('確定要從喜愛清單中移除此顏色？', 'Remove this color from your favorites?');
  String get confirmRemove => _t('確定刪除', 'Remove');
  String get colorStudio => _t('色彩工作台', 'Color Studio');
  String get hueLabel => _t('H (色相)', 'H (Hue)');
  String get saturationLabel => _t('S (彩度)', 'S (Saturation)');
  String get brightnessLabel => _t('B (明度)', 'B (Brightness)');
  String get favoriteColors => _t('喜愛的顏色 (長按刪除)', 'Favorites (long-press to remove)');
  String get saveCurrentColor => _t('收藏當前色', 'Save current');
  String get recentColors => _t('最近使用 (畫過自動收錄)', 'Recent (added automatically)');

  // ============================================================
  // ★ 頁面背景 (空白頁設定)
  // ============================================================
  String get pageBackground => _t('頁面背景', 'Page background');
  String get paperColor => _t('紙張顏色', 'Paper color');
  String get customColor => _t('自訂顏色', 'Custom color');
  String get useStudioColor =>
      _t('使用色彩工作台目前的顏色', 'Use current Color Studio color');
  String get gridLines => _t('格線', 'Grid lines');
  String get gridNone => _t('無', 'None');
  String get gridHorizontal => _t('橫線', 'Horizontal');
  String get gridVertical => _t('直線', 'Vertical');
  String get gridBoth => _t('方格', 'Grid');
  String get scopeAllBlankPagesHint =>
      _t('調整會即時改到目前這一頁；要改其他空白頁請按上方按鈕 (PDF 頁面不受影響)',
          'Changes apply to this page right away; tap the button above to apply them to every blank page (PDF pages are not affected)');
  String applyToAllBlankPages(int n) =>
      _t('套用到所有空白頁 ($n 頁)', 'Apply to all blank pages ($n)');
  String get confirmApplyAllTitle =>
      _t('套用到所有空白頁？', 'Apply to all blank pages?');
  String confirmApplyAllBody(int n) => _t(
        '會把此筆記本的 $n 頁空白頁都改成目前的紙張顏色與格線，此操作無法復原 (PDF 頁面不受影響)。',
        'This changes the paper color and grid of all $n blank pages in this notebook and cannot be undone (PDF pages are not affected).');
  String get newPageStyle => _t('新增空白頁的背景', 'Background for new blank pages');
  String get blankPageSize => _t('空白頁大小', 'Blank page size');
  String get blankPageSizeHint => _t(
        '只影響之後新增的空白頁；已存在的頁面、PDF 與圖片頁不變。背景樣式請到「頁面背景」設定。',
        'Only affects blank pages added later. Existing pages, PDF pages and image pages are unchanged. Set the background in Page background.');
  String get pageSizeCustom => _t('自訂', 'Custom');
  String get pageSizeLandscape => _t('橫向', 'Landscape');
  String get pageSizeWidthMm => _t('寬 (mm)', 'Width (mm)');
  String get pageSizeHeightMm => _t('高 (mm)', 'Height (mm)');
  String get newPageLastUsed => _t('上次修改的', 'Last used');
  String get newPageSameAsCurrent => _t('與目前頁面相同', 'Same as current');
  String get currentPageIsPdf => _t(
        '目前是 PDF 頁面，調整只會預覽；按「套用到所有空白頁」才會改到空白頁。',
        'This is a PDF page, so changes are only previewed; tap “Apply to all blank pages” to change the blank pages.',
      );
  String get gridSpacing => _t('格線間隔', 'Grid spacing');
  String get recentBackgrounds => _t('最近使用 (長按移除)', 'Recent (long-press to remove)');
  String get noBlankPages =>
      _t('這本筆記本沒有空白頁。', 'This notebook has no blank pages.');

  // ============================================================
  // 儲存 (警告訊息)
  // ============================================================
  String saveFailed(String file, Object e) =>
      _t('儲存「$file」失敗：$e', 'Couldn’t save “$file”: $e');
  String fileCorruptMovedAside(String file, String aside) => _t(
        '「$file」內容損毀，已另存為 $aside',
        '“$file” is corrupted and was moved to $aside',
      );
  String fileCorruptCantMove(String file, Object e) => _t(
        '「$file」內容損毀且無法另存：$e',
        '“$file” is corrupted and couldn’t be moved aside: $e',
      );
  String get restoredFromBackup => _t(
        '偵測到資料檔異常，已從備份還原 (可能遺失最近一次的修改)。',
        'A data file was damaged and has been restored from backup '
            '(your most recent changes may be lost).',
      );
  String get noUsableBackup => _t(
        '資料檔損毀且沒有可用的備份，已保留原檔供救援。',
        'A data file is corrupted and no usable backup exists. '
            'The original file was kept for recovery.',
      );
  String foldersEncodeFailed(Object e) =>
      _t('資料夾資料無法編碼，已略過儲存：$e', 'Couldn’t encode folders; save skipped: $e');
  String notebooksEncodeFailed(Object e) => _t(
        '筆記資料無法編碼，已保留先前的存檔：$e',
        'Couldn’t encode notes; your previous save was kept: $e',
      );
  String notebooksSkipped(int n, String file) => _t(
        '有 $n 本筆記無法讀取，原始資料已另存為 $file',
        '$n ${_n(n, 'notebook', 'notebooks')} couldn’t be read. '
            'The raw data was saved as $file',
      );
  String notebooksSkippedNoDump(int n, Object e) => _t(
        '有 $n 本筆記無法讀取，且無法另存原始資料：$e',
        '$n ${_n(n, 'notebook', 'notebooks')} couldn’t be read, and the raw '
            'data couldn’t be saved: $e',
      );
  String canvasPrefsEncodeFailed(Object e) =>
      _t('畫布設定無法編碼，已略過儲存：$e', 'Couldn’t encode canvas settings; save skipped: $e');
  String appSettingsEncodeFailed(Object e) =>
      _t('設定無法編碼，已略過儲存：$e', 'Couldn’t encode settings; save skipped: $e');
}