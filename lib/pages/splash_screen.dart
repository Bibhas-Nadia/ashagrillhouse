import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../db_helper.dart';
import '../main.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const String _defaultLogoAsset = 'assets/images/logo.png';
  static const String _defaultShopName = 'Asha Grill House';

  Timer? _navTimer;
  File? _appLogoFile;
  String _shopName = _defaultShopName;
  bool _isReady = false;

  @override
  void initState() {
    super.initState();
    _loadBranding();

    // CONTROL TIME HERE
    _navTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => MainScreen()),
      );
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadBranding() async {
    try {
      final settings = await DBHelper.getAppSettings();
      final savedName = settings['shopName']?.toString().trim() ?? '';
      final savedLogoPath = settings['appLogo']?.toString().trim() ?? '';

      File? logoFile;
      if (savedLogoPath.isNotEmpty) {
        final candidate = File(savedLogoPath);
        if (await candidate.exists()) {
          logoFile = candidate;
        }
      }

      if (!mounted) return;
      setState(() {
        _shopName = savedName.isNotEmpty ? savedName : _defaultShopName;
        _appLogoFile = logoFile;
        _isReady = true;
      });
    } catch (e) {
      debugPrint('Error loading splash branding: $e');
      if (!mounted) return;
      setState(() {
        _isReady = true;
      });
    }
  }

  Widget _buildAssetLogo() {
    return Image.asset(
      _defaultLogoAsset,
      width: 240,
      height: 100,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(
        Icons.storefront_rounded,
        size: 72,
        color: Colors.deepOrange,
      ),
    );
  }

  Widget _buildWideLogo() {
    if (_appLogoFile != null) {
      return Image.file(
        _appLogoFile!,
        width: 240,
        height: 100,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildAssetLogo(),
      );
    }
    return _buildAssetLogo();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: AnimatedOpacity(
          opacity: _isReady ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 250),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 280,
                    maxHeight: 110,
                  ),
                  child: _buildWideLogo(),
                ),
                const SizedBox(height: 20),
                Text(
                  _shopName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
