import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ota_update/ota_update.dart';
import 'package:device_info_plus/device_info_plus.dart';

class AppUpdater {
  static const String jsonUrl =
  "https://ashagrillhouse.github.io/site/app/update.json";

  static Future<void> checkForUpdate(BuildContext context) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    PackageInfo packageInfo = await PackageInfo.fromPlatform();

    // 1. Get current version as a raw String (e.g., "3.0.0")
    String currentVersion =
    packageInfo.version.replaceAll(RegExp(r'[^0-9.]'), '');

    // Load offline saved states
    String savedTargetVersion = prefs.getString('target_version_str') ?? "0.0.0";
    String savedApkUrl = prefs.getString('apk_url') ?? "";
    String savedUpdateText =
    prefs.getString('update_text') ?? "New Update Available!";
    String savedDeadlineStr = prefs.getString('deadline_str') ?? "";

    // 2. Try to fetch fresh data from GitHub Pages (cache-busted)
    try {
      final freshUrl =
      "$jsonUrl?t=${DateTime.now().millisecondsSinceEpoch}";
    final response = await http
    .get(Uri.parse(freshUrl))
    .timeout(const Duration(seconds: 12));

    if (response.statusCode == 200) {
      var data = jsonDecode(response.body);

      String newVersion = (data['version'] ?? '').toString().trim();
      String updateText =
      (data['update'] ?? 'New Update Available!').toString();
      String deadlineStr = (data['deadline'] ?? '').toString();

      if (_isNewVersionGreater(newVersion, currentVersion)) {
        bool is64Bit = true;
        if (Platform.isAndroid) {
          DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
          AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
          is64Bit = androidInfo.supported64BitAbis.isNotEmpty;
        }

        final String url64 = (data['apk_url_64'] ?? '').toString().trim();
        final String url32 = (data['apk_url_32'] ?? '').toString().trim();
        final String fallbackUrl = (data['apk_url'] ?? '').toString().trim();

        String apkUrl = is64Bit
        ? (url64.isNotEmpty ? url64 : fallbackUrl)
        : (url32.isNotEmpty ? url32 : (url64.isNotEmpty ? url64 : fallbackUrl));

        // Save requirement to persistent memory (Offline support)
        await prefs.setString('target_version_str', newVersion);
        await prefs.setString('apk_url', apkUrl);
        await prefs.setString('update_text', updateText);
        await prefs.setString('deadline_str', deadlineStr);

        // Update local variables for immediate display
        savedTargetVersion = newVersion;
        savedApkUrl = apkUrl;
        savedUpdateText = updateText;
        savedDeadlineStr = deadlineStr;
      } else {
        await _clearUpdateData(prefs);
        return;
      }
    }
    } catch (e) {
      debugPrint("Update check failed. Using offline saved state. Error: $e");
    }

    // 3. Display logic (Works both online & offline)
    if (_isNewVersionGreater(savedTargetVersion, currentVersion) &&
      savedApkUrl.isNotEmpty) {
      DateTime? deadlineDate = _parseDeadline(savedDeadlineStr);
    bool isForceUpdate =
    deadlineDate != null ? DateTime.now().isAfter(deadlineDate) : false;

    if (context.mounted) {
      _showUpdateDialog(
        context,
        savedTargetVersion,
        savedUpdateText,
        savedApkUrl,
        savedDeadlineStr,
        isForceUpdate,
      );
    }
      } else if (!_isNewVersionGreater(savedTargetVersion, currentVersion)) {
        await _clearUpdateData(prefs);
      }
  }

  // Returns true if newVersion > currentVersion (e.g., "3.0.1" > "3.0.0")
  static bool _isNewVersionGreater(String newVersion, String currentVersion) {
    List<int> newV =
    newVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    List<int> currV =
    currentVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    while (newV.length < 3) newV.add(0);
    while (currV.length < 3) currV.add(0);

    for (int i = 0; i < 3; i++) {
      if (newV[i] > currV[i]) return true;
      if (newV[i] < currV[i]) return false;
    }
    return false;
  }

  // Parses "26/08/26 09:50pm" into a Dart DateTime object
  static DateTime? _parseDeadline(String deadlineStr) {
    try {
      final parts = deadlineStr.trim().split(' ');
      if (parts.length < 2) return null;

      final dateParts = parts[0].split('/');
      int day = int.parse(dateParts[0]);
      int month = int.parse(dateParts[1]);
      int year = int.parse(dateParts[2]);
      if (year < 100) year += 2000;

      String timeStr = parts[1].toLowerCase();
      bool isPm = timeStr.contains('pm');
      bool isAm = timeStr.contains('am');
      timeStr = timeStr.replaceAll('am', '').replaceAll('pm', '');

      final timeParts = timeStr.split(':');
      int hour = int.parse(timeParts[0]);
      int minute = int.parse(timeParts[1]);

      if (isPm && hour < 12) hour += 12;
      if (isAm && hour == 12) hour = 0;

      return DateTime(year, month, day, hour, minute);
    } catch (e) {
      debugPrint("Error parsing deadline date: $e");
      return null;
    }
  }

  static Future<void> _clearUpdateData(SharedPreferences prefs) async {
    await prefs.remove('target_version_str');
    await prefs.remove('target_version');
    await prefs.remove('apk_url');
    await prefs.remove('update_text');
    await prefs.remove('deadline_str');
  }

  static void _showUpdateDialog(
    BuildContext context,
    String targetVersion,
    String updateText,
    String apkUrl,
    String deadlineStr,
    bool isForceUpdate,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return PopScope(
          canPop: !isForceUpdate,
          child: _UpdateDialogWidget(
            targetVersion: targetVersion,
            changelog: updateText,
            apkUrl: apkUrl,
            deadlineStr: deadlineStr,
            isForceUpdate: isForceUpdate,
          ),
        );
      },
    );
  }
}

