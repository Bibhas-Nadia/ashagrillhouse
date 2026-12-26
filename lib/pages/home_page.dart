import 'dart:io';
import 'package:flutter/material.dart';

import '../db_helper.dart';
import 'app_settings_page.dart';
import 'view_report.dart';
import 'dismantle_page.dart';
import 'import_page.dart';
import 'export_page.dart';
import 'payment_page.dart';
import 'backup_status_page.dart';
import 'order_page.dart';
//import 'journey_page.dart';
import 'configaration.dart';
import 'documentation_page.dart';
import 'transaction_history_page.dart';
import 'database_studio.dart';
import 'geometry_calculator_page.dart';
import 'customer_feedback_page.dart';
import 'member_home_page.dart';
import 'role_selection_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  JsonMap _appSettings = {};
  int _settingsVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadAppSettings();
  }

  Future<void> _loadAppSettings() async {
    final settings = await DBHelper.getAppSettings();
    if (!mounted) return;
    setState(() {
      _appSettings = settings;
      _settingsVersion++;
    });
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

  Future<void> _openAppSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AppSettingsPage()),
    );
    if (mounted) {
      await _loadAppSettings();
    }
  }

  Future<void> _confirmSwitchToMember() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.switch_account_rounded, color: Colors.indigo),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Switch to Member Account?',
                  style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: const Text(
            'If you switch to the Member account, you will need to enter the Owner password again to return to the Owner account.\n\nDo you want to continue?',
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: Color(0xFF334155),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(
                  color: Colors.grey,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Switch to Member',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      await RoleAuthHelper.setRoleMember();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MemberMainScreen()),
        (route) => false,
      );
    }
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
            // Owner's Image at the top right (custom saved photo or default asset)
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
      drawer: _buildModernDrawer(context),
      body: SafeArea(
        child: PaymentPage(refreshToken: _settingsVersion),
      ),
    );
  }

  // Completely Redesigned Modern Drawer
  Widget _buildModernDrawer(BuildContext context) {
    final File? appLogoFile = _savedImageFile('appLogo');
    final File? appBannerFile = _savedImageFile('appBanner');

    return Drawer(
      backgroundColor: const Color(0xFFF8FAFC),
      child: Column(
        children: [
          // Unified Drawer Header (Banner Background + Wide Logo)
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
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                      errorBuilder: (context, error, stackTrace) {
                        return _buildLogoFallback();
                      },
                    )
                    : Image.asset(
                      'assets/images/logo.png',
                      width: double.infinity,
                      height: 76,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return _buildLogoFallback();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Drawer List Items & Introduction
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              physics: const BouncingScrollPhysics(),
              children: [
                // Business Introduction Card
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
                  icon: Icons.bar_chart_rounded,
                  title: "Report",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ViewReport()),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.receipt_long,
                  title: "Credit History",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => TransactionHistoryPage()),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.list_alt_rounded,
                  title: "Order Page",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const OrderPage()),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.list_alt_rounded,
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
                  icon: Icons.star_rate_rounded,
                  title: "Customer Feedback",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CustomerFeedbackPage(),
                    ),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.file_download_rounded,
                  title: "Import Data",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ImportPage()),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.ios_share_rounded,
                  title: "Export Data",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ExportPage()),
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
                  icon: Icons.tune_rounded,
                  title: "App Settings",
                  onTap: _openAppSettings,
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.display_settings,
                  title: "Configuration",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ConfigarationPage()),
                  ),
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.description,
                  title: "Documentation",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => DocumentationPage()),
                  ),
                ),

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(color: Color(0xFFE2E8F0), thickness: 1.5),
                ),

                // SWITCH TO MEMBER ACCOUNT
                _buildDrawerItem(
                  context,
                  icon: Icons.switch_account_rounded,
                  title: "Switch to Member Account",
                  iconColor: Colors.indigo,
                  textColor: Colors.indigo.shade800,
                  onTap: _confirmSwitchToMember,
                ),

                // DATABASE STUDIO
                _buildDrawerItem(
                  context,
                  icon: Icons.storage_rounded,
                  title: "Database Studio",
                  iconColor: Colors.orange,
                  textColor: Colors.orange.shade800,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => DbStudioPage()),
                  ),
                ),

                // FACTORY RESET
                _buildDrawerItem(
                  context,
                  icon: Icons.delete_forever_rounded,
                  title: "Factory Reset",
                  iconColor: Colors.redAccent,
                  textColor: Colors.redAccent,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => DismantlePage()),
                  ),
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

  // Helper method for the Shortened Introduction Card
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

  // Helper method to build large, easy-to-touch list items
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
            Navigator.pop(context); // Close the drawer first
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
