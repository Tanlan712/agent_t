import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_fonts.dart';
import 'app_palette.dart';
import 'app_style.dart';
import 'theme_ids.dart';

/// 目前主題的色彩；讀 [AppPalette.current]（由 [buildAppTheme] 設定）。
/// 名稱沿用改版前，呼叫端不用改。
abstract final class AppColors {
  static Color get background => AppPalette.current.background;
  static Color get surface => AppPalette.current.surface;
  static Color get surfaceHigh => AppPalette.current.surfaceHigh;
  static Color get outline => AppPalette.current.outline;

  /// 文字、圖示、選中標示用的主色。
  static Color get primary => AppPalette.current.primary;

  /// 主要按鈕的底色與上面的文字色。
  static Color get buttonRed => AppPalette.current.buttonFill;
  static Color get onPrimary => AppPalette.current.onButton;
  static Color get text => AppPalette.current.text;
  static Color get muted => AppPalette.current.muted;
  static Color get error => AppPalette.current.loss;
  static Color get wishlistGold => AppPalette.current.warn;
  static Color get owned => AppPalette.current.win;

  /// 資訊、連結、進行中、鍵盤焦點。
  static Color get info => AppPalette.current.info;

  /// 語意別名（MASTER.md 第 1 節）：勝利／已擁有、落敗／錯誤、警示。
  static Color get win => AppPalette.current.win;
  static Color get loss => AppPalette.current.loss;
  static Color get warn => AppPalette.current.warn;

  /// 對戰計分板的組隊標記；同一組隊用同一個顏色。
  static List<Color> get partyColors => AppPalette.current.party;
}

const _radius = BorderRadius.all(Radius.circular(4));

/// 圓角（Bento 改版）。
abstract final class AppRadius {
  static const double card = 12;

  /// 目前風格是方角（K Avaritia）；由 [buildAppTheme] 設定。
  static bool square = false;

  /// 小元件（標籤、進度條、縮圖）的圓角；方角風格一律是 0。
  static BorderRadius box(double radius) =>
      BorderRadius.circular(square ? 0 : radius);
}

/// 鍵盤焦點：2px info 外框（MASTER.md 第 6 節）；其餘狀態用 [normal]。
WidgetStateProperty<BorderSide?> _focusSide(Color focus,
        [BorderSide? normal]) =>
    WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.focused)
            ? BorderSide(color: focus, width: 2)
            : normal);

/// 共用文字樣式（MASTER.md 第 2 節）。
abstract final class AppText {
  /// 數字欄位等寬，讓 ACS、K/D、比分、價格對齊。
  static TextStyle tabular(TextStyle? base) => (base ?? const TextStyle())
      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// KPI 大數字。
  static TextStyle kpi(BuildContext context) =>
      context.appStyle.id == ThemeStyleId.avaritia
          ? AppFonts.numerals(TextStyle(
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w500,
              color: AppColors.text))
          : tabular(Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.text));

  static TextStyle get label =>
      TextStyle(color: AppColors.muted, fontSize: 12, letterSpacing: 0.4);
}

/// 標題用 Chakra Petch；內文與中文用系統字體（Noto Sans TC 約 14MB，使用者 2026-10-21 決定不下載）。
/// [useGoogleFonts] 為 false 時用系統字體（測試、或字體載入失敗時）。
TextTheme _textTheme(bool useGoogleFonts, Brightness brightness) {
  final base = ThemeData(brightness: brightness).textTheme;
  if (!useGoogleFonts) return base;
  final body = base;
  TextStyle? head(TextStyle? s) => GoogleFonts.chakraPetch(textStyle: s);
  return body.copyWith(
    displayLarge: head(body.displayLarge),
    displayMedium: head(body.displayMedium),
    displaySmall: head(body.displaySmall),
    headlineLarge: head(body.headlineLarge),
    headlineMedium: head(body.headlineMedium),
    headlineSmall: head(body.headlineSmall),
    titleLarge: head(body.titleLarge),
  );
}

