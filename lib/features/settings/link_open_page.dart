/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/system/link_open.dart';
import '../../ui/snackbar.dart';

/// 「链接唤起」设置页。
///
/// 每一行对应 Android 清单里一个 activity-alias；关掉后系统不再把这类链接
/// 交给云析。开关立即写到原生并尝试打开系统「默认打开」页面。
class LinkOpenPage extends StatefulWidget {
  const LinkOpenPage({super.key, this.onClose, this.service});

  final VoidCallback? onClose;
  final LinkOpenService? service;

  @override
  State<LinkOpenPage> createState() => _LinkOpenPageState();
}

class _LinkOpenPageState extends State<LinkOpenPage> {
  late final LinkOpenService _service =
      widget.service ?? const LinkOpenService();
  final Map<String, bool> _states = {};

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final values = await _service.status();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _states
        ..clear()
        ..addAll({
          for (final target in LinkOpenTarget.values)
            target.id: values[target.id] ?? true,
        });
    });
  }

  Future<void> _toggle(LinkOpenTarget target, bool enabled) async {
    setState(() => _states[target.id] = enabled);
    final ok = await _service.setEnabled(target.id, enabled);
    if (!mounted) return;
    if (!ok) {
      setState(() => _states[target.id] = !enabled);
      showYunxSnackBar(context, '修改失败，请稍后重试');
      return;
    }
    showYunxSnackBar(
      context,
      enabled ? '已允许从${target.label}打开云析' : '已取消${target.label}的链接唤起',
    );
  }

  Future<void> _openSystemSettings() async {
    final ok = await _service.openSystemSettings();
    if (!mounted || ok) return;
    showYunxSnackBar(context, '无法打开系统设置，请到「应用信息 → 默认打开」中修改');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final enabledCount = _states.values.where((value) => value).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('链接唤起'),
        leading: BackButton(
          onPressed: widget.onClose ?? () => Navigator.maybePop(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Card(
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  color: scheme.surfaceContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: shapes.extraLarge,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.link_outlined, color: scheme.primary),
                            const SizedBox(width: 10),
                            Text(
                              '从系统直接打开云析',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '开启后，在浏览器里长按链接选择「打开方式」，或在其它应用里把链接分享到云析，'
                          '就会自动填入解析框并开始解析。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.55,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '云析没有这些网盘域名的校验文件，无法成为系统「已验证」的默认应用。'
                          '首次选择后，可到系统设置里把对应的「支持的链接」设为默认。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.55,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  color: scheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(borderRadius: shapes.large),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: Icon(Icons.open_in_new, color: scheme.primary),
                    title: const Text('打开系统默认链接设置'),
                    subtitle: const Text('手动把网盘域名关联给云析，之后点链接可直接打开'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _openSystemSettings,
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '已启用 $enabledCount / ${LinkOpenTarget.values.length} 项',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  color: scheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(borderRadius: shapes.large),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (
                        var i = 0;
                        i < LinkOpenTarget.values.length;
                        i++
                      ) ...[
                        _TargetRow(
                          target: LinkOpenTarget.values[i],
                          value: _states[LinkOpenTarget.values[i].id] ?? true,
                          onChanged: (value) => unawaited(
                            _toggle(LinkOpenTarget.values[i], value),
                          ),
                        ),
                        if (i != LinkOpenTarget.values.length - 1)
                          Divider(
                            height: 1,
                            indent: 16,
                            color: scheme.outlineVariant.withValues(alpha: 0.4),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '关闭某一项只会影响对应的入口；已经进入云析的链接仍可正常解析。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }
}

class _TargetRow extends StatelessWidget {
  const _TargetRow({
    required this.target,
    required this.value,
    required this.onChanged,
  });

  final LinkOpenTarget target;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: value
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _iconFor(target),
                size: 20,
                color: value ? scheme.onPrimaryContainer : scheme.outline,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target.label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    target.sample,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }

  static IconData _iconFor(LinkOpenTarget target) => switch (target) {
    LinkOpenTarget.share => Icons.share_outlined,
    LinkOpenTarget.processText => Icons.text_fields,
    LinkOpenTarget.yunx => Icons.alternate_email,
    LinkOpenTarget.video => Icons.smart_display_outlined,
    _ => Icons.cloud_outlined,
  };
}
