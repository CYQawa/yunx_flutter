// 生成应用图标（Android 各档 PNG + 自适应图标 + Windows ICO）。
//
// 用法：dart run tool/gen_icons.dart
// 源图：assets/icon/app_icon.png（748×748，满幅插画）
//
// 一次生成、产物入库；CI 不需要跑这个脚本。

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const _resDir = 'android/app/src/main/res';
const _sourcePath = 'assets/icon/app_icon.png';
const _windowsIcoPath = 'windows/runner/resources/app_icon.ico';

/// 传统图标：48dp 基准，1x/1.5x/2x/3x/4x
const _legacySizes = <String, int>{
  'mipmap-mdpi': 48,
  'mipmap-hdpi': 72,
  'mipmap-xhdpi': 96,
  'mipmap-xxhdpi': 144,
  'mipmap-xxxhdpi': 192,
};

/// 自适应图标背景层：108dp 画布
const _adaptiveSizes = <String, int>{
  'mipmap-mdpi': 108,
  'mipmap-hdpi': 162,
  'mipmap-xhdpi': 216,
  'mipmap-xxhdpi': 324,
  'mipmap-xxxhdpi': 432,
};

const _icoSizes = [16, 24, 32, 48, 64, 128, 256];

/// 插画在自适应图标画布里的占比。
/// 画布 108dp、可见遮罩约 72dp，取 0.75 时遮罩落在插画内部，只裁掉约 11% 边缘。
const _adaptiveArtScale = 0.75;

void main(List<String> args) {
  final source = img.decodeImage(File(_sourcePath).readAsBytesSync());
  if (source == null) {
    stderr.writeln('无法解码源图：$_sourcePath');
    exit(1);
  }
  print('源图：${source.width}×${source.height}');

  final square = _centerSquare(source);
  if (square.width != source.width || square.height != source.height) {
    print('已居中裁成正方形：${square.width}×${square.height}');
  }

  for (final entry in _legacySizes.entries) {
    _writePng('$_resDir/${entry.key}/ic_launcher.png',
        _resize(square, entry.value));
  }

  for (final entry in _adaptiveSizes.entries) {
    _writePng('$_resDir/${entry.key}/ic_launcher_background.png',
        _adaptiveLayer(square, entry.value));
  }

  // 前景层留空：满幅插画铺在背景层，系统按图标形状裁切
  Directory('$_resDir/drawable').createSync(recursive: true);
  _writePng(
    '$_resDir/drawable/ic_launcher_foreground.png',
    img.Image(width: 432, height: 432, numChannels: 4),
  );

  final adaptiveXml = '''
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
''';
  for (final name in ['ic_launcher.xml', 'ic_launcher_round.xml']) {
    Directory('$_resDir/mipmap-anydpi-v26').createSync(recursive: true);
    File('$_resDir/mipmap-anydpi-v26/$name').writeAsStringSync(adaptiveXml);
  }

  final icoEntries = <(int, Uint8List)>[
    for (final size in _icoSizes)
      (size, img.encodePng(_resize(square, size))),
  ];
  File(_windowsIcoPath).writeAsBytesSync(_buildIco(icoEntries));

  _verify();

  // 加 --preview 时额外输出一张「按启动器遮罩裁切后」的预览图，方便提交前肉眼确认
  if (args.contains('--preview')) {
    final layer = img.decodeImage(
      File('$_resDir/mipmap-xxxhdpi/ic_launcher_background.png').readAsBytesSync(),
    )!;
    final cropSide = (layer.width * 72 / 108).round();
    final preview = img.copyCrop(
      layer,
      x: (layer.width - cropSide) ~/ 2,
      y: (layer.height - cropSide) ~/ 2,
      width: cropSide,
      height: cropSide,
    );
    File('/tmp/yunx_icon_preview.png').writeAsBytesSync(img.encodePng(preview));
    print('  遮罩预览: /tmp/yunx_icon_preview.png（${preview.width}×${preview.height}）');
  }
}


