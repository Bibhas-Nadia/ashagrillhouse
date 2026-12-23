import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../db_helper.dart';

class AppSettingsPage extends StatefulWidget {
  const AppSettingsPage({Key? key}) : super(key: key);

  @override
  State<AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends State<AppSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  final _shopNameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _shortDescCtrl = TextEditingController();
  final _shopPhoneCtrl = TextEditingController();
  final _shopEmailCtrl = TextEditingController();
  final _shopAddressCtrl = TextEditingController();
  final _shopDescCtrl = TextEditingController();
  final _upiIdCtrl = TextEditingController();
  final _gstNumberCtrl = TextEditingController();
  final _galleryLinkCtrl = TextEditingController();
  final _websiteLinkCtrl = TextEditingController();
  final _socialLink1Ctrl = TextEditingController();
  final _socialLink2Ctrl = TextEditingController();

  String _savedIconPath = '';
  String _savedLogoPath = '';
  String _savedBannerPath = '';
  String _savedOwnerPath = '';
  String _savedQrPath = '';
  String _savedStampPath = '';
  String _updatedAt = '';

  File? _pendingIconFile;
  File? _pendingLogoFile;
  File? _pendingBannerFile;
  File? _pendingOwnerFile;
  File? _pendingQrFile;
  File? _pendingStampFile;

  bool _removeIcon = false;
  bool _removeLogo = false;
  bool _removeBanner = false;
  bool _removeOwner = false;
  bool _removeQr = false;
  bool _removeStamp = false;

  StringMap _savedTextSnapshot = {
    'shopName': '',
    'ownerName': '',
    'shortDescription': '',
    'shopPhone': '',
    'shopEmail': '',
    'shopAddress': '',
    'shopDescription': '',
    'upiId': '',
    'gstNumber': '',
    'galleryWebLink': '',
    'websiteLink': '',
    'socialLink1': '',
    'socialLink2': '',
  };

  bool _isLoading = true;
  bool _isSaving = false;
  bool _didSave = false;

  List<TextEditingController> get _allControllers => [
    _shopNameCtrl,
    _ownerNameCtrl,
    _shortDescCtrl,
    _shopPhoneCtrl,
    _shopEmailCtrl,
    _shopAddressCtrl,
    _shopDescCtrl,
    _upiIdCtrl,
    _gstNumberCtrl,
    _galleryLinkCtrl,
    _websiteLinkCtrl,
    _socialLink1Ctrl,
    _socialLink2Ctrl,
  ];

  @override
  void initState() {
    super.initState();
    for (final ctrl in _allControllers) {
      ctrl.addListener(_onFieldChanged);
    }
    _loadSettings();
  }

