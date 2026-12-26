import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db_helper.dart';
import '../main.dart';
import 'member_home_page.dart';

// ============================================================================
// 🔐 ROLE PERSISTENCE & APP PASSWORD HELPER
// ============================================================================
class RoleAuthHelper {
  static const String _ownerVerifiedKey = 'is_owner_verified';
  static const String _savedRoleKey = 'saved_user_role'; // 'owner' | 'member'
  static const String defaultFallbackPassword = '123456';

  static const String roleOwner = 'owner';
  static const String roleMember = 'member';

  /// Returns 'owner', 'member', or '' (if no role chosen yet)
  static Future<String> getSavedRole() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final role = (prefs.getString(_savedRoleKey) ?? '').trim();
      if (role == roleOwner || role == roleMember) return role;

      // Backward compatibility if device was previously verified as Owner
      if (prefs.getBool(_ownerVerifiedKey) == true) {
        await prefs.setString(_savedRoleKey, roleOwner);
        return roleOwner;
      }
      return '';
    } catch (_) {
      return '';
    }
  }

  static Future<bool> isOwnerVerified() async {
    return (await getSavedRole()) == roleOwner;
  }

  static Future<void> setOwnerVerified(bool value) async {
    if (value) {
      await setRoleOwner();
    } else {
      await setRoleMember();
    }
  }

  static Future<void> setRoleOwner() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedRoleKey, roleOwner);
      await prefs.setBool(_ownerVerifiedKey, true);
    } catch (e) {
      debugPrint('Error saving owner role: $e');
    }
  }

  static Future<void> setRoleMember() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedRoleKey, roleMember);
      await prefs.setBool(_ownerVerifiedKey, false);
    } catch (e) {
      debugPrint('Error saving member role: $e');
    }
  }

  static String _cleanValue(dynamic raw) {
    final val = (raw ?? '').toString().trim();
    if (val.isEmpty || val.toLowerCase() == 'null') return '';
    return val;
  }

  /// Reads `appPassword` from the `config` table
  static Future<String> getStoredAppPassword() async {
    try {
      final saved = await DBHelper.getAppPassword();
      return _cleanValue(saved);
    } catch (e) {
      debugPrint('Error reading appPassword from config: $e');
      return '';
    }
  }
}

// ============================================================================
// 👥 RESPONSIVE ROLE SELECTION SCREEN (SMALL & LARGE SCREEN READY)
// ============================================================================
class RoleSelectionPage extends StatefulWidget {
  const RoleSelectionPage({Key? key}) : super(key: key);

  @override
  State<RoleSelectionPage> createState() => _RoleSelectionPageState();
}

class _RoleSelectionPageState extends State<RoleSelectionPage> {
  String _shopName = 'Asha Grill House';
  String _tagline = 'Expert Craftsmanship Since 2015';
  File? _appLogoFile;

  @override
  void initState() {
    super.initState();
    _loadBranding();
  }

  Future<void> _loadBranding() async {
    try {
      final settings = await DBHelper.getAppSettings();
      final name = settings['shopName']?.toString().trim() ?? '';
      final desc = settings['shortDescription']?.toString().trim() ?? '';
      final logoPath = settings['appLogo']?.toString().trim() ?? '';

      File? logoFile;
      if (logoPath.isNotEmpty) {
        final file = File(logoPath);
        if (await file.exists()) logoFile = file;
      }

      if (!mounted) return;
      setState(() {
        if (name.isNotEmpty) _shopName = name;
        if (desc.isNotEmpty) _tagline = desc;
        _appLogoFile = logoFile;
      });
    } catch (e) {
      debugPrint('Error loading branding: $e');
    }
  }

