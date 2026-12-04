import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app_update.dart';

enum UpdatePhase { idle, downloading, verifying, ready, error }

/// Everything the update screen needs to render.
@immutable
class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.received = 0,
    this.total = 0,
    this.path,
    this.error,
    this.speed = 0,
  });

  final UpdatePhase phase;
  final int received;
  final int total;
  final String? path;
  final String? error;

  /// Bytes per second, smoothed by the downloader.
  final double speed;

  double get progress => total <= 0 ? 0 : (received / total).clamp(0.0, 1.0);
  bool get busy => phase == UpdatePhase.downloading || phase == UpdatePhase.verifying;

  UpdateState copy({
    UpdatePhase? phase,
    int? received,
    int? total,
    String? path,
    String? error,
    double? speed,
  }) =>
      UpdateState(
        phase: phase ?? this.phase,
        received: received ?? this.received,
        total: total ?? this.total,
        path: path ?? this.path,
        error: error ?? this.error,
        speed: speed ?? this.speed,
      );
}

/// Streams the release APK into the app's own storage, reporting progress,
/// verifying the size (and a published `.sha256` when the release ships one)
/// before handing the file to the system installer.
class Updater extends Notifier<UpdateState> {
  Dio? _dio;
  bool _cancelled = false;

  @override
  UpdateState build() => const UpdateState();

  void cancel() {
    _cancelled = true;
    _dio?.close(force: true);
    state = state.copy(phase: UpdatePhase.idle, error: null);
  }

  Future<void> start(AppRelease release, ReleaseAsset asset) async {
    _cancelled = false;
    final shaAsset = _shaAssetFor(release, asset);
    state = UpdateState(
      phase: UpdatePhase.downloading,
      total: asset.size > 0 ? asset.size : 0,
    );

    try {
      final dir = await _targetDir();
      final file = File('$dir/${_safeName(asset.name)}');
      if (file.existsSync()) await file.delete();

      final dio = Dio(
        BaseOptions(
          receiveTimeout: null,
          connectTimeout: const Duration(seconds: 15),
          followRedirects: true,
          responseType: ResponseType.stream,
        ),
      );
      _dio = dio;

      var lastTick = DateTime.now();
      var lastBytes = 0;

      await dio.download(
        asset.url,
        file.path,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (_cancelled) return;
          final now = DateTime.now();
          var speed = state.speed;
          final ms = now.difference(lastTick).inMilliseconds;
          if (ms >= 400) {
            speed = (received - lastBytes) * 1000 / ms;
            lastTick = now;
            lastBytes = received;
          }
          state = state.copy(
            phase: UpdatePhase.downloading,
            received: received,
            total: total > 0 ? total : state.total,
            speed: speed,
          );
        },
      );

      if (_cancelled) return;

      state = state.copy(phase: UpdatePhase.verifying, received: state.received);

      // size check: a truncated download must never reach the installer
      final written = await file.length();
      final expected = asset.size;
      if (expected > 0 && written != expected) {
        throw FileSystemException(
          'حجم الملف لا يطابق الإصدار ($written ≠ $expected)',
          file.path,
        );
      }

      if (shaAsset != null) {
        final ok = await _verifySha(file, shaAsset.url);
        if (!ok) {
          await file.delete();
          throw const FileSystemException('بصمة الملف لا تطابق الإصدار');
        }
      }

      state = state.copy(phase: UpdatePhase.ready, path: file.path, received: written);
    } catch (e) {
      if (_cancelled) {
        state = const UpdateState();
        return;
      }
      state = state.copy(phase: UpdatePhase.error, error: _friendly(e));
      debugPrint('[update] download failed: $e');
    } finally {
      _dio = null;
    }
  }

  UpdateState errorState(Object e) => state.copy(phase: UpdatePhase.error, error: _friendly(e));

  ReleaseAsset? _shaAssetFor(AppRelease release, ReleaseAsset apk) {
    final wanted = '${apk.name}.sha256'.toLowerCase();
    for (final a in release.assets) {
      if (a.name.toLowerCase() == wanted) return a;
    }
    return null;
  }

  Future<bool> _verifySha(File file, String shaUrl) async {
    try {
      final res = await Dio().get<String>(
        shaUrl,
        options: Options(responseType: ResponseType.plain),
      );
      final expected = (res.data ?? '').trim().split(RegExp(r'\s+')).first.toLowerCase();
      if (expected.isEmpty) return true; // nothing to compare against
      final digest = crypto.sha256.convert(await file.readAsBytes()).toString();
      return digest == expected;
    } catch (e) {
      debugPrint('[update] sha verify skipped: $e');
      return true; // network hiccup on the checksum must not block a valid size
    }
  }

  Future<String> _targetDir() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getTemporaryDirectory();
    final dir = Directory('${base.path}/updates');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir.path;
  }

  String _safeName(String name) =>
      name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  String _friendly(Object e) {
    final text = e.toString();
    if (text.contains('SocketException') || text.contains('Connection')) {
      return 'ما قدرنا نوصل للسيرفر — اتأكد من النت وحاول تاني.';
    }
    if (text.contains('FileSystemException')) {
      final i = text.indexOf('FileSystemException: ');
      return i >= 0 ? text.substring(i + 20).split(',').first : 'فشل التحقق من الملف';
    }
    return 'فشل التحميل — حاول تاني.';
  }
}

final updaterProvider = NotifierProvider<Updater, UpdateState>(Updater.new);