  @override
  void dispose() {
    for (final ctrl in _allControllers) {
      ctrl.removeListener(_onFieldChanged);
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onFieldChanged() {
    if (mounted && !_isLoading && !_isSaving) {
      setState(() {});
    }
  }

  bool get _hasChanges {
    if (_pendingIconFile != null ||
      _pendingLogoFile != null ||
      _pendingBannerFile != null ||
      _pendingOwnerFile != null ||
      _pendingQrFile != null ||
      _pendingStampFile != null ||
      _removeIcon ||
      _removeLogo ||
      _removeBanner ||
      _removeOwner ||
      _removeQr ||
      _removeStamp) {
      return true;
      }
      return _shopNameCtrl.text.trim() != _savedTextSnapshot['shopName'] ||
      _ownerNameCtrl.text.trim() != _savedTextSnapshot['ownerName'] ||
      _shortDescCtrl.text.trim() != _savedTextSnapshot['shortDescription'] ||
      _shopPhoneCtrl.text.trim() != _savedTextSnapshot['shopPhone'] ||
      _shopEmailCtrl.text.trim() != _savedTextSnapshot['shopEmail'] ||
      _shopAddressCtrl.text.trim() != _savedTextSnapshot['shopAddress'] ||
      _shopDescCtrl.text.trim() != _savedTextSnapshot['shopDescription'] ||
      _upiIdCtrl.text.trim() != _savedTextSnapshot['upiId'] ||
      _gstNumberCtrl.text.trim().toUpperCase() != _savedTextSnapshot['gstNumber'] ||
      _galleryLinkCtrl.text.trim() != _savedTextSnapshot['galleryWebLink'] ||
      _websiteLinkCtrl.text.trim() != _savedTextSnapshot['websiteLink'] ||
      _socialLink1Ctrl.text.trim() != _savedTextSnapshot['socialLink1'] ||
      _socialLink2Ctrl.text.trim() != _savedTextSnapshot['socialLink2'];
  }

  Future<void> _loadSettings() async {
    try {
      final data = await DBHelper.getAppSettings();
      if (!mounted) return;
      _applyDataToState(data);
    } catch (e) {
      if (mounted) {
        _showSnack('Could not load settings: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _applyDataToState(JsonMap data) {
    final shopName = data['shopName']?.toString() ?? '';
    final ownerName = data['ownerName']?.toString() ?? '';
    final shortDesc = data['shortDescription']?.toString() ?? '';
    final shopPhone = data['shopPhone']?.toString() ?? '';
    final shopEmail = data['shopEmail']?.toString() ?? '';
    final shopAddress = data['shopAddress']?.toString() ?? '';
    final shopDesc = data['shopDescription']?.toString() ?? '';
    final upiId = data['upiId']?.toString() ?? '';
    final gstNumber = data['gstNumber']?.toString() ?? '';
    final galleryLink = data['galleryWebLink']?.toString() ?? '';
    final websiteLink = data['websiteLink']?.toString() ?? '';
    final socialLink1 = data['socialLink1']?.toString() ?? '';
    final socialLink2 = data['socialLink2']?.toString() ?? '';

    _shopNameCtrl.text = shopName;
    _ownerNameCtrl.text = ownerName;
    _shortDescCtrl.text = shortDesc;
    _shopPhoneCtrl.text = shopPhone;
    _shopEmailCtrl.text = shopEmail;
    _shopAddressCtrl.text = shopAddress;
    _shopDescCtrl.text = shopDesc;
    _upiIdCtrl.text = upiId;
    _gstNumberCtrl.text = gstNumber;
    _galleryLinkCtrl.text = galleryLink;
    _websiteLinkCtrl.text = websiteLink;
    _socialLink1Ctrl.text = socialLink1;
    _socialLink2Ctrl.text = socialLink2;

    _savedTextSnapshot = {
      'shopName': shopName.trim(),
      'ownerName': ownerName.trim(),
      'shortDescription': shortDesc.trim(),
      'shopPhone': shopPhone.trim(),
      'shopEmail': shopEmail.trim(),
      'shopAddress': shopAddress.trim(),
      'shopDescription': shopDesc.trim(),
      'upiId': upiId.trim(),
      'gstNumber': gstNumber.trim().toUpperCase(),
      'galleryWebLink': galleryLink.trim(),
      'websiteLink': websiteLink.trim(),
      'socialLink1': socialLink1.trim(),
      'socialLink2': socialLink2.trim(),
    };

    _savedIconPath = data['appIcon']?.toString() ?? '';
    _savedLogoPath = data['appLogo']?.toString() ?? '';
    _savedBannerPath = data['appBanner']?.toString() ?? '';
    _savedOwnerPath = data['ownerPhoto']?.toString() ?? '';
    _savedQrPath = data['externalQrImage']?.toString() ?? '';
    _savedStampPath = data['shopStampImage']?.toString() ?? '';
    _updatedAt = data['updatedAt']?.toString() ?? '';

    _pendingIconFile = null;
    _pendingLogoFile = null;
    _pendingBannerFile = null;
    _pendingOwnerFile = null;
    _pendingQrFile = null;
    _pendingStampFile = null;

    _removeIcon = false;
    _removeLogo = false;
    _removeBanner = false;
    _removeOwner = false;
    _removeQr = false;
    _removeStamp = false;
  }

  Future<Directory> _getBrandingDir() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'app_branding'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _deleteManagedFile(Directory brandingDir, String filePath) async {
    if (filePath.isEmpty) return;
    try {
      final normalizedDir = p.normalize(brandingDir.path);
      final normalizedFile = p.normalize(filePath);
      if (p.isWithin(normalizedDir, normalizedFile)) {
        final file = File(filePath);
        await FileImage(file).evict();
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {
      // Skip cleanup error so saving settings never fails.
    }
  }

  Future<void> _cleanupOldPrefixFiles(
    Directory brandingDir,
    String prefix, {
      String? keepPath,
    }) async {
      try {
        final normalizedKeep = keepPath != null ? p.normalize(keepPath) : null;
        await for (final entity in brandingDir.list()) {
          if (entity is File) {
            final name = p.basename(entity.path);
            final normalizedPath = p.normalize(entity.path);
            if (name.startsWith('${prefix}_') && normalizedPath != normalizedKeep) {
              await FileImage(entity).evict();
              if (await entity.exists()) {
                await entity.delete();
              }
            }
          }
        }
      } catch (_) {
        // Ignore cleanup errors for leftover files.
      }
    }

    /// Copies the new image to local storage first, then deletes the old image
    /// and any stale files for the same slot so storage stays clean.
    Future<String> _resolveAndPersistImage({
      required Directory brandingDir,
      required String prefix,
      required String currentSavedPath,
      required File? pendingFile,
      required bool shouldRemove,
    }) async {
      if (shouldRemove) {
        await _deleteManagedFile(brandingDir, currentSavedPath);
        await _cleanupOldPrefixFiles(brandingDir, prefix);
        return '';
      }
      if (pendingFile != null && await pendingFile.exists()) {
        final rawExt = p.extension(pendingFile.path).toLowerCase();
        final ext = rawExt.isNotEmpty ? rawExt : '.jpg';
        final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext';
        final destPath = p.join(brandingDir.path, fileName);

        await pendingFile.copy(destPath);

        if (currentSavedPath.isNotEmpty &&
          p.normalize(currentSavedPath) != p.normalize(destPath)) {
          await _deleteManagedFile(brandingDir, currentSavedPath);
          }
          await _cleanupOldPrefixFiles(brandingDir, prefix, keepPath: destPath);
        return destPath;
      }
      return currentSavedPath;
    }

    void _setSlotRemoved(String slot) {
      setState(() {
        if (slot == 'appIcon') {
          _pendingIconFile = null;
          _removeIcon = true;
        } else if (slot == 'appLogo') {
          _pendingLogoFile = null;
          _removeLogo = true;
        } else if (slot == 'appBanner') {
          _pendingBannerFile = null;
          _removeBanner = true;
        } else if (slot == 'ownerPhoto') {
          _pendingOwnerFile = null;
          _removeOwner = true;
        } else if (slot == 'externalQrImage') {
          _pendingQrFile = null;
          _removeQr = true;
        } else if (slot == 'shopStampImage') {
          _pendingStampFile = null;
          _removeStamp = true;
        }
      });
    }

    Future<void> _showImageOptions({
      required String slot,
      required String title,
      required bool hasImage,
    }) async {
      final action = await showModalBottomSheet<String>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: Colors.deepOrange),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: Colors.deepOrange),
                title: const Text('Take a Photo'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              if (hasImage)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('Remove Image', style: TextStyle(color: Colors.red)),
                  onTap: () => Navigator.pop(ctx, 'remove'),
                ),
                const SizedBox(height: 8),
            ],
          ),
        ),
      );

      if (action == null || !mounted) return;
      if (action == 'remove') {
        _setSlotRemoved(slot);
        return;
      }

      try {
        final bool isWideAsset = slot == 'appLogo' || slot == 'appBanner';
        final XFile? picked = await _picker.pickImage(
          source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: isWideAsset ? 1920 : 1024,
          imageQuality: isWideAsset ? 88 : 85,
        );
        if (picked == null || !mounted) return;

        setState(() {
          final file = File(picked.path);
          if (slot == 'appIcon') {
            _pendingIconFile = file;
            _removeIcon = false;
          } else if (slot == 'appLogo') {
            _pendingLogoFile = file;
            _removeLogo = false;
          } else if (slot == 'appBanner') {
            _pendingBannerFile = file;
            _removeBanner = false;
          } else if (slot == 'ownerPhoto') {
            _pendingOwnerFile = file;
            _removeOwner = false;
          } else if (slot == 'externalQrImage') {
            _pendingQrFile = file;
            _removeQr = false;
          } else if (slot == 'shopStampImage') {
            _pendingStampFile = file;
            _removeStamp = false;
          }
        });
      } catch (e) {
        if (!mounted) return;
        _showSnack('Could not pick image: $e', isError: true);
      }
    }

    String _normalizeUrl(String input) {
      final trimmed = input.trim();
      if (trimmed.isEmpty) return '';
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return trimmed;
      }
      return 'https://$trimmed';
    }