  void _openOwnerVerification() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OwnerVerifyPage(
          shopName: _shopName,
          appLogoFile: _appLogoFile,
        ),
      ),
    );
  }

  Future<void> _openMemberMode() async {
    await RoleAuthHelper.setRoleMember();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const MemberMainScreen()),
    );
  }

  Widget _buildLogo(double height) {
    Widget fallback() => Image.asset(
      'assets/images/logo.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(
        Icons.storefront_rounded,
        size: height * 0.85,
        color: Colors.deepOrange,
      ),
    );

    return _appLogoFile != null
    ? Image.file(
      _appLogoFile!,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => fallback(),
    )
    : fallback();
  }

  Widget _buildRoleCard({
    required bool isCompact,
    required IconData icon,
    required String title,
    required String badgeText,
    required String description,
    required List<String> tags,
    required List<Color> gradientColors,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    final double cardPad = isCompact ? 14 : 18;
    final double iconPad = isCompact ? 10 : 13;
    final double iconSize = isCompact ? 23 : 26;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 18 : 22),
        border: Border.all(color: accentColor.withOpacity(0.18), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(isCompact ? 18 : 22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(isCompact ? 18 : 22),
          splashColor: accentColor.withOpacity(0.08),
          child: Padding(
            padding: EdgeInsets.all(cardPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(iconPad),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(isCompact ? 14 : 16),
                        boxShadow: [
                          BoxShadow(
                            color: accentColor.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Icon(icon, color: Colors.white, size: iconSize),
                    ),
                    SizedBox(width: isCompact ? 12 : 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isCompact ? 16.5 : 18.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              badgeText,
                              style: TextStyle(
                                fontSize: isCompact ? 10.5 : 11,
                                fontWeight: FontWeight.w700,
                                color: accentColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: EdgeInsets.all(isCompact ? 6 : 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: isCompact ? 18 : 20,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: isCompact ? 9 : 12),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isCompact ? 12.2 : 13.2,
                    color: Colors.grey.shade600,
                    height: 1.35,
                  ),
                ),
                SizedBox(height: isCompact ? 9 : 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: tags
                  .map(
                    (tag) => Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 8 : 10,
                        vertical: isCompact ? 3.5 : 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: isCompact ? 10.5 : 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  )
                  .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFFFFF5EE),
              Color(0xFFF8FAFC),
              Color(0xFFF1F5F9),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bool isCompact =
              constraints.maxHeight < 680 || constraints.maxWidth < 360;
              final double hPad = isCompact ? 16 : 22;

              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: hPad,
                      vertical: isCompact ? 14 : 22,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Brand Header
                        Column(
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: isCompact ? 16 : 20,
                                vertical: isCompact ? 9 : 13,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(
                                  isCompact ? 18 : 22,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.deepOrange.withOpacity(0.1),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isCompact ? 175 : 210,
                                  maxHeight: isCompact ? 46 : 60,
                                ),
                                child: _buildLogo(isCompact ? 44 : 58),
                              ),
                            ),
                            SizedBox(height: isCompact ? 10 : 14),
                            Text(
                              _shopName,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: isCompact ? 20 : 23,
                                fontWeight: FontWeight.w900,
                                color: const Color(0xFF0F172A),
                                letterSpacing: 0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _tagline,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: isCompact ? 12 : 13.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: isCompact ? 14 : 22),

                        // Role Cards Section
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 4,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: Colors.deepOrange,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Choose Your Access Role',
                                  style: TextStyle(
                                    fontSize: isCompact ? 13.5 : 15,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF1E293B),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompact ? 10 : 14),

                            // OWNER CARD
                            _buildRoleCard(
                              isCompact: isCompact,
                              icon: Icons.admin_panel_settings_rounded,
                              title: 'Owner (Admin)',
                              badgeText: 'Password Required',
                              description:
                              'Full business control for accounts, expenses, reports, settings, and sync.',
                              tags: const [
                                'Full Access',
                                'Accounts',
                                'Expenses',
                                'Reports',
                              ],
                              gradientColors: [
                                Colors.deepOrange.shade400,
                                Colors.deepOrange.shade700,
                              ],
                              accentColor: Colors.deepOrange,
                              onTap: _openOwnerVerification,
                            ),

                            SizedBox(height: isCompact ? 12 : 16),

                            // MEMBER CARD
                            _buildRoleCard(
                              isCompact: isCompact,
                              icon: Icons.badge_rounded,
                              title: 'Member',
                              badgeText: 'Direct Access',
                              description:
                              'Quick access to payment QR, profile card, and customer measurements.',
                              tags: const [
                                'Payment QR',
                                'Profile Card',
                                'Measurements',
                              ],
                              gradientColors: [
                                Colors.indigoAccent.shade400,
                                Colors.indigo.shade700,
                              ],
                              accentColor: Colors.indigo,
                              onTap: _openMemberMode,
                            ),
                          ],
                        ),

                        SizedBox(height: isCompact ? 12 : 18),

                        // Footer
                        Text(
                          'App Version 3.4.0',
                          style: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 🔒 RESPONSIVE FULL-SCREEN OWNER PASSWORD VERIFICATION PAGE
// ============================================================================
class OwnerVerifyPage extends StatefulWidget {
  final String shopName;
  final File? appLogoFile;

  const OwnerVerifyPage({
    Key? key,
    this.shopName = 'Asha Grill House',
    this.appLogoFile,
  }) : super(key: key);

  @override
  State<OwnerVerifyPage> createState() => _OwnerVerifyPageState();
}

class _OwnerVerifyPageState extends State<OwnerVerifyPage> {
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocusNode = FocusNode();

  bool _obscureText = true;
  bool _isLoadingPassword = true;
  bool _isVerifying = false;
  String _storedAppPassword = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAppPassword();
  }

  Future<void> _loadAppPassword() async {
    final savedPassword = await RoleAuthHelper.getStoredAppPassword();
    if (!mounted) return;
    setState(() {
      _storedAppPassword = savedPassword;
      _isLoadingPassword = false;
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _verifyPassword() async {
    FocusScope.of(context).unfocus();
    final entered = _passwordController.text.trim();

    if (entered.isEmpty) {
      setState(() => _errorMessage = 'Please enter your Owner Password.');
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    // Always read the latest `appPassword` from the `config` table
    final expectedPassword = await RoleAuthHelper.getStoredAppPassword();
    final bool isFreshEmptyPassword = expectedPassword.isEmpty;

    final bool isValid = isFreshEmptyPassword
    ? entered == RoleAuthHelper.defaultFallbackPassword
    : entered == expectedPassword;

    if (!mounted) return;

    if (isValid) {
      await RoleAuthHelper.setRoleOwner();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const MainScreen(skipRoleCheck: true),
        ),
        (route) => false,
      );
    } else {
      setState(() {
        _isVerifying = false;
        _errorMessage = isFreshEmptyPassword
        ? 'No App Password is saved in database yet. Use default: ${RoleAuthHelper.defaultFallbackPassword}'
      : 'Incorrect password. Please check and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;
    final bool isCompact = screenHeight < 680;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            // Top Security Hero Header
            Container(
              width: double.infinity,
              padding: EdgeInsets.only(bottom: isCompact ? 22 : 30),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF0F172A),
                    Colors.deepOrange.shade900,
                    Colors.deepOrange.shade600,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(30),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.deepOrange.withOpacity(0.22),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withOpacity(0.14),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Owner Authentication',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: isCompact ? 8 : 14),
                    Container(
                      padding: EdgeInsets.all(isCompact ? 12 : 16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withOpacity(0.32),
                          width: 1.5,
                        ),
                      ),
                      child: Container(
                        padding: EdgeInsets.all(isCompact ? 12 : 15),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.lock_person_rounded,
                          size: isCompact ? 30 : 36,
                          color: Colors.deepOrange,
                        ),
                      ),
                    ),
                    SizedBox(height: isCompact ? 10 : 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        widget.shopName,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: isCompact ? 19 : 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Text(
                        'Verify your App Password once to unlock Owner mode on this device.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.84),
                          fontSize: isCompact ? 12 : 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Password Form Card
            Padding(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 16 : 22,
                isCompact ? 18 : 24,
                isCompact ? 16 : 22,
                24,
              ),
              child: _isLoadingPassword
              ? const Padding(
                padding: EdgeInsets.only(top: 32),
                child: Center(
                  child: CircularProgressIndicator(
                    color: Colors.deepOrange,
                  ),
                ),
              )
              : Container(
                padding: EdgeInsets.all(isCompact ? 18 : 22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Enter Owner Password',
                      style: TextStyle(
                        fontSize: isCompact ? 16 : 17,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _storedAppPassword.isEmpty
                      ? 'No App Password found in database yet. Enter default password (${RoleAuthHelper.defaultFallbackPassword}) to proceed.'
                    : 'Enter the App Password saved in your Configuration.',
                    style: TextStyle(
                      fontSize: isCompact ? 12.2 : 13,
                      color: Colors.grey.shade600,
                      height: 1.35,
                    ),
                    ),
                    SizedBox(height: isCompact ? 16 : 20),

                    TextField(
                      controller: _passwordController,
                      focusNode: _passwordFocusNode,
                      obscureText: _obscureText,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_errorMessage != null) {
                          setState(() => _errorMessage = null);
                        }
                      },
                      onSubmitted: (_) => _verifyPassword(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                      ),
                      decoration: InputDecoration(
                        hintText: 'App Password',
                        hintStyle: TextStyle(
                          letterSpacing: 0.2,
                          color: Colors.grey.shade400,
                          fontWeight: FontWeight.w500,
                        ),
                        prefixIcon: const Icon(
                          Icons.lock_rounded,
                          color: Colors.deepOrange,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureText
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                            color: Colors.grey.shade600,
                          ),
                          onPressed: () {
                            setState(() => _obscureText = !_obscureText);
                          },
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: EdgeInsets.symmetric(
                          vertical: isCompact ? 15 : 17,
                          horizontal: 16,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: _errorMessage != null
                            ? Colors.redAccent
                            : const Color(0xFFE2E8F0),
                            width: 1.4,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: _errorMessage != null
                            ? Colors.redAccent
                            : Colors.deepOrange,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.red.shade200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: Colors.red.shade700,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: Colors.red.shade800,
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    SizedBox(height: isCompact ? 18 : 22),

                    SizedBox(
                      width: double.infinity,
                      height: isCompact ? 48 : 52,
                      child: ElevatedButton(
                        onPressed: _isVerifying ? null : _verifyPassword,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.deepOrange,
                          foregroundColor: Colors.white,
                            elevation: 3,
                            shadowColor:
                            Colors.deepOrange.withOpacity(0.38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                        ),
                        child: _isVerifying
                        ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                        : const Row(
                          mainAxisAlignment:
                          MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.verified_user_rounded,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Verify & Unlock Owner',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: TextButton(
                        onPressed: _isVerifying
                        ? null
                        : () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.grey.shade700,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                        ),
                        child: const Text(
                          'Cancel & Go Back',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