/// 依 [choice] 建主題，掛上 [AppPalette]、[AppStyle] 兩個 extension。
/// [setCurrent] 為 true 時同時設定 [AppPalette.current]（`AppColors.*` 讀它）；
/// 設定頁的縮圖傳 false，只拿來預覽。
ThemeData buildAppTheme({
  ThemeChoice choice = const ThemeChoice(),
  bool useGoogleFonts = true,
  bool setCurrent = true,
}) {
  final palette = AppPalette.resolve(choice);
  final style = AppStyle.of(choice.style);
  if (setCurrent) {
    AppPalette.current = palette;
    AppRadius.square = style.card == CardVariant.square;
  }
  AppFonts.enabled = useGoogleFonts;
  if (choice.style == ThemeStyleId.material) {
    return _materialTheme(choice, palette, style);
  }
  final dark = choice.brightness == Brightness.dark;
  final glass = choice.style == ThemeStyleId.glass;
  final scheme = (dark ? ColorScheme.dark : ColorScheme.light)(
    primary: palette.primary,
    onPrimary: palette.onButton,
    secondary: palette.primary,
    onSecondary: palette.onButton,
    surface: palette.surface,
    onSurface: palette.text,
    onSurfaceVariant: palette.muted,
    surfaceContainerHighest: palette.surfaceHigh,
    surfaceContainerHigh: palette.surfaceHigh,
    surfaceContainer: palette.surface,
    surfaceContainerLow: palette.surface,
    surfaceContainerLowest: palette.background,
    primaryContainer: palette.buttonFill,
    onPrimaryContainer: palette.onButton,
    secondaryContainer: palette.surfaceHigh,
    onSecondaryContainer: palette.text,
    errorContainer: dark ? const Color(0xFF5C1F24) : const Color(0xFFFDE2E1),
    onErrorContainer: palette.text,
    error: palette.loss,
    outline: palette.outline,
    outlineVariant: palette.outline,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: choice.brightness,
    colorScheme: scheme,
    extensions: [palette, style],
    textTheme: _textTheme(useGoogleFonts, choice.brightness),
    // 半透明，讓焦點列上的文字仍清楚可讀（對比 ≥ 4.5）。
    focusColor: palette.info.withOpacity(0.2),
    chipTheme: ChipThemeData(
      backgroundColor: palette.surfaceHigh,
      side: BorderSide(color: palette.outline),
      shape: const RoundedRectangleBorder(borderRadius: _radius),
      labelStyle: TextStyle(color: palette.text, fontSize: 12),
    ),
    dataTableTheme: DataTableThemeData(
      headingRowHeight: 36,
      dataRowMinHeight: 36,
      headingTextStyle:
          TextStyle(color: palette.muted, fontSize: 12, letterSpacing: 0.4),
      dividerThickness: 0.5,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
          color: palette.surfaceHigh,
          borderRadius: _radius,
          border: Border.fromBorderSide(BorderSide(color: palette.outline))),
      textStyle: TextStyle(color: palette.text, fontSize: 12),
      waitDuration: const Duration(milliseconds: 300),
    ),
    scaffoldBackgroundColor: palette.background,
    canvasColor: palette.background,
    dividerColor: palette.outline,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      foregroundColor: palette.text,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    // Bento：所有卡片 12px 圓角、細邊框。
    cardTheme: CardTheme(
      color: palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(style.cardRadius)),
        side: BorderSide(color: palette.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.buttonFill,
        foregroundColor: palette.onButton,
        shape: const RoundedRectangleBorder(borderRadius: _radius),
      ).copyWith(side: _focusSide(palette.info)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        shape: const RoundedRectangleBorder(borderRadius: _radius),
      ).copyWith(
          side: _focusSide(palette.info, BorderSide(color: palette.outline))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.primary)
          .copyWith(side: _focusSide(palette.info)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceHigh,
      border: const OutlineInputBorder(
          borderRadius: _radius, borderSide: BorderSide.none),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: palette.surface,
      indicatorColor: palette.surfaceHigh,
      selectedIconTheme: IconThemeData(color: palette.primary),
      unselectedIconTheme: IconThemeData(color: palette.muted),
      selectedLabelTextStyle:
          TextStyle(color: palette.primary, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: TextStyle(color: palette.muted),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: palette.surface),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.surfaceHigh,
      contentTextStyle: TextStyle(color: palette.text),
    ),
  );
  if (choice.style == ThemeStyleId.dashboard) {
    return _dashboardTheme(base, palette);
  }
  if (choice.style == ThemeStyleId.console) {
    return _consoleTheme(base, palette);
  }
  if (choice.style == ThemeStyleId.avaritia) {
    return _avaritiaTheme(base, palette);
  }
  return glass ? _glassTheme(base, palette, style) : base;
}

/// FilterChip 不看 secondaryLabelStyle，選取時的字色要放在 labelStyle 裡。
TextStyle _chipLabel(Color text, Color selected) => TextStyle(
    fontSize: 12,
    color: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.selected) ? selected : text));

