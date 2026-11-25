import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class GopeedException implements Exception {
  GopeedException(this.message);
  final String message;
  @override
  String toString() => message;
}

class GopeedTaskStatus {
  const GopeedTaskStatus({
    required this.status,
    required this.downloaded,
    required this.total,
    required this.speed,
  });

  final String status;
  final int downloaded;
  final int total;
  final int speed;

  bool get isDone => status == 'done';
  bool get isRunning =>
      status == 'running' || status == 'ready' || status == 'wait';
  bool get isPaused => status == 'pause';
  bool get isError => status == 'error';
}

/// Gopeed Go 内核：由原生 AAR/DLL 在 127.0.0.1 启动 REST 服务，
/// Flutter 只负责任务编排和 UI，不再自己实现分片内核。
class GopeedEngine {
  GopeedEngine({MethodChannel? channel, Dio? dio})
    : _channel = channel ?? const MethodChannel('yunx/gopeed'),
      _dio = dio ?? Dio();

  static const _startTimeout = Duration(seconds: 20);

  final MethodChannel _channel;
  final Dio _dio;
  int? get port => _port;
  int? _port;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    final support = await getApplicationSupportDirectory();
    final temp = await getTemporaryDirectory();
    final storage = Directory('${support.path}/gopeed');
    final tempDir = Directory('${temp.path}/gopeed');
    await storage.create(recursive: true);
    await tempDir.create(recursive: true);
    final token = _randomToken();
    final config = jsonEncode({
      'network': 'tcp',
      'address': '127.0.0.1:0',
      'storage': 'bolt',
      'storageDir': storage.path,
      'tempDir': tempDir.path,
      'refreshInterval': 500,
      'apiEnable': true,
      'mcpEnable': false,
      'apiToken': token,
    });
    final int port;
    if (Platform.isWindows) {
      port = _startWindows(config);
    } else {
      port =
          await _channel
              .invokeMethod<int>('start', {'config': config})
              .timeout(_startTimeout) ??
          0;
    }
    if (port <= 0) {
      throw GopeedException('Gopeed 内核启动失败');
    }
    _port = port;
    _dio.options = BaseOptions(
      baseUrl: 'http://127.0.0.1:$port/api/v1',
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'X-Api-Token': token},
      responseType: ResponseType.json,
    );
    _started = true;
  }

  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    _port = null;
    try {
      if (Platform.isWindows) {
        _stopWindows();
      } else {
        await _channel.invokeMethod<void>('stop');
      }
    } catch (_) {
      // 应用退出阶段不再抛出，避免阻塞 dispose
    }
  }

  static Map<String, Object?> taskPayload({
    required String url,
    required String fileName,
    required String downloadDir,
    required Map<String, String> headers,
    int chunks = 8,
  }) {
    return {
      'req': {
        'url': url,
        if (headers.isNotEmpty) 'extra': {'header': headers},
      },
      'opts': {
        'name': fileName,
        'path': downloadDir,
        'skipAutoCategorize': true,
        'extra': {'connections': chunks.clamp(1, 512)},
      },
    };
  }

  Future<String> createTask({
    required String url,
    required String fileName,
    required String downloadDir,
    required Map<String, String> headers,
    int chunks = 8,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/tasks',
      data: taskPayload(
        url: url,
        fileName: fileName,
        downloadDir: downloadDir,
        headers: headers,
        chunks: chunks,
      ),
    );
    final data = _unwrap(response.data);
    if (data is! String || data.isEmpty) {
      throw GopeedException('Gopeed 未返回任务 ID');
    }
    return data;
  }

  Future<GopeedTaskStatus> taskStatus(String id) async {
    final response = await _dio.get<Map<String, dynamic>>('/tasks/$id/status');
    final data = _unwrap(response.data);
    if (data is! Map) throw GopeedException('Gopeed 任务状态格式异常');
    return GopeedTaskStatus(
      status: '${data['status'] ?? ''}',
      downloaded: _asInt(data['downloaded']),
      total: _asInt(data['total']),
      speed: _asInt(data['speed']),
    );
  }

  Future<void> pause(String id) => _put('/tasks/$id/pause');
  Future<void> resume(String id) => _put('/tasks/$id/continue');

  Future<void> remove(String id) async {
    await _dio.delete<Map<String, dynamic>>(
      '/tasks/$id',
      queryParameters: {'force': true},
    );
  }

  Future<List<Map<String, dynamic>>> tasks() async {
    final response = await _dio.get<Map<String, dynamic>>('/tasks');
    final data = _unwrap(response.data);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _put(String path) async {
    final response = await _dio.put<Map<String, dynamic>>(path);
    final data = _unwrap(response.data);
    if (data != null && data is Map && data['error'] != null) {
      throw GopeedException('${data['error']}');
    }
  }

  dynamic _unwrap(dynamic body) {
    if (body is! Map) throw GopeedException('Gopeed 响应格式异常');
    final code = _asInt(body['code']);
    if (code != 0) {
      throw GopeedException('${body['msg'] ?? 'Gopeed 请求失败'}');
    }
    return body['data'];
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  static String _randomToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return bytes.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
  }

  static DynamicLibrary? _lib;
  static _GopeedStartDart? _startNative;
  static _GopeedStopNative? _stopNative;
  static _GopeedLastErrorNative? _lastErrorNative;
  static _GopeedFreeNative? _freeNative;

  static void _ensureWindowsBindings() {
    if (_lib != null) return;
    final lib = DynamicLibrary.open('libgopeed.dll');
    _lib = lib;
    _startNative = lib.lookupFunction<_GopeedStartC, _GopeedStartDart>(
      'GopeedStart',
    );
    _stopNative = lib.lookupFunction<Void Function(), void Function()>(
      'GopeedStop',
    );
    _lastErrorNative = lib
        .lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
          'GopeedLastError',
        );
    _freeNative = lib
        .lookupFunction<
          Void Function(Pointer<Utf8>),
          void Function(Pointer<Utf8>)
        >('GopeedFree');
  }

  static int _startWindows(String config) {
    _ensureWindowsBindings();
    final pointer = config.toNativeUtf8();
    try {
      final port = _startNative!(pointer);
      if (port <= 0) {
        final errPtr = _lastErrorNative!();
        final err = errPtr.toDartString();
        _freeNative!(errPtr);
        throw GopeedException(err.isEmpty ? 'Gopeed 内核启动失败' : err);
      }
      return port;
    } finally {
      calloc.free(pointer);
    }
  }

  static void _stopWindows() {
    _ensureWindowsBindings();
    _stopNative!();
  }
}

typedef _GopeedStartC = Int32 Function(Pointer<Utf8>);
typedef _GopeedStartDart = int Function(Pointer<Utf8>);
typedef _GopeedStopNative = void Function();
typedef _GopeedLastErrorNative = Pointer<Utf8> Function();
typedef _GopeedFreeNative = void Function(Pointer<Utf8>);
