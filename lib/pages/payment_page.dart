import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../db_helper.dart';

class PaymentPage extends StatefulWidget {
  final GoogleSignInAccount? currentUser;
  final int refreshToken;

  const PaymentPage({
    super.key,
    this.currentUser,
    this.refreshToken = 0,
  });

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  // Default Asset & Fallback Values
  static const String _defaultQrAsset = 'assets/images/qr_code.png';
  static const String _defaultLogoAsset = 'assets/images/logo.png';
  static const String _defaultOwnerAsset = 'assets/images/admin.png';

  static const String _defaultShopName = 'Asha Grill House';
  static const String _defaultOwnerName = 'Biggyan Das';
  static const String _defaultPhone = '+91 9932134803';
  static const String _defaultAddress =
  'Post Office Daspara, Muragachha, Nadia, 741154';
  static const String _defaultDescription =
  'এখানে শাটার, গ্রিল, উইন্ডো, কলপসিবল গেট, ষ্টীল এর যাবতীয় কাজ সুদক্ষ কারীগর দ্বারা করা হয় এবং অর্ডার অনুযায়ী সাপ্লাই করা হয়।';
  static const String _defaultWebsiteUrl =
  'https://ashagrillhouse.github.io/site';
  static const String _defaultGalleryUrl =
  'https://ashagrillhouse.github.io/site/gallery.html';

  // State Variables
  JsonMap _appSettings = {};
  File? _customQrImage;
  int _qrRenderVersion = 0;
  bool _showBusinessCard = false;
  bool _isUploadingQr = false;
  bool _isSharing = false;