/// I 極簡儀表板：墨色膠囊按鈕、膠囊籌碼、細邊白卡；
/// 手機底部導覽透明（外層畫白色浮動膠囊），選中項目是墨色膠囊。
ThemeData _dashboardTheme(ThemeData base, AppPalette palette) {
  const pill = StadiumBorder();
  WidgetStateProperty<T> sel<T>(T on, T off) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected) ? on : off);
  return base.copyWith(
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: palette.buttonFill,
      labelStyle: _chipLabel(palette.text, palette.onButton),
      secondaryLabelStyle: TextStyle(color: palette.onButton, fontSize: 12),
      checkmarkColor: palette.onButton,
      shape: const StadiumBorder(),
    ),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          border: Border.fromBorderSide(BorderSide(color: palette.outline)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1A000000), blurRadius: 16, offset: Offset(0, 6)),
          ]),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.buttonFill,
        foregroundColor: palette.onButton,
        shape: pill,
      ).copyWith(side: _focusSide(palette.info)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        backgroundColor: palette.surface,
        shape: pill,
      ).copyWith(
          side: _focusSide(palette.info, BorderSide(color: palette.outline))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.text, shape: pill)
          .copyWith(side: _focusSide(palette.info)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pill),
        backgroundColor: sel(palette.buttonFill, palette.surface),
        foregroundColor: sel(palette.onButton, palette.text),
        iconColor: sel(palette.onButton, palette.text),
        side: WidgetStatePropertyAll(BorderSide(color: palette.outline)),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: sel(palette.buttonFill, palette.surfaceHigh),
      thumbColor: sel(palette.onButton, palette.muted),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: palette.surface,
      border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: palette.outline)),
      enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: palette.outline)),
    ),
    dialogTheme: DialogTheme(
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: palette.buttonFill,
      indicatorShape: pill,
      iconTheme: sel(IconThemeData(color: palette.onButton),
          IconThemeData(color: palette.muted)),
      labelTextStyle: sel(
          TextStyle(
              fontSize: 12, color: palette.text, fontWeight: FontWeight.w700),
          TextStyle(
              fontSize: 12, color: palette.muted, fontWeight: FontWeight.w500)),
    ),
  );
}

/// K Avaritia：卡片與面板方角，按鈕、輸入框、標籤 4px（radius-sm），細邊框、沒有陰影。
ThemeData _avaritiaTheme(ThemeData base, AppPalette palette) {
  const square = RoundedRectangleBorder();
  const small = RoundedRectangleBorder(borderRadius: _radius);
  final outline = BorderSide(color: palette.outline);
  final framed = RoundedRectangleBorder(side: outline);
  final field = OutlineInputBorder(borderRadius: _radius, borderSide: outline);
  WidgetStateProperty<T> sel<T>(T on, T off) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected) ? on : off);
  return base.copyWith(
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: palette.buttonFill,
      labelStyle: _chipLabel(palette.text, palette.onButton),
      secondaryLabelStyle: TextStyle(color: palette.onButton, fontSize: 12),
      checkmarkColor: palette.onButton,
      shape: small,
    ),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: BoxDecoration(
          color: palette.surfaceHigh,
          border: Border.fromBorderSide(outline),
          borderRadius: _radius),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.buttonFill,
        foregroundColor: palette.onButton,
        minimumSize: const Size(44, 44),
        shape: small,
      ).copyWith(side: _focusSide(palette.info)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        shape: small,
      ).copyWith(side: _focusSide(palette.info, outline)),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          TextButton.styleFrom(foregroundColor: palette.primary, shape: small)
              .copyWith(side: _focusSide(palette.info)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(small),
        backgroundColor: sel(palette.buttonFill, palette.surface),
        foregroundColor: sel(palette.onButton, palette.text),
        iconColor: sel(palette.onButton, palette.text),
        side: WidgetStatePropertyAll(outline),
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: palette.surface,
      border: field,
      enabledBorder: field,
    ),
    dialogTheme: DialogTheme(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: framed,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: framed,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: square,
    ),
    drawerTheme:
        DrawerThemeData(backgroundColor: palette.surface, shape: square),
    snackBarTheme: base.snackBarTheme.copyWith(elevation: 0, shape: square),
  );
}

