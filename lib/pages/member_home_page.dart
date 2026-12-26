import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_updater.dart';
import '../db_helper.dart';
import 'backup_status_page.dart';
import 'documentation_page.dart';
import 'geometry_calculator_page.dart';
import 'measurement_page.dart';
import 'payment_page.dart';
import 'role_selection_page.dart';

// ============================================================================
// 🧑‍🔧 MEMBER MAIN SCREEN (HOME + MEASUREMENT TABS ONLY)
// ============================================================================
class MemberMainScreen extends StatefulWidget {
  const MemberMainScreen({Key? key}) : super(key: key);

  @override
  State<MemberMainScreen> createState() => _MemberMainScreenState();
}

class _MemberMainScreenState extends State<MemberMainScreen> {
  int _index = 0;
  DateTime? _currentBackPressTime;

  final List<Widget> _pages = [
    const MemberHomePage(),
    MeasurementPage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdater.checkForUpdate(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) {
        if (didPop) return;

        DateTime now = DateTime.now();
        if (_currentBackPressTime == null ||
          now.difference(_currentBackPressTime!) >
          const Duration(seconds: 2)) {
          _currentBackPressTime = now;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text("Press back again to close app"),
            backgroundColor: Colors.black87,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
          } else {
            SystemNavigator.pop();
          }
      },
      child: Scaffold(
        body: _pages[_index],
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child: BottomNavigationBar(
            currentIndex: _index,
            elevation: 0,
            backgroundColor: Colors.white,
            selectedItemColor: Colors.deepOrange,
            unselectedItemColor: Colors.grey,
            selectedFontSize: 18.0,
            unselectedFontSize: 16.0,
            type: BottomNavigationBarType.fixed,
            onTap: (i) => setState(() => _index = i),
            items: [
              _buildNavItem('assets/images/home.png', 'হোম'),
              _buildNavItem('assets/images/maf.png', 'মাপ'),
            ],
          ),
        ),
      ),
    );
  }

  BottomNavigationBarItem _buildNavItem(String imagePath, String label) {
    return BottomNavigationBarItem(
      icon: Container(
        margin: const EdgeInsets.only(bottom: 1),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Image.asset(imagePath, width: 38, height: 38),
      ),
      activeIcon: Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Image.asset(imagePath, width: 45, height: 45),
      ),
      label: label,
    );
  }
}

// ============================================================================
// 🏠 MEMBER HOME PAGE (PAYMENT QR + PROFILE CARD + LIMITED DRAWER)
// ============================================================================
class MemberHomePage extends StatefulWidget {
  const MemberHomePage({Key? key}) : super(key: key);

  @override
  State<MemberHomePage> createState() => _MemberHomePageState();
}

class _MemberHomePageState extends State<MemberHomePage> {
  Map<String, dynamic> _appSettings = {};

  @override
  void initState() {
    super.initState();
    _loadAppSettings();
  }

  Future<void> _loadAppSettings() async {
    try {
      final settings = await DBHelper.getAppSettings();
      if (!mounted) return;
      setState(() => _appSettings = settings);
    } catch (e) {
      debugPrint('Error loading settings on MemberHomePage: $e');
    }
  }

  String _setting(String key, String fallback) {
    final val = _appSettings[key]?.toString().trim() ?? '';
    return val.isNotEmpty ? val : fallback;
  }