  // Key used to capture the business card as an image
  final GlobalKey _cardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadAppSettings();
    _loadSavedQrImage();
  }

  @override
  void didUpdateWidget(covariant PaymentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadAppSettings();
    }
  }

  // =======================================================
  // ⚙️ LOAD APP SETTINGS FROM DATABASE
  // =======================================================
  Future<void> _loadAppSettings() async {
    try {
      final settings = await DBHelper.getAppSettings();
      if (!mounted) return;
      setState(() {
        _appSettings = settings;
      });
    } catch (e) {
      debugPrint("Error loading app settings on PaymentPage: $e");
    }
  }

  String _setting(String key, String fallback) {
    final val = _appSettings[key]?.toString().trim() ?? '';
    return val.isNotEmpty ? val : fallback;
  }

  String _optionalSetting(String key) {
    return _appSettings[key]?.toString().trim() ?? '';
  }

  File? _savedImageFile(String key) {
    try {
      final path = _appSettings[key]?.toString().trim() ?? '';
      if (path.isEmpty) return null;
      final file = File(path);
      return file.existsSync() ? file : null;
    } catch (e) {
      debugPrint("Error accessing saved image for $key: $e");
      return null;
    }
  }

  void _showSnack(String message, {Color backgroundColor = Colors.redAccent}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =======================================================
  // 📋 COPY UPI ID
  // =======================================================
  Future<void> _copyUpiId(String upiId) async {
    try {
      await Clipboard.setData(ClipboardData(text: upiId));
      _showSnack("UPI ID copied: $upiId", backgroundColor: Colors.teal);
    } catch (e) {
      debugPrint("Error copying UPI ID: $e");
      _showSnack("Could not copy UPI ID.");
    }
  }

  // =======================================================
  // 📤 SHARE QR IMAGE ONLY
  // =======================================================
  Future<void> _shareQrImage() async {
    if (_isSharing) return;
    final File? qrFile = _customQrImage;
    if (qrFile == null) {
      _showSnack("No QR code uploaded to share.", backgroundColor: Colors.orange);
      return;
    }

    setState(() => _isSharing = true);
    try {
      if (!await qrFile.exists()) {
        if (mounted) setState(() => _customQrImage = null);
        _showSnack(
          "QR image file is missing. Please upload it again.",
          backgroundColor: Colors.orange,
        );
        return;
      }

      final String shopName = _setting('shopName', _defaultShopName);
      final String upiId = _optionalSetting('upiId');
      final String shareText = upiId.isNotEmpty
      ? "Scan to pay $shopName\nUPI ID: $upiId"
      : "Scan to pay $shopName";

      await Share.shareXFiles([XFile(qrFile.path)], text: shareText);
    } catch (e) {
      debugPrint("Error sharing QR: $e");
      _showSnack("Failed to share QR code.");
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  // =======================================================
  // 💾 LOAD SAVED PAYMENT QR FROM LOCAL STORAGE
  // =======================================================
  Future<void> _loadSavedQrImage() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final String path = '${directory.path}/custom_qr.png';
      final File file = File(path);

      if (await file.exists() && mounted) {
        setState(() {
          _customQrImage = file;
        });
      }
    } catch (e) {
      debugPrint("Error loading QR image: $e");
    }
  }

  // =======================================================
  // 📤 UPLOAD NEW PAYMENT QR IMAGE FROM GALLERY
  // =======================================================
  Future<void> _uploadQrImage() async {
    if (_isUploadingQr) return;
    setState(() => _isUploadingQr = true);

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 90,
      );

      if (pickedFile == null) return;

      final directory = await getApplicationDocumentsDirectory();
      final String newPath = '${directory.path}/custom_qr.png';
      final File targetFile = File(newPath);

      await FileImage(targetFile).evict();
      final File newFile = await File(pickedFile.path).copy(newPath);
      await FileImage(newFile).evict();

      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();

      if (!mounted) return;
      setState(() {
        _customQrImage = newFile;
        _qrRenderVersion++;
        _showBusinessCard = false;
      });

      _showSnack("QR Code updated successfully!", backgroundColor: Colors.green);
    } catch (e) {
      debugPrint("Error picking/saving QR image: $e");
      _showSnack("Failed to upload QR code. Please try again.");
    } finally {
      if (mounted) setState(() => _isUploadingQr = false);
    }
  }

  // =======================================================
  // 🔗 EXTERNAL LINK & EMAIL LAUNCHERS (WITH ERROR HANDLING)
  // =======================================================
  Future<void> _launchExternalUrl(String rawUrl, {required String label}) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      _showSnack("$label link is not configured.", backgroundColor: Colors.orange);
      return;
    }

    final normalized =
    (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
    ? trimmed
    : 'https://$trimmed';

    final Uri? url = Uri.tryParse(normalized);
    if (url == null || !url.hasAuthority || url.host.isEmpty) {
      _showSnack("Invalid $label URL. Please check App Settings.");
      return;
    }

    try {
      final launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        final fallbackLaunched = await launchUrl(
          url,
          mode: LaunchMode.platformDefault,
        );
        if (!fallbackLaunched) {
          _showSnack("Could not open $label link.");
        }
      }
    } catch (e) {
      debugPrint("Could not launch $label ($normalized): $e");
      _showSnack("Could not open $label link.");
    }
  }

  Future<void> _launchEmail(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return;
    final Uri uri = Uri(scheme: 'mailto', path: trimmed);
    try {
      final launched = await launchUrl(uri);
      if (!launched) {
        _showSnack("No email app found to open $trimmed.");
      }
    } catch (e) {
      debugPrint("Could not launch email ($trimmed): $e");
      _showSnack("Could not open email app.");
    }
  }

  Future<void> _launchGalleryWebsite() async {
    final galleryUrl = _setting('galleryWebLink', _defaultGalleryUrl);
    await _launchExternalUrl(galleryUrl, label: 'Gallery');
  }

  // =======================================================
  // 📤 SHARE BUSINESS CARD AS IMAGE
  // =======================================================
  Future<void> _shareBusinessCard() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);

    try {
      final BuildContext? cardContext = _cardKey.currentContext;
      if (cardContext == null) {
        _showSnack("Business card is not ready to share yet.");
        return;
      }

      final RenderObject? renderObject = cardContext.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        _showSnack("Unable to capture business card.");
        return;
      }

      if (renderObject.debugNeedsPaint) {
        await Future.delayed(const Duration(milliseconds: 50));
      }

      final ui.Image image = await renderObject.toImage(pixelRatio: 3.0);
      final ByteData? byteData =
      await image.toByteData(format: ui.ImageByteFormat.png);

      if (byteData == null) {
        _showSnack("Failed to generate business card image.");
        return;
      }

      final directory = await getTemporaryDirectory();
      final String filePath = '${directory.path}/business_card.png';
      final File file = File(filePath);
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

      final String shopName = _setting('shopName', _defaultShopName);
      await Share.shareXFiles(
        [XFile(filePath)],
        text: "Connect with $shopName!",
      );
    } catch (e) {
      debugPrint("Error sharing card: $e");
      _showSnack("Failed to share business card.");
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  // =======================================================
  // 🌐 SOCIAL LINK HELPERS
  // =======================================================
  IconData _socialIconForUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('facebook.com') || lower.contains('fb.com')) {
      return Icons.facebook_rounded;
    }
    if (lower.contains('instagram.com') || lower.contains('instagr.am')) {
      return Icons.camera_alt_rounded;
    }
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return Icons.play_circle_fill_rounded;
    }
    if (lower.contains('wa.me') || lower.contains('whatsapp.com')) {
      return Icons.chat_rounded;
    }
    if (lower.contains('x.com') || lower.contains('twitter.com')) {
      return Icons.alternate_email_rounded;
    }
    if (lower.contains('linkedin.com')) {
      return Icons.work_rounded;
    }
    if (lower.contains('maps')) {
      return Icons.map_rounded;
    }
    return Icons.public_rounded;
  }

  String _socialLabelForUrl(String url, String fallback) {
    try {
      final normalized =
      (url.startsWith('http://') || url.startsWith('https://'))
      ? url
      : 'https://$url';
      final uri = Uri.tryParse(normalized);
      if (uri == null || uri.host.isEmpty) return fallback;

      final host = uri.host.toLowerCase().replaceFirst('www.', '');
      final segments =
      uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();

      String? platform;
      if (host.contains('facebook.com') || host.contains('fb.com')) {
        platform = 'Facebook';
      } else if (host.contains('instagram.com') || host.contains('instagr.am')) {
        platform = 'Instagram';
      } else if (host.contains('youtube.com') || host.contains('youtu.be')) {
        platform = 'YouTube';
      } else if (host.contains('wa.me') || host.contains('whatsapp.com')) {
        platform = 'WhatsApp';
      } else if (host.contains('x.com') || host.contains('twitter.com')) {
        platform = 'X';
      } else if (host.contains('linkedin.com')) {
        platform = 'LinkedIn';
      } else if (host.contains('maps')) {
        platform = 'Maps';
      }

      if (platform != null) {
        if (segments.isNotEmpty &&
          segments.first.length <= 14 &&
          !segments.first.contains('?') &&
          segments.first != 'channel' &&
          segments.first != 'in' &&
          segments.first != 'profile.php') {
          return segments.first.startsWith('@')
          ? segments.first
          : '@${segments.first}';
          }
          return platform;
      }

      return host.length > 16 ? '${host.substring(0, 14)}…' : host;
    } catch (_) {
      return fallback;
    }
  }

  Widget _buildSocialChip(String url, String fallbackLabel) {
    final label = _socialLabelForUrl(url, fallbackLabel);
    return InkWell(
      onTap: () => _launchExternalUrl(url, label: label),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24, width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_socialIconForUrl(url), size: 12, color: Colors.white),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =======================================================
  // 🖼️ IMAGE HELPERS WITH FALLBACKS
  // =======================================================
  Widget _buildAppLogo(File? appLogoFile) {
    Widget assetFallback() => Image.asset(
      _defaultLogoAsset,
      height: 38,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(
        Icons.storefront_rounded,
        size: 34,
        color: Colors.indigoAccent,
      ),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190, maxHeight: 38),
      child: appLogoFile != null
      ? Image.file(
        appLogoFile,
        height: 38,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => assetFallback(),
      )
      : assetFallback(),
    );
  }

  Widget _buildCardLogoBadge(File? appLogoFile) {
    Widget assetFallback() => Image.asset(
      _defaultLogoAsset,
      height: 26,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(
        Icons.storefront_rounded,
        size: 22,
        color: Colors.indigo,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.94),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.14),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 74, maxHeight: 28),
        child: appLogoFile != null
        ? Image.file(
          appLogoFile,
          height: 26,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => assetFallback(),
        )
        : assetFallback(),
      ),
    );
  }

  Widget _buildOwnerAvatar(File? ownerPhotoFile) {
    Widget assetFallback() => Image.asset(
      _defaultOwnerAsset,
      width: 48,
      height: 48,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => const Center(
        child: Icon(Icons.person, size: 26, color: Colors.white),
      ),
    );

    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white24,
        border: Border.all(color: Colors.white, width: 1.8),
      ),
      child: ClipOval(
        child: ownerPhotoFile != null
        ? Image.file(
          ownerPhotoFile,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => assetFallback(),
        )
        : assetFallback(),
      ),
    );
  }

  Widget _buildExternalQrWidget(File? externalQrFile) {
    Widget assetFallback() => Image.asset(
      _defaultQrAsset,
      height: 48,
      width: 48,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) =>
      const Icon(Icons.qr_code, size: 38, color: Colors.black87),
    );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: externalQrFile != null
      ? Image.file(
        externalQrFile,
        height: 48,
        width: 48,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => assetFallback(),
      )
      : assetFallback(),
    );
  }

  // =======================================================
  // 📇 COMPACT & STYLISH BUSINESS CARD VIEW (SINGLE-SCREEN)
  // =======================================================
  Widget _buildBusinessCard(BoxConstraints constraints) {
    final String shopName = _setting('shopName', _defaultShopName);
    final String ownerName = _setting('ownerName', _defaultOwnerName);
    final String shopPhone = _setting('shopPhone', _defaultPhone);
    final String shopEmail = _optionalSetting('shopEmail');
    final String shopAddress = _setting('shopAddress', _defaultAddress);
    final String shopDescription =
    _setting('shopDescription', _defaultDescription);
    final String websiteLink = _setting('websiteLink', _defaultWebsiteUrl);
    final String gstNumber = _optionalSetting('gstNumber').toUpperCase();
    final String socialLink1 = _optionalSetting('socialLink1');
    final String socialLink2 = _optionalSetting('socialLink2');

    final File? appLogoFile = _savedImageFile('appLogo');
    final File? ownerPhotoFile = _savedImageFile('ownerPhoto');
    final File? externalQrFile = _savedImageFile('externalQrImage');

    final double cardWidth = (constraints.maxWidth - 28).clamp(280.0, 390.0);
    final bool hasSocialLinks = socialLink1.isNotEmpty || socialLink2.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: cardWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  width: cardWidth,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.indigo.shade900,
                        Colors.indigo.shade700,
                        Colors.indigoAccent.shade400,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.16),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.indigo.withOpacity(0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header: Owner Photo, Owner/Shop Info, Top-Right App Logo
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildOwnerAvatar(ownerPhotoFile),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ownerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.bold,
                                    height: 1.15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  shopName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (gstNumber.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: Colors.white24,
                                        width: 0.7,
                                      ),
                                    ),
                                    child: Text(
                                      "GSTIN: $gstNumber",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildCardLogoBadge(appLogoFile),
                        ],
                      ),

                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(
                          height: 1,
                          thickness: 0.8,
                          color: Colors.white24,
                        ),
                      ),

                      // Contact Details: Phone, Optional Email, Address
                      Row(
                        children: [
                          const Icon(Icons.phone_rounded,
                                     color: Colors.white70, size: 15),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              shopPhone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (shopEmail.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: () => _launchEmail(shopEmail),
                          child: Row(
                            children: [
                              const Icon(Icons.email_rounded,
                                         color: Colors.white70, size: 15),
                                     const SizedBox(width: 8),
                                     Expanded(
                                       child: Text(
                                         shopEmail,
                                         maxLines: 1,
                                         overflow: TextOverflow.ellipsis,
                                         style: const TextStyle(
                                           color: Colors.white,
                                           fontSize: 12,
                                         ),
                                       ),
                                     ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(Icons.location_on_rounded,
                                        color: Colors.white70, size: 15),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              shopAddress,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(
                          height: 1,
                          thickness: 0.8,
                          color: Colors.white24,
                        ),
                      ),

                      // Shop Description
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.11),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          shopDescription,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontStyle: FontStyle.italic,
                            fontSize: 10.5,
                            height: 1.3,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),

                      const SizedBox(height: 9),

                      // Footer: Website + Optional Social Links + External QR
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GestureDetector(
                                  onTap: () => _launchExternalUrl(
                                    websiteLink,
                                    label: 'Website',
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.language_rounded,
                                                 size: 13, color: Colors.white70),
                                             const SizedBox(width: 5),
                                             Expanded(
                                               child: Text(
                                                 websiteLink,
                                                 maxLines: 1,
                                                 overflow: TextOverflow.ellipsis,
                                                 style: const TextStyle(
                                                   color: Colors.white70,
                                                   fontSize: 11,
                                                   decoration:
                                                   TextDecoration.underline,
                                                   decorationColor: Colors.white54,
                                                 ),
                                               ),
                                             ),
                                    ],
                                  ),
                                ),
                                if (hasSocialLinks) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (socialLink1.isNotEmpty)
                                        _buildSocialChip(
                                          socialLink1, 'Social 1'),
                                       if (socialLink2.isNotEmpty)
                                         _buildSocialChip(
                                           socialLink2, 'Social 2'),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildExternalQrWidget(externalQrFile),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Compact Share Pill below the card (excluded from card screenshot)
              const SizedBox(height: 10),
              InkWell(
                onTap: _isSharing ? null : _shareBusinessCard,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.indigo.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.indigo.withOpacity(0.18)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isSharing)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.indigoAccent,
                          ),
                        )
                        else
                          const Icon(
                            Icons.share_rounded,
                            size: 15,
                            color: Colors.indigoAccent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _isSharing ? "Sharing Card..." : "Share Business Card",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.indigo.shade800,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =======================================================
  // 🔲 BUILD QR CODE VIEW (SINGLE-SCREEN WITH SMALL UPI ID)
  // =======================================================
  Widget _buildQrPlaceholder(double size) {
    return Container(
      height: size,
      width: size,
      color: Colors.grey.shade100,
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.qr_code_2_rounded, size: 68, color: Colors.grey),
          SizedBox(height: 8),
          Text(
            "No QR Uploaded",
            style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
          ),
          Text(
            "Please upload a QR",
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildQrView(BoxConstraints constraints) {
    final String shopName = _setting('shopName', _defaultShopName);
    final String upiId = _optionalSetting('upiId');
    final bool hasPaymentQr =
    _customQrImage != null && _customQrImage!.existsSync();

    // Scale QR smoothly to fit single screen on small & large phones
    final double qrSize = (constraints.maxHeight * 0.48).clamp(145.0, 205.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: (constraints.maxWidth - 32).clamp(260.0, 400.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                shopName,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0F172A),
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                "Pay directly at shop",
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),

              Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.indigo.withOpacity(0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: hasPaymentQr
                      ? Image.file(
                        _customQrImage!,
                        key: ValueKey('payment_qr_$_qrRenderVersion'),
                        height: qrSize,
                        width: qrSize,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                        _buildQrPlaceholder(qrSize),
                      )
                      : _buildQrPlaceholder(qrSize),
                    ),
                  ),
                  if (hasPaymentQr)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          iconSize: 19,
                          icon: const Icon(
                            Icons.share_rounded,
                            color: Colors.indigoAccent,
                          ),
                          tooltip: "Share QR Code",
                          onPressed: _isSharing ? null : _shareQrImage,
                        ),
                      ),
                    ),
                ],
              ),

              // Small UPI ID pill right below the QR code (only when saved)
              if (upiId.isNotEmpty) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => _copyUpiId(upiId),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.indigo.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.indigo.withOpacity(0.16),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 13,
                          color: Colors.indigo.shade700,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            "UPI: $upiId",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.indigo.shade800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          Icons.copy_rounded,
                          size: 12,
                          color: Colors.indigo.shade400,
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 10),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_user_rounded,
                       color: Colors.green, size: 19),
                       SizedBox(width: 6),
                       Text(
                         "Secure UPI Payment",
                         style: TextStyle(
                           color: Colors.green,
                           fontSize: 14,
                           fontWeight: FontWeight.bold,
                         ),
                       ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final File? appLogoFile = _savedImageFile('appLogo');

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // TOP ROW: Left App Logo & Right Gallery Button
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _buildAppLogo(appLogoFile)),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _launchGalleryWebsite,
                    icon: const Icon(
                      Icons.photo_library_rounded,
                      color: Colors.indigoAccent,
                      size: 20,
                    ),
                    label: const Text(
                      "Gallery",
                      style: TextStyle(
                        color: Colors.indigoAccent,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // CENTER CONTENT: Always fits single screen without scrolling
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Center(
                  child: _showBusinessCard
                  ? _buildBusinessCard(constraints)
                  : _buildQrView(constraints),
                );
              },
            ),
          ),
        ],
      ),

      // BOTTOM ACTION BUTTONS (Compact for single-screen balance)
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.indigoAccent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side:
                          BorderSide(color: Colors.indigo.shade100, width: 1.8),
                        ),
                    ),
                    icon: _isUploadingQr
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.upload_file_rounded, size: 22),
                    label: Text(
                      _isUploadingQr ? "Uploading..." : "Upload QR",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    onPressed: _isUploadingQr ? null : _uploadQrImage,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: Colors.indigoAccent,
                      foregroundColor: Colors.white,
                        elevation: 0,
                        shadowColor: Colors.indigoAccent.withOpacity(0.45),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                    ),
                    icon: Icon(
                      _showBusinessCard ? Icons.qr_code : Icons.badge_rounded,
                      size: 22,
                    ),
                    label: Text(
                      _showBusinessCard ? "Show QR" : "Show Card",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _showBusinessCard = !_showBusinessCard;
                      });
                    },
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