/// 自适应背景层：铺底色 + 插画缩放到 [_adaptiveArtScale] 居中
img.Image _adaptiveLayer(img.Image src, int size) {
  final canvas = img.Image(width: size, height: size, numChannels: 3);
  img.fill(canvas, color: _edgeColor(src));
  final artSize = (size * _adaptiveArtScale).round();
  img.compositeImage(
    canvas,
    _resize(src, artSize),
    dstX: (size - artSize) ~/ 2,
    dstY: (size - artSize) ~/ 2,
  );
  return canvas;
}

/// 取插画四条边框的平均色，用作自适应图标的底色
img.Color _edgeColor(img.Image src) {
  var r = 0, g = 0, b = 0, n = 0;
  void sample(int x, int y) {
    final p = src.getPixel(x, y);
    r += p.r.toInt();
    g += p.g.toInt();
    b += p.b.toInt();
    n++;
  }

  for (var x = 0; x < src.width; x++) {
    sample(x, 0);
    sample(x, src.height - 1);
  }
  for (var y = 0; y < src.height; y++) {
    sample(0, y);
    sample(src.width - 1, y);
  }
  return img.ColorRgb8(r ~/ n, g ~/ n, b ~/ n);
}

img.Image _centerSquare(img.Image src) {
  if (src.width == src.height) return src;
  final side = src.width < src.height ? src.width : src.height;
  return img.copyCrop(
    src,
    x: (src.width - side) ~/ 2,
    y: (src.height - side) ~/ 2,
    width: side,
    height: side,
  );
}

img.Image _resize(img.Image src, int size) {
  if (src.width == size && src.height == size) return src;
  return img.copyResize(
    src,
    width: size,
    height: size,
    interpolation: img.Interpolation.cubic,
  );
}

void _writePng(String path, img.Image image) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(img.encodePng(image));
  print('  ${path.padRight(60)} ${image.width}×${image.height}');
}

/// ICO 容器：6 字节头 + 每项 16 字节目录 + PNG 数据
Uint8List _buildIco(List<(int, Uint8List)> entries) {
  final directory = Uint8List(6 + entries.length * 16);
  final data = ByteData.sublistView(directory);

  data.setUint16(0, 0, Endian.little); // reserved
  data.setUint16(2, 1, Endian.little); // type: icon
  data.setUint16(4, entries.length, Endian.little);

  var offset = 6 + entries.length * 16;
  for (var i = 0; i < entries.length; i++) {
    final (size, bytes) = entries[i];
    final base = 6 + i * 16;
    // 256 及以上在 ICO 里写作 0
    directory[base] = size >= 256 ? 0 : size;
    directory[base + 1] = size >= 256 ? 0 : size;
    directory[base + 2] = 0; // 调色板数
    directory[base + 3] = 0; // 保留
    data.setUint16(base + 4, 1, Endian.little); // 色彩平面
    data.setUint16(base + 6, 32, Endian.little); // 位深
    data.setUint32(base + 8, bytes.length, Endian.little);
    data.setUint32(base + 12, offset, Endian.little);
    offset += bytes.length;
  }

  final builder = BytesBuilder(copy: false)..add(directory);
  for (final (_, bytes) in entries) {
    builder.add(bytes);
  }
  return builder.toBytes();
}

void _verify() {
  print('\n校验：');
  for (final entry in _legacySizes.entries) {
    _expectSize('$_resDir/${entry.key}/ic_launcher.png', entry.value);
  }
  for (final entry in _adaptiveSizes.entries) {
    _expectSize('$_resDir/${entry.key}/ic_launcher_background.png', entry.value);
  }

  final ico = File(_windowsIcoPath).readAsBytesSync();
  final count = ByteData.sublistView(ico).getUint16(4, Endian.little);
  final sizes = <int>[];
  for (var i = 0; i < count; i++) {
    final base = 6 + i * 16;
    sizes.add(ico[base] == 0 ? 256 : ico[base]);
  }
  print('  app_icon.ico: $count 层 $sizes, ${ico.length} 字节');
  if (!sizes.contains(256)) {
    stderr.writeln('ICO 缺少 256 层');
    exit(1);
  }
}

void _expectSize(String path, int size) {
  final image = img.decodeImage(File(path).readAsBytesSync());
  if (image == null || image.width != size || image.height != size) {
    stderr.writeln('尺寸不符：$path（期望 $size）');
    exit(1);
  }
}