    String? _validateUrl(String? value) {
      final trimmed = (value ?? '').trim();
      if (trimmed.isEmpty) return null;
      if (trimmed.contains(' ')) return 'Link cannot contain spaces';
      final uri = Uri.tryParse(_normalizeUrl(trimmed));
      if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
        return 'Enter a valid link (e.g. https://example.com)';
      }
      return null;
    }

    String? _validatePhone(String? value) {
      final trimmed = (value ?? '').trim();
      if (trimmed.isEmpty) return null;
      final digitsOnly = trimmed.replaceAll(RegExp(r'\D'), '');
      if (digitsOnly.length < 7 || digitsOnly.length > 15) {
        return 'Enter a valid phone number';
      }
      return null;
    }

    String? _validateEmail(String? value) {
      final trimmed = (value ?? '').trim();
      if (trimmed.isEmpty) return null;
      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
      if (!emailRegex.hasMatch(trimmed)) {
        return 'Enter a valid email address';
      }
      return null;
    }

    String? _validateUpi(String? value) {
      final trimmed = (value ?? '').trim();
      if (trimmed.isEmpty) return null;
      final upiRegex = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$');
      if (!upiRegex.hasMatch(trimmed)) {
        return 'Enter a valid UPI ID (e.g. shopname@upi)';
      }
      return null;
    }

    String? _validateGst(String? value) {
      final trimmed = (value ?? '').trim().toUpperCase();
      if (trimmed.isEmpty) return null;
      final gstRegex =
      RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');
      if (!gstRegex.hasMatch(trimmed)) {
        return 'Enter a valid 15-character GSTIN (e.g. 19AAAAA0000A1Z5)';
      }
      return null;
    }

    Future<void> _saveSettings() async {
      FocusScope.of(context).unfocus();
      if (!_formKey.currentState!.validate()) return;

      setState(() => _isSaving = true);
      try {
        final brandingDir = await _getBrandingDir();

        final iconPath = await _resolveAndPersistImage(
          brandingDir: brandingDir,
          prefix: 'app_icon',
          currentSavedPath: _savedIconPath,
          pendingFile: _pendingIconFile,
          shouldRemove: _removeIcon,
        );
        final logoPath = await _resolveAndPersistImage(
          brandingDir: brandingDir,
          prefix: 'app_logo',
          currentSavedPath: _savedLogoPath,
          pendingFile: _pendingLogoFile,
          shouldRemove: _removeLogo,
        );
        final bannerPath = await _resolveAndPersistImage(
          brandingDir: brandingDir,
          prefix: 'app_banner',
          currentSavedPath: _savedBannerPath,
          pendingFile: _pendingBannerFile,
          shouldRemove: _removeBanner,
        );
        final ownerPath = await _resolveAndPersistImage(
          brandingDir: brandingDir,
          prefix: 'owner_photo',
          currentSavedPath: _savedOwnerPath,
          pendingFile: _pendingOwnerFile,
          shouldRemove: _removeOwner,
        );
        final qrPath = await _resolveAndPersistImage(
          brandingDir: brandingDir,
          prefix: 'external_qr',
          currentSavedPath: _savedQrPath,
          pendingFile: _pendingQrFile,
          shouldRemove: _removeQr,
        );
        final stampPath = await _resolveAndPersistImage(
          brandingDir: brandingDir,
          prefix: 'shop_stamp',
          currentSavedPath: _savedStampPath,
          pendingFile: _pendingStampFile,
          shouldRemove: _removeStamp,
        );

        final galleryUrl = _normalizeUrl(_galleryLinkCtrl.text);
        final websiteUrl = _normalizeUrl(_websiteLinkCtrl.text);
        final socialUrl1 = _normalizeUrl(_socialLink1Ctrl.text);
        final socialUrl2 = _normalizeUrl(_socialLink2Ctrl.text);

        await DBHelper.saveAppSettings({
          'appIcon': iconPath,
          'appLogo': logoPath,
          'appBanner': bannerPath,
          'ownerPhoto': ownerPath,
          'externalQrImage': qrPath,
          'shopStampImage': stampPath,
          'shopName': _shopNameCtrl.text.trim(),
          'ownerName': _ownerNameCtrl.text.trim(),
          'shortDescription': _shortDescCtrl.text.trim(),
          'shopPhone': _shopPhoneCtrl.text.trim(),
          'shopEmail': _shopEmailCtrl.text.trim(),
          'shopAddress': _shopAddressCtrl.text.trim(),
          'shopDescription': _shopDescCtrl.text.trim(),
          'upiId': _upiIdCtrl.text.trim(),
          'gstNumber': _gstNumberCtrl.text.trim().toUpperCase(),
          'galleryWebLink': galleryUrl,
          'websiteLink': websiteUrl,
          'socialLink1': socialUrl1,
          'socialLink2': socialUrl2,
        });

        final refreshed = await DBHelper.getAppSettings();
        if (!mounted) return;

        _didSave = true;
        _applyDataToState(refreshed);
        setState(() {});
        _showSnack('App settings saved successfully!');
      } catch (e) {
        if (!mounted) return;
        _showSnack('Failed to save settings: $e', isError: true);
      } finally {
        if (mounted) {
          setState(() => _isSaving = false);
        }
      }
    }

    Future<void> _handleBack() async {
      if (_isSaving) return;
      if (!_hasChanges) {
        Navigator.pop(context, _didSave);
        return;
      }

      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unsaved Changes'),
          content: const Text('Discard your unsaved edits and go back?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep Editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Discard'),
            ),
          ],
        ),
      );

      if (discard == true && mounted) {
        Navigator.pop(context, _didSave);
      }
    }

    void _showSnack(String message, {bool isError = false}) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Colors.red.shade700 : Colors.teal,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }

    String _formatUpdatedAt(String iso) {
      final dt = DateTime.tryParse(iso);
      if (dt == null) return '';
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final m = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
    }

    Widget _buildSectionTitle(String title, IconData icon) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 6),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Colors.deepOrange),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildStatusBadge(bool isMarkedRemoved) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          isMarkedRemoved ? 'Removing' : 'Unsaved',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.deepOrange.shade700,
          ),
        ),
      );
    }

    Widget _buildImageActions({
      required String slot,
      required String title,
      required bool hasImage,
    }) {
      return Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: _isSaving
            ? null
            : () => _showImageOptions(
              slot: slot,
              title: title,
              hasImage: hasImage,
            ),
            icon: Icon(
              hasImage ? Icons.edit_outlined : Icons.upload_outlined,
              size: 16,
            ),
            label: Text(hasImage ? 'Change' : 'Upload'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.deepOrange,
                side: BorderSide(color: Colors.deepOrange.shade200),
                visualDensity: VisualDensity.compact,
            ),
          ),
          if (hasImage)
            TextButton.icon(
              onPressed: _isSaving ? null : () => _setSlotRemoved(slot),
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Remove'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.red,
                  visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      );
    }

    /// Full-width card for wide/long images like App Logo and App Banner.
    Widget _buildWideImageCard({
      required String slot,
      required String title,
      required String subtitle,
      required String savedPath,
      required File? pendingFile,
      required bool isMarkedRemoved,
      required IconData fallbackIcon,
      required double previewHeight,
      BoxFit fit = BoxFit.contain,
      EdgeInsets previewPadding = EdgeInsets.zero,
    }) {
      final savedExists = savedPath.isNotEmpty && File(savedPath).existsSync();
      final File? previewFile = isMarkedRemoved
      ? null
      : (pendingFile ?? (savedExists ? File(savedPath) : null));
      final bool hasImage = previewFile != null;
      final bool isDirty = pendingFile != null || isMarkedRemoved;

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDirty ? Colors.deepOrange.shade200 : Colors.grey.shade200,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                if (isDirty) ...[
                  const SizedBox(width: 6),
                  _buildStatusBadge(isMarkedRemoved),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              isMarkedRemoved ? 'Old image will be deleted when you save' : subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: _isSaving
              ? null
              : () => _showImageOptions(
                slot: slot,
                title: title,
                hasImage: hasImage,
              ),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                height: previewHeight,
                padding: hasImage ? previewPadding : EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: previewFile != null
                ? Image.file(
                  previewFile,
                  width: double.infinity,
                  height: previewHeight,
                  fit: fit,
                  errorBuilder: (_, __, ___) => Center(
                    child: Icon(fallbackIcon, size: 36, color: Colors.grey),
                  ),
                )
                : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(fallbackIcon, size: 34, color: Colors.grey.shade500),
                    const SizedBox(height: 4),
                    Text(
                      'Tap to upload',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _buildImageActions(slot: slot, title: title, hasImage: hasImage),
          ],
        ),
      );
    }

    /// Compact card for square or circular images (App Icon, Owner Photo, QR, Stamp).
    Widget _buildCompactImageCard({
      required String slot,
      required String title,
      required String subtitle,
      required String savedPath,
      required File? pendingFile,
      required bool isMarkedRemoved,
      required IconData fallbackIcon,
      bool isCircular = false,
      BoxFit fit = BoxFit.contain,
    }) {
      final savedExists = savedPath.isNotEmpty && File(savedPath).existsSync();
      final File? previewFile = isMarkedRemoved
      ? null
      : (pendingFile ?? (savedExists ? File(savedPath) : null));
      final bool hasImage = previewFile != null;
      final bool isDirty = pendingFile != null || isMarkedRemoved;

      Widget previewContent = previewFile != null
      ? Image.file(
        previewFile,
        fit: fit,
        errorBuilder: (_, __, ___) =>
        Icon(fallbackIcon, size: 32, color: Colors.grey),
      )
      : Icon(fallbackIcon, size: 32, color: Colors.grey.shade500);

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDirty ? Colors.deepOrange.shade200 : Colors.grey.shade200,
          ),
        ),
        child: Row(
          children: [
            InkWell(
              onTap: _isSaving
              ? null
              : () => _showImageOptions(
                slot: slot,
                title: title,
                hasImage: hasImage,
              ),
              borderRadius: BorderRadius.circular(isCircular ? 36 : 12),
              child: Container(
                width: 72,
                height: 72,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: isCircular ? null : BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: previewContent,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isDirty) ...[
                        const SizedBox(width: 6),
                        _buildStatusBadge(isMarkedRemoved),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isMarkedRemoved
                    ? 'Old image will be deleted when you save'
                  : subtitle,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  _buildImageActions(slot: slot, title: title, hasImage: hasImage),
                ],
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildTextField({
      required TextEditingController controller,
      required String label,
      required String hint,
      required IconData icon,
      TextInputType keyboardType = TextInputType.text,
      TextCapitalization textCapitalization = TextCapitalization.none,
      int maxLines = 1,
      String? Function(String?)? validator,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          maxLines: maxLines,
          validator: validator,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: Icon(icon, color: Colors.deepOrange),
            suffixIcon: controller.text.isNotEmpty
            ? IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: 'Clear',
              onPressed: () => controller.clear(),
            )
            : null,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.deepOrange, width: 1.5),
            ),
          ),
        ),
      );
    }

    @override
    Widget build(BuildContext context) {
      final formattedTime = _formatUpdatedAt(_updatedAt);

      return PopScope(
        canPop: false,
        onPopInvoked: (bool didPop) {
          if (didPop) return;
          _handleBack();
        },
        child: Scaffold(
          backgroundColor: Colors.grey[100],
          appBar: AppBar(
            title: const Text('App Settings'),
            backgroundColor: Colors.deepOrange,
            foregroundColor: Colors.white,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _handleBack,
              ),
              actions: [
                if (!_isLoading)
                  TextButton.icon(
                    onPressed: (_hasChanges && !_isSaving) ? _saveSettings : null,
                    icon: const Icon(Icons.save_outlined, color: Colors.white, size: 18),
                    label: Text(
                      'Save',
                      style: TextStyle(
                        color: _hasChanges ? Colors.white : Colors.white54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
          ),
          body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.deepOrange))
          : Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSectionTitle('Branding & Images', Icons.palette_outlined),
                _buildWideImageCard(
                  slot: 'appLogo',
                  title: 'App Logo (Wide)',
                  subtitle: 'Full-length horizontal logo for drawer & receipts',
                  savedPath: _savedLogoPath,
                  pendingFile: _pendingLogoFile,
                  isMarkedRemoved: _removeLogo,
                  fallbackIcon: Icons.storefront_outlined,
                  previewHeight: 96,
                  fit: BoxFit.contain,
                  previewPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                _buildWideImageCard(
                  slot: 'appBanner',
                  title: 'App Banner Image',
                  subtitle: 'Wide cover banner for drawer header & promotions',
                  savedPath: _savedBannerPath,
                  pendingFile: _pendingBannerFile,
                  isMarkedRemoved: _removeBanner,
                  fallbackIcon: Icons.panorama_outlined,
                  previewHeight: 150,
                  fit: BoxFit.cover,
                ),
                _buildCompactImageCard(
                  slot: 'appIcon',
                  title: 'App Icon (Short Icon)',
                  subtitle: 'Compact square icon for top bar & badges',
                  savedPath: _savedIconPath,
                  pendingFile: _pendingIconFile,
                  isMarkedRemoved: _removeIcon,
                  fallbackIcon: Icons.apps_rounded,
                  fit: BoxFit.cover,
                ),
                _buildCompactImageCard(
                  slot: 'ownerPhoto',
                  title: 'Owner Photo',
                  subtitle: 'Profile photo for shop owner',
                  savedPath: _savedOwnerPath,
                  pendingFile: _pendingOwnerFile,
                  isMarkedRemoved: _removeOwner,
                  fallbackIcon: Icons.person_outline,
                  isCircular: true,
                  fit: BoxFit.cover,
                ),
                _buildCompactImageCard(
                  slot: 'externalQrImage',
                  title: 'External QR Image',
                  subtitle: 'Payment, review or website QR code',
                  savedPath: _savedQrPath,
                  pendingFile: _pendingQrFile,
                  isMarkedRemoved: _removeQr,
                  fallbackIcon: Icons.qr_code_2_outlined,
                  fit: BoxFit.contain,
                ),
                _buildCompactImageCard(
                  slot: 'shopStampImage',
                  title: 'Shop Stamp Image',
                  subtitle: 'Official shop stamp or seal for bills & receipts',
                  savedPath: _savedStampPath,
                  pendingFile: _pendingStampFile,
                  isMarkedRemoved: _removeStamp,
                  fallbackIcon: Icons.approval_outlined,
                  fit: BoxFit.contain,
                ),

                const SizedBox(height: 8),
                _buildSectionTitle('Shop Details', Icons.store_outlined),
                _buildTextField(
                  controller: _shopNameCtrl,
                  label: 'Shop Name',
                  hint: 'e.g. Asha Grill House',
                  icon: Icons.badge_outlined,
                ),
                _buildTextField(
                  controller: _ownerNameCtrl,
                  label: 'Owner Name',
                  hint: 'e.g. Biggyan Das',
                  icon: Icons.person_pin_outlined,
                ),
                _buildTextField(
                  controller: _shortDescCtrl,
                  label: 'Short Description',
                  hint: 'e.g. Expert Craftsmanship Since 2015',
                  icon: Icons.short_text_rounded,
                ),
                _buildTextField(
                  controller: _shopPhoneCtrl,
                  label: 'Shop Phone Number',
                  hint: 'e.g. +91 98765 43210',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: _validatePhone,
                ),
                _buildTextField(
                  controller: _shopEmailCtrl,
                  label: 'Shop Email',
                  hint: 'e.g. shop@example.com',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: _validateEmail,
                ),
                _buildTextField(
                  controller: _shopAddressCtrl,
                  label: 'Shop Address',
                  hint: 'Full street address, city, PIN',
                  icon: Icons.location_on_outlined,
                  maxLines: 2,
                ),
                _buildTextField(
                  controller: _shopDescCtrl,
                  label: 'Shop Description',
                  hint: 'Detailed description of your shop and services',
                  icon: Icons.description_outlined,
                  maxLines: 3,
                ),

                const SizedBox(height: 8),
                _buildSectionTitle('Billing & Tax', Icons.receipt_long_outlined),
                _buildTextField(
                  controller: _upiIdCtrl,
                  label: 'UPI ID',
                  hint: 'e.g. ashagrillhouse@upi',
                  icon: Icons.account_balance_wallet_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: _validateUpi,
                ),
                _buildTextField(
                  controller: _gstNumberCtrl,
                  label: 'GST Number (GSTIN)',
                  hint: 'e.g. 19AAAAA0000A1Z5',
                  icon: Icons.verified_outlined,
                  textCapitalization: TextCapitalization.characters,
                  validator: _validateGst,
                ),

                const SizedBox(height: 8),
                _buildSectionTitle('Web & Social Links', Icons.link_outlined),
                _buildTextField(
                  controller: _galleryLinkCtrl,
                  label: 'Gallery Web Link',
                  hint: 'https://example.com/gallery',
                  icon: Icons.collections_outlined,
                  keyboardType: TextInputType.url,
                  validator: _validateUrl,
                ),
                _buildTextField(
                  controller: _websiteLinkCtrl,
                  label: 'Website Link',
                  hint: 'https://example.com',
                  icon: Icons.language_outlined,
                  keyboardType: TextInputType.url,
                  validator: _validateUrl,
                ),
                _buildTextField(
                  controller: _socialLink1Ctrl,
                  label: 'Social Link 1',
                  hint: 'e.g. https://facebook.com/yourshop',
                  icon: Icons.share_outlined,
                  keyboardType: TextInputType.url,
                  validator: _validateUrl,
                ),
                _buildTextField(
                  controller: _socialLink2Ctrl,
                  label: 'Social Link 2',
                  hint: 'e.g. https://instagram.com/yourshop',
                  icon: Icons.public_outlined,
                  keyboardType: TextInputType.url,
                  validator: _validateUrl,
                ),

                if (formattedTime.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 12),
                    child: Text(
                      'Last updated: $formattedTime',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ),
              ],
            ),
          ),
          bottomNavigationBar: _isLoading
          ? null
          : SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 8,
                    offset: Offset(0, -2),
                  ),
                ],
              ),
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: (_hasChanges && !_isSaving) ? _saveSettings : null,
                  icon: _isSaving
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                  : const Icon(Icons.save_rounded),
                  label: Text(
                    _isSaving
                    ? 'Saving...'
                  : (_hasChanges ? 'Save Settings' : 'All Changes Saved'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange,
                    foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      disabledForegroundColor: Colors.grey.shade600,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
}
