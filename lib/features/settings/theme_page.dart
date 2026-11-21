/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/settings/app_settings.dart';
import '../../data/system/permissions_client.dart';

const _presetColors = <(String, int)>[
  ('蓝色', 0xFF415F91),
  ('靛蓝', 0xFF3F51B5),
  ('紫色', 0xFF6750A4),
  ('玫红', 0xFFC2185B),
  ('红色', 0xFFB3261E),
  ('橙色', 0xFFF4631C),
  ('金黄', 0xFFF9A825),
  ('绿色', 0xFF38761D),
  ('青色', 0xFF00897B),
  ('天蓝', 0xFF0288D1),
];

/// 主题与外观页，对应 Kotlin `ThemeScreen`。
class ThemePage extends StatefulWidget {
  const ThemePage({super.key});

  @override
  State<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends State<ThemePage> {
  bool _dynamicSupported = false;
  bool _colorExpanded = true;
  bool _iconExpanded = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPlatform());
  }

  Future<void> _loadPlatform() async {
    final snapshot = await const PermissionsClient().status();
    if (!mounted) return;
    setState(() => _dynamicSupported = snapshot.sdkInt >= 31);
  }

  Future<void> _switchIcon(int variant) async {
    final settings = AppSettingsScope.of(context);
    await settings.setAppIconVariant(variant);
    try {
      await const MethodChannel('yunx/system')
          .invokeMethod<void>('setAppIconVariant', {'variant': variant});
    } catch (_) {
      // 桌面启动器不响应时仍保留设置，下次启动再尝试
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveColorMode =
        settings.themeColorMode == 0 && !_dynamicSupported
        ? 1
        : settings.themeColorMode;

    return Scaffold(
      appBar: AppBar(title: const Text('主题与外观')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const _SectionLabel('外观模式'),
          _ThemeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选择应用的明暗外观',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _ChoiceChip(
                          label: const ['跟随系统', '浅色', '深色'][i],
                          selected: settings.darkMode == i,
                          onTap: () => unawaited(settings.setDarkMode(i)),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('文件名显示'),
          _ThemeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '文件名过长时的展示方式',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ChoiceChip(
                        label: '跑马灯滚动',
                        selected: !settings.fileNameMultiLine,
                        onTap: () =>
                            unawaited(settings.setFileNameMultiLine(false)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ChoiceChip(
                        label: '多行显示',
                        selected: settings.fileNameMultiLine,
                        onTap: () =>
                            unawaited(settings.setFileNameMultiLine(true)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('主题色'),
          _ThemeCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _colorExpanded = !_colorExpanded),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.palette_outlined, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('主题色', style: theme.textTheme.titleMedium),
                              const SizedBox(height: 2),
                              Text(
                                switch (effectiveColorMode) {
                                  0 => '动态色彩（跟随壁纸）',
                                  2 => '自定义颜色',
                                  _ => '默认蓝色',
                                },
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AnimatedRotation(
                          turns: _colorExpanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.expand_more,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedCrossFade(
                  firstChild: const SizedBox(width: double.infinity),
                  secondChild: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Divider(
                          color: scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        if (_dynamicSupported) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '动态色彩',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                    Text(
                                      '从系统壁纸自动取色',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: settings.themeColorMode == 0,
                                onChanged: (on) => unawaited(
                                  settings.setThemeColorMode(on ? 0 : 1),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (effectiveColorMode != 0) ...[
                          Text(
                            '主题颜色',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 72,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _presetColors.length + 1,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                if (index == _presetColors.length) {
                                  return _CustomColorButton(
                                    selected:
                                        effectiveColorMode == 2 &&
                                        !_presetColors.any(
                                          (e) =>
                                              e.$2 == settings.themeSeedColor,
                                        ),
                                    onTap: () => _showColorPicker(settings),
                                  );
                                }
                                final item = _presetColors[index];
                                final selected =
                                    (effectiveColorMode == 1 &&
                                        item.$2 == 0xFF415F91) ||
                                    (effectiveColorMode == 2 &&
                                        settings.themeSeedColor == item.$2);
                                return _ColorDot(
                                  name: item.$1,
                                  color: Color(item.$2),
                                  selected: selected,
                                  onTap: () => unawaited(
                                    settings.setThemeSeedColor(item.$2),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  crossFadeState: _colorExpanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 220),
                  sizeCurve: Curves.easeInOutCubic,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('桌面图标'),
          _ThemeCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _iconExpanded = !_iconExpanded),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.apps_outlined, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '桌面图标',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        AnimatedRotation(
                          turns: _iconExpanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.expand_more,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedCrossFade(
                  firstChild: const SizedBox(width: double.infinity),
                  secondChild: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      children: [
                        Divider(
                          color: scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _IconChoice(
                                label: '经典图标',
                                asset: 'assets/icon/app_icon.png',
                                selected: settings.appIconVariant == 0,
                                onTap: () => unawaited(_switchIcon(0)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _IconChoice(
                                label: '新图标',
                                asset: 'assets/icon/app_icon2.png',
                                selected: settings.appIconVariant == 1,
                                onTap: () => unawaited(_switchIcon(1)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Android 12+ 立即生效；部分设备需回到桌面或重启启动器后查看。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  crossFadeState: _iconExpanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 220),
                  sizeCurve: Curves.easeInOutCubic,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showColorPicker(AppSettings settings) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) =>
          _ColorPickerDialog(initial: Color(settings.themeSeedColor)),
    );
    if (picked != null) await settings.setThemeSeedColor(picked);
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: selected
          ? FilledButton.tonal(onPressed: onTap, child: Text(label))
          : OutlinedButton(onPressed: onTap, child: Text(label)),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 54,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? scheme.primary : Colors.transparent,
                  width: 3,
                ),
              ),
              child: selected
                  ? Icon(
                      Icons.check,
                      size: 20,
                      color: color.computeLuminance() > 0.5
                          ? Colors.black
                          : Colors.white,
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomColorButton extends StatelessWidget {
  const _CustomColorButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 54,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
                gradient: const SweepGradient(
                  colors: [
                    Colors.red,
                    Colors.yellow,
                    Colors.green,
                    Colors.cyan,
                    Colors.blue,
                    Colors.purple,
                    Colors.red,
                  ],
                ),
              ),
              child: const Icon(Icons.colorize, size: 18, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text('自定义', style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.label,
    required this.asset,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String asset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                asset,
                width: 72,
                height: 72,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 8),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({required this.initial});

  final Color initial;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final TextEditingController _hex = TextEditingController(
    text: _hexOf(widget.initial),
  );

  static String _hexOf(Color color) => (color.toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0')
      .toUpperCase();

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor value) {
    setState(() {
      _hsv = value;
      _hex.text = _hexOf(value.toColor());
    });
  }

  void _applyHex(String raw) {
    final text = raw.replaceAll('#', '').trim();
    if (text.length != 6) return;
    final value = int.tryParse(text, radix: 16);
    if (value == null) return;
    setState(() => _hsv = HSVColor.fromColor(Color(0xFF000000 | value)));
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    return AlertDialog(
      title: const Text('自定义颜色'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _hex,
              decoration: const InputDecoration(
                labelText: '十六进制颜色',
                prefixText: '#',
              ),
              onSubmitted: _applyHex,
              onChanged: _applyHex,
            ),
            const SizedBox(height: 16),
            Container(
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [
                    Colors.white,
                    HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
                  ],
                ),
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('色相 ${_hsv.hue.round()}°'),
            Slider(
              value: _hsv.hue,
              max: 360,
              onChanged: (v) => _setHsv(_hsv.withHue(v)),
            ),
            Text('饱和度 ${(_hsv.saturation * 100).round()}%'),
            Slider(
              value: _hsv.saturation,
              onChanged: (v) => _setHsv(_hsv.withSaturation(v)),
            ),
            Text('明度 ${(_hsv.value * 100).round()}%'),
            Slider(
              value: _hsv.value,
              onChanged: (v) => _setHsv(_hsv.withValue(v)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(color.toARGB32()),
          child: const Text('应用'),
        ),
      ],
    );
  }
}
