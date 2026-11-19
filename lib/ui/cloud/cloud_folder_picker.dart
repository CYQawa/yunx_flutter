/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/cloud/drive_provider.dart';
import '../../data/network/quark_models.dart';
import 'cloud_widgets.dart';

/// 选择个人网盘目录（转存 / 移动共用），返回目标目录 fid。
class CloudFolderPickerPage extends StatefulWidget {
  const CloudFolderPickerPage({
    super.key,
    required this.provider,
    required this.account,
    this.title = '选择目录',
    this.confirmLabel = '保存到此处',
  });

  final DriveProvider provider;
  final Account account;
  final String title;
  final String confirmLabel;

  @override
  State<CloudFolderPickerPage> createState() => _CloudFolderPickerPageState();
}

class _CloudFolderPickerPageState extends State<CloudFolderPickerPage> {
  List<ShareFile> _folders = const [];
  final List<ShareFile> _path = [];
  bool _loading = true;
  String? _error;

  String get _currentFid => _path.isEmpty
      ? widget.provider.rootFid
      : widget.provider.cloudFolderId(_path.last);

  @override
  void initState() {
    super.initState();
    _load(widget.provider.rootFid, const []);
  }

  Future<void> _load(String dirFid, List<ShareFile> path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await widget.provider.listCloudFiles(
        account: widget.account,
        dirFid: dirFid,
      );
      if (!mounted) return;
      setState(() {
        _folders = [for (final file in files) if (file.isDir) file];
        _path
          ..clear()
          ..addAll(path);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shapes = AppShapes.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_currentFid),
            child: Text(widget.confirmLabel),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => _load(_currentFid, [..._path]),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: CloudCrumbBar(
                        rootTitle: '我的网盘',
                        pathNames: [for (final dir in _path) dir.name],
                        onNavigate: (level) {
                          final keep = _path.sublist(0, level);
                          _load(
                            level == 0
                                ? widget.provider.rootFid
                                : widget.provider.cloudFolderId(keep.last),
                            keep,
                          );
                        },
                      ),
                    ),
                    Expanded(
                      child: _folders.isEmpty
                          ? Center(
                              child: Text(
                                '当前目录没有子文件夹',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _folders.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 3),
                              itemBuilder: (context, index) {
                                final folder = _folders[index];
                                return CloudFileRow(
                                  file: folder,
                                  shape: shapes.listGroup(
                                    index,
                                    _folders.length,
                                  ),
                                  onTap: () => _load(
                                    widget.provider.cloudFolderId(folder),
                                    [..._path, folder],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}
