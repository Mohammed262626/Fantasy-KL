import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Installed app metadata (versionName / versionCode on Android).
final appInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

/// `1.1.0 (5)`
String appVersionLabel(PackageInfo info) =>
    '${info.version} (${info.buildNumber})';