/// J 控制台：主色實心膠囊按鈕、白底細邊膠囊次要按鈕、主色開關、20px 對話框；
/// 手機頂列與底部導覽用工作台的白色（內容區整片白，桌面版外圍才是暖灰畫布）。
ThemeData _consoleTheme(ThemeData base, AppPalette palette) {
  const pill = StadiumBorder();
  const r12 = BorderRadius.all(Radius.circular(12));
  WidgetStateProperty<T> sel<T>(T on, T off) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected) ? on : off);
  return base.copyWith(
    appBarTheme: base.appBarTheme.copyWith(backgroundColor: palette.surface),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: palette.text,
      labelStyle: _chipLabel(palette.text, palette.surface),
      secondaryLabelStyle: TextStyle(color: palette.surface, fontSize: 12),
      checkmarkColor: palette.surface,
      shape: pill,
    ),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: BoxDecoration(
          color: palette.text,
          borderRadius: const BorderRadius.all(Radius.circular(8))),
      textStyle: TextStyle(color: palette.surface, fontSize: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.buttonFill,
        foregroundColor: palette.onButton,
        shape: pill,
      ).copyWith(side: _focusSide(palette.info)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        backgroundColor: palette.surface,
        shape: pill,
      ).copyWith(
          side: _focusSide(palette.info, BorderSide(color: palette.outline))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.primary, shape: pill)
          .copyWith(side: _focusSide(palette.info)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pill),
        backgroundColor: sel(palette.text, palette.surface),
        foregroundColor: sel(palette.surface, palette.text),
        iconColor: sel(palette.surface, palette.text),
        side: WidgetStatePropertyAll(BorderSide(color: palette.outline)),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: sel(palette.buttonFill, palette.surfaceHigh),
      thumbColor: sel(palette.onButton, palette.muted),
      trackOutlineColor: sel(Colors.transparent, palette.outline),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: palette.surfaceHigh,
      border: OutlineInputBorder(
          borderRadius: r12, borderSide: BorderSide(color: palette.outline)),
      enabledBorder: OutlineInputBorder(
          borderRadius: r12, borderSide: BorderSide(color: palette.outline)),
    ),
    dialogTheme: DialogTheme(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: palette.surfaceHigh,
      indicatorShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10))),
      iconTheme: sel(IconThemeData(color: palette.text),
          IconThemeData(color: palette.muted)),
      labelTextStyle: sel(
          TextStyle(
              fontSize: 12, color: palette.text, fontWeight: FontWeight.w600),
          TextStyle(
              fontSize: 12, color: palette.muted, fontWeight: FontWeight.w500)),
    ),
  );
}

/// H 玻璃黏土：沿用共用配色，元件改成大圓角／膠囊形，底部導覽透明（外層畫玻璃膠囊）。
ThemeData _glassTheme(ThemeData base, AppPalette palette, AppStyle style) {
  const pill = StadiumBorder();
  const r14 = BorderRadius.all(Radius.circular(14));
  final dark = palette.brightness == Brightness.dark;
  return base.copyWith(
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: palette.outline),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12))),
    ),
    tooltipTheme: base.tooltipTheme.copyWith(
      decoration: BoxDecoration(
          color: palette.surfaceHigh,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          border: Border.fromBorderSide(BorderSide(color: palette.outline))),
    ),
    cardTheme: base.cardTheme.copyWith(
      color: palette.surface.withOpacity(dark ? 0.6 : 0.7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(style.cardRadius)),
        side: BorderSide(
            color: dark ? Colors.white.withOpacity(0.12) : Colors.white),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.buttonFill,
        foregroundColor: palette.onButton,
        shape: pill,
      ).copyWith(side: _focusSide(palette.info)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        shape: pill,
      ).copyWith(
          side: _focusSide(palette.info, BorderSide(color: palette.outline))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.primary, shape: pill)
          .copyWith(side: _focusSide(palette.info)),
    ),
    segmentedButtonTheme: const SegmentedButtonThemeData(
      style: ButtonStyle(shape: WidgetStatePropertyAll(pill)),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      border: const OutlineInputBorder(
          borderRadius: r14, borderSide: BorderSide.none),
    ),
    dialogTheme: const DialogTheme(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: palette.buttonFill,
      indicatorShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16))),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? palette.onButton
              : palette.muted)),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 12,
          color: states.contains(WidgetState.selected)
              ? palette.text
              : palette.muted,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500)),
    ),
  );
}

/// G Material 3：完整的 MD3 ColorScheme，元件形狀、字體、狀態色都用 Flutter 的 MD3 預設
/// （膠囊按鈕、12px 卡片、8px 晶片、填色輸入框、NavigationBar 指示器）。
/// 只補上鍵盤焦點外框（MASTER.md 第 6 節）與共用的資料表、提示樣式。
ThemeData _materialTheme(
    ThemeChoice choice, AppPalette palette, AppStyle style) {
  final scheme = materialScheme(choice);
  final base = ThemeData(
      useMaterial3: true, colorScheme: scheme, brightness: choice.brightness);
  return base.copyWith(
    extensions: [palette, style],
    // MD3 字級（Flutter 預設的 Roboto 與 type scale），不換成 Chakra Petch。
    focusColor: palette.info.withOpacity(0.2),
    dataTableTheme: DataTableThemeData(
      headingRowHeight: 36,
      dataRowMinHeight: 36,
      headingTextStyle:
          TextStyle(color: palette.muted, fontSize: 12, letterSpacing: 0.4),
      dividerThickness: 0.5,
    ),
    tooltipTheme:
        const TooltipThemeData(waitDuration: Duration(milliseconds: 300)),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 3,
    ),
    cardTheme: CardTheme(
      color: scheme.surfaceContainer,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(side: _focusSide(palette.info)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
          side: _focusSide(palette.info, BorderSide(color: scheme.outline))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(side: _focusSide(palette.info)),
    ),
    inputDecorationTheme: const InputDecorationTheme(filled: true),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLow,
    ),
  );
}