class _UpdateDialogWidget extends StatefulWidget {
  final String targetVersion;
  final String changelog;
  final String apkUrl;
  final String deadlineStr;
  final bool isForceUpdate;

  const _UpdateDialogWidget({
    required this.targetVersion,
    required this.changelog,
    required this.apkUrl,
    required this.deadlineStr,
    required this.isForceUpdate,
  });

  @override
  State<_UpdateDialogWidget> createState() => _UpdateDialogWidgetState();
}

class _UpdateDialogWidgetState extends State<_UpdateDialogWidget> {
  String _statusMessage = "";
  double _progress = 0.0;
  bool _isDownloading = false;
  StreamSubscription<OtaEvent>? _otaSubscription;

  @override
  void initState() {
    super.initState();
    _statusMessage = widget.isForceUpdate
    ? "Deadline passed! Update required to continue."
    : "Deadline: ${widget.deadlineStr}";
  }

  @override
  void dispose() {
    _otaSubscription?.cancel();
    super.dispose();
  }

  /// Checks the first 4 bytes of the URL before downloading to catch 404s,
  /// HTML webpages (like GitHub blob or Google Drive pages), or broken files.
  Future<String?> _validateApkUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) {
      return "Invalid APK URL in update.json.";
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', uri);
      request.headers['Range'] = 'bytes=0-3';

      final streamed =
      await client.send(request).timeout(const Duration(seconds: 15));

      if (streamed.statusCode != 200 && streamed.statusCode != 206) {
        return "APK link error (HTTP ${streamed.statusCode}). Check update.json.";
      }

      final contentType =
      (streamed.headers['content-type'] ?? '').toLowerCase();
      if (contentType.contains('text/html')) {
        return "Wrong APK link: URL returns a webpage (HTML), not a direct .apk file.";
      }

      // Every valid .apk is a ZIP archive starting with 'PK' (0x50, 0x4B)
      final headerBytes = <int>[];
      await for (final chunk
      in streamed.stream.timeout(const Duration(seconds: 10))) {
        headerBytes.addAll(chunk);
        if (headerBytes.length >= 2) break;
      }

      if (headerBytes.length < 2 ||
        headerBytes[0] != 0x50 ||
        headerBytes[1] != 0x4B) {
        return "File at URL is not a valid APK binary. Re-upload or fix the direct link.";
        }

        return null;
    } catch (e) {
      return "Could not verify APK link: $e";
    } finally {
      client.close();
    }
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _statusMessage = "Verifying update file...";
      _progress = 0.0;
    });

    // 1. Pre-flight check so bad links fail with a clear reason
    final validationError = await _validateApkUrl(widget.apkUrl);
    if (!mounted) return;

    if (validationError != null) {
      setState(() {
        _statusMessage = validationError;
        _isDownloading = false;
      });
      return;
    }

    setState(() {
      _statusMessage = "Starting Download...";
      _progress = 0.0;
    });

    // 2. Use a unique filename to avoid collisions with old/corrupted APKs
    final safeVersion =
    widget.targetVersion.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final fileName =
    'app_update_${safeVersion}_${DateTime.now().millisecondsSinceEpoch}.apk';

    try {
      await _otaSubscription?.cancel();
      _otaSubscription = OtaUpdate()
      .execute(
        widget.apkUrl.trim(),
        destinationFilename: fileName,
      )
      .listen(
        (OtaEvent event) {
          if (!mounted) return;
          setState(() {
            if (event.status == OtaStatus.DOWNLOADING) {
              final pct = double.tryParse(event.value ?? "0") ?? 0.0;
              _progress = (pct / 100.0).clamp(0.0, 1.0);
              _statusMessage = "Downloading... ${pct.toStringAsFixed(0)}%";
            } else if (event.status == OtaStatus.INSTALLING) {
              _statusMessage = "Opening Installer...";
              _progress = 1.0;
              _isDownloading = false;
            } else {
              final detail =
              (event.value != null && event.value!.isNotEmpty)
              ? " (${event.value})"
              : "";
              _statusMessage = "Failed: ${event.status.name}$detail";
              _isDownloading = false;
            }
          });
        },
        onError: (Object error) {
          if (!mounted) return;
          setState(() {
            _statusMessage = "Download error: $error";
            _isDownloading = false;
          });
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = "Download Failed: $e";
        _isDownloading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        widget.isForceUpdate ? "🚨 Mandatory Update" : "⚠️ Update Available",
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.deepOrange,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.changelog, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          Text(
            _statusMessage,
            style: TextStyle(
              color: widget.isForceUpdate
              ? Colors.red.shade700
              : Colors.deepOrange.shade700,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 10),
          if (_isDownloading)
            LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              backgroundColor: Colors.grey.shade300,
              color: Colors.deepOrange,
              minHeight: 8,
            ),
        ],
      ),
      actions: [
        if (!widget.isForceUpdate && !_isDownloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              "Skip for now",
              style: TextStyle(color: Colors.grey, fontSize: 16),
            ),
          ),
          if (!_isDownloading)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                  padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onPressed: _startDownload,
              child: const Text(
                "Download & Install",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
      ],
    );
  }
}