  File? _savedImageFile(String key) {
    final path = _appSettings[key]?.toString().trim() ?? '';
    if (path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
  }

  @override
  Widget build(BuildContext context) {
    final String shopName = _setting('shopName', 'Asha Grill House');
    final File? appIconFile = _savedImageFile('appIcon');
    final File? ownerPhotoFile = _savedImageFile('ownerPhoto');

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (appIconFile != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.file(
                  appIconFile,
                  width: 28,
                  height: 28,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                shopName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            Builder(
              builder: (context) {
                return Padding(
                  padding: const EdgeInsets.only(right: 16.0),
                  child: GestureDetector(
                    onTap: () => Scaffold.of(context).openDrawer(),
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.white24,
                      backgroundImage: ownerPhotoFile != null
                      ? FileImage(ownerPhotoFile) as ImageProvider
                      : const AssetImage('assets/images/admin.png'),
                    ),
                  ),
                );
              },
            ),
          ],
      ),
      drawer: _buildMemberDrawer(context),
      body: const SafeArea(
        child: PaymentPage(),
      ),
    );
  }

  Widget _buildMemberDrawer(BuildContext context) {
    final String shopName = _setting('shopName', 'Asha Grill House');
    final File? appLogoFile = _savedImageFile('appLogo');
    final File? appBannerFile = _savedImageFile('appBanner');

    return Drawer(
      backgroundColor: const Color(0xFFF8FAFC),
      child: Column(
        children: [
          // Header (Banner + Wide Logo)
          Container(
            width: double.infinity,
            padding:
            const EdgeInsets.only(top: 60, bottom: 28, left: 20, right: 20),
            decoration: BoxDecoration(
              gradient: appBannerFile == null
              ? LinearGradient(
                colors: [
                  Colors.deepOrange.shade400,
                  Colors.deepOrange.shade800,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
              : null,
              image: appBannerFile != null
              ? DecorationImage(
                image: FileImage(appBannerFile),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  Colors.black.withOpacity(0.32),
                  BlendMode.darken,
                ),
              )
              : null,
            ),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.95),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: appLogoFile != null
                ? Image.file(
                  appLogoFile,
                  width: double.infinity,
                  height: 76,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => _buildLogoFallback(),
                )
                : Image.asset(
                  'assets/images/logo.png',
                  width: double.infinity,
                  height: 76,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => _buildLogoFallback(),
                ),
              ),
            ),
          ),

          // Restricted Drawer Body
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              physics: const BouncingScrollPhysics(),
              children: [
                _buildIntroCard(),

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                  child: Text(
                    "MENU",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),

                _buildDrawerItem(
                  context,
                  icon: Icons.calculate_rounded,
                  title: "Geometry Calculation",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const GeometryCalculatorPage(),
                    ),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.cloud_sync_rounded,
                  title: "Backup Status",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const BackupStatusPage(),
                    ),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.description_rounded,
                  title: "Documentation",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DocumentationPage(),
                    ),
                  ),
                ),

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(color: Color(0xFFE2E8F0), thickness: 1.5),
                ),

                // SWITCH TO OWNER ACCOUNT
                _buildDrawerItem(
                  context,
                  icon: Icons.admin_panel_settings_rounded,
                  title: "Switch to Owner Account",
                  iconColor: Colors.indigo,
                  textColor: Colors.indigo.shade800,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OwnerVerifyPage(
                          shopName: shopName,
                          appLogoFile: appLogoFile,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // Footer
          Padding(
            padding: const EdgeInsets.only(bottom: 24.0, top: 8.0),
            child: Text(
              "App Version 3.4.0",
              style: TextStyle(
                color: Colors.grey.shade500,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoFallback() {
    return const SizedBox(
      width: double.infinity,
      height: 60,
      child: Center(
        child: Icon(Icons.handyman_rounded, size: 40, color: Colors.deepOrange),
      ),
    );
  }

  Widget _buildIntroCard() {
    final String shopName =
    _setting('shopName', 'Asha Grill House').toUpperCase();
    final String ownerName = _setting('ownerName', 'Biggyan Das');
    final String shortDescription =
    _setting('shortDescription', 'Expert Craftsmanship Since 2015');
    final String shopPhone = _setting('shopPhone', '9932134803');
    final String shopAddress = _setting('shopAddress', '');
    final String shopDescription = _setting(
      'shopDescription',
      'এখানে শাটার, গ্রিল, উইন্ডো, কলপসিবল গেট, ষ্টীল এর যাবতীয় কাজ সুদক্ষ কারীগর দ্বারা করা হয় এবং অর্ডার অনুযায়ী সাপ্লাই করা হয়।',
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8, top: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.deepOrange.shade100, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.deepOrange.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            shopName,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Colors.deepOrange,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            shortDescription,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
              fontStyle: FontStyle.italic,
            ),
          ),
          const Divider(height: 24, thickness: 1, color: Color(0xFFF1F5F9)),
          Row(
            children: [
              Icon(Icons.person, size: 16, color: Colors.deepOrange.shade300),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ownerName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.phone, size: 16, color: Colors.deepOrange.shade300),
              const SizedBox(width: 6),
              Text(
                shopPhone,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          if (shopAddress.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.location_on,
                  size: 16,
                  color: Colors.deepOrange.shade300,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    shopAddress,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF334155),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(
            shopDescription,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF475569),
              height: 1.4,
            ),
            textAlign: TextAlign.justify,
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(
    BuildContext context, {
      required IconData icon,
      required String title,
      required VoidCallback onTap,
      Color? iconColor,
      Color? textColor,
    }) {
    final Color activeIconColor = iconColor ?? Colors.deepOrange;
    final Color activeTextColor = textColor ?? const Color(0xFF0F172A);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          splashColor: activeIconColor.withOpacity(0.1),
          highlightColor: activeIconColor.withOpacity(0.05),
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.02),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: activeIconColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: activeIconColor, size: 22),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: activeTextColor,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.grey.shade400,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    }
}
