
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'transaction_page.dart';
import '../db_helper.dart';
import '../models/customer.dart';
import 'dart:convert';
import '../utils/sms_helper.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:call_log/call_log.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import "customer_receipt_page.dart";

import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:screenshot/screenshot.dart';
import 'package:flutter_linkify/flutter_linkify.dart';

import '../backup_service.dart'; // Adjust path if needed

class CustomerDetailPage extends StatefulWidget {
  final Customer c;

  CustomerDetailPage({required this.c});

  @override
  _CustomerDetailPageState createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> {
  List<String> imgs = [];
  final ImagePicker _picker = ImagePicker();
  bool _hasModifiedData = false;
  double _totalPaid = 0.0;
  List<Map<String, dynamic>> _messages = []; // To store message history
  bool _isPinned = false;
  Map<String, dynamic> _dueHistory = {}; // 🔴 Add this line
  bool _showDueHistory = false; // 🔴 Add this line for the dropdown toggle
  bool _showMessageHistory = false; // 🔴 Add this line for the message history dropdown toggle

  @override
  void initState() {
    super.initState();
    _loadImages();
    _refreshCustomerData();
  }

  String _formatMoney(double amount) {
    final formatter = NumberFormat('#,##,##0.##', 'en_IN'); // Indian Comma System
    return formatter.format(amount);
  }

  String _formatDateString(String dateString) {
    if (dateString.isEmpty) return 'Unknown Date';
    try {
      // Try standard Dart parsing first (for ISO8601 strings)
      DateTime dt = DateTime.parse(dateString);
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    } catch (e) {
      try {
        // If standard fails, parse your specific format: "5-6-2026 19:36"
        DateTime dt = DateFormat('d-M-yyyy HH:mm').parse(dateString);
        return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
      } catch (e2) {
        // If everything fails, return the original string
        return dateString;
      }
    }
  }





  // --- PASTE THIS NEW FUNCTION ---
  Future<Map<String, dynamic>?> _fetchFullReceiptDetails(String targetBillId) async {
    try {
      print("🔍 [DEBUG] Fetching exact receipt. Customer ID: ${widget.c.id}, Row/Bill ID: $targetBillId");

      // 1. Fetch exactly the one row from the database
      String? rawJsonStr = await DBHelper.getSpecificReceiptCalculation(widget.c.id!, targetBillId);

      if (rawJsonStr == null || rawJsonStr.trim().isEmpty) {
        print("❌ [DEBUG] Database returned NULL for Bill ID: $targetBillId");
        return null;
      }

      // 2. It's a clean, single JSON object now. Decode it directly.
      Map<String, dynamic> targetBill = jsonDecode(rawJsonStr);

      // 3. Ensure items list is parsed
      if (targetBill['items'] is String) {
        targetBill['items'] = jsonDecode(targetBill['items']);
      }
      List itemsList = targetBill['items'] ?? [];

      // 4. Calculate total purely from this specific bill's items
      double calculatedTotal = 0.0;
      for (var item in itemsList) {
        calculatedTotal += double.tryParse(item['totalPrice']?.toString() ?? '0') ?? 0.0;
      }

      // 5. Attach required UI fields
      targetBill['billId'] = targetBillId;
      targetBill['totalAmount'] ??= calculatedTotal;
      targetBill['grandTotal'] ??= calculatedTotal;
      targetBill['customerName'] ??= (widget.c.name ?? '');
      targetBill['date'] ??= targetBill['date'] ?? DateTime.now().toIso8601String();

      print("✅ [DEBUG] Successfully parsed single receipt. Items: ${itemsList.length}, Total: $calculatedTotal");
      return targetBill;

    } catch (e) {
      print("❌ [DEBUG] Error parsing receipt JSON: $e");
    }
    return null;
  }




  // Check if item string represents a receipt
  bool _isReceipt(String item) => item.startsWith('<receipt>');



  // Parse bill ID, amount, and date from receipt format: <receipt>billId&amount&dateStamp</receipt>
  Map<String, String> _parseReceiptData(String item) {
    // Remove both opening and closing tags
    String content = item.replaceAll('<receipt>', '').replaceAll('</receipt>', '');
    List<String> parts = content.split('&');
    return {
      'billId': parts.isNotEmpty ? parts[0] : '',
      'amount': parts.length > 1 ? parts[1] : '0',
      'date': parts.length > 2 ? parts[2] : '',
    };
  }






  // --- REPLACEMENT RECEIPT DIALOG FUNCTION (FULL SCREEN ZOOM EFFECT) ---
  void _showReceiptDialog(BuildContext context, String receiptItem) {
    final basicData = _parseReceiptData(receiptItem);
    String billId = basicData['billId'] ?? '';
    String basicAmountStr = basicData['amount'] ?? '0';
    String fallbackDate = basicData['date'] ?? '';

    debugPrint(fallbackDate);

    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero, // Removes the 4-side gap for full-screen zoom
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        child: Stack(
          children: [
            // Full-screen viewport allowing unclipped zooming across the screen
            SizedBox(
              width: MediaQuery.of(context).size.width,
              height: MediaQuery.of(context).size.height,


//               child: InteractiveViewer(
//                 panEnabled: true,
//                 minScale: 0.5,
//                 maxScale: 6.0,
//                 clipBehavior: Clip.none, // Allows zooming beyond bounds like normal images
//                 child: Center(
//                   child: Container(
//                     width: MediaQuery.of(context).size.width * 0.92,
//                     constraints: BoxConstraints(
//                       maxHeight: MediaQuery.of(context).size.height * 0.85,
//                     ),
//                     padding: const EdgeInsets.all(20),
//
                  child: InteractiveViewer(
                    constrained: false, // long receipt: 1 finger = scroll, 2 fingers = zoom
                    panEnabled: true,
                    scaleEnabled: true,
                    minScale: 0.5,
                    maxScale: 6.0,
                    boundaryMargin: const EdgeInsets.all(24),
                    child: Container(
                      width: MediaQuery.of(context).size.width,
                      constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height),
                      alignment: Alignment.center, // short receipts stay in the middle
                      child: Container(
                        width: MediaQuery.of(context).size.width * 0.94,
                        padding: const EdgeInsets.all(20),


                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: FutureBuilder<Map<String, dynamic>?>(
                      future: _fetchFullReceiptDetails(billId),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const SizedBox(
                            height: 250,
                            child: Center(child: CircularProgressIndicator(color: Colors.teal)),
                          );
                        }

                        if (snapshot.hasError || snapshot.data == null) {
                          return SizedBox(
                            height: 200,
                            child: Center(
                              child: Text(
                                "Receipt #$billId not found in records.",
                                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                              ),
                            ),
                          );
                        }

                        final billData = snapshot.data!;
                         //debugPrint("XXXXXXXXXXXXXXXXXXXX "+ billData['date']);
                        List<dynamic> items = billData['items'] ?? [];
                        // rawDate = billData['date'] ?? fallbackDate;
                        String billDate = fallbackDate; // Formats the actual creation date

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header Section
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Icon(Icons.receipt_long_rounded, color: Colors.teal, size: 32),
                                Text("Bill #$billId", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.teal)),
                              ],
                            ),
                            const Divider(height: 20, thickness: 1.5),
                            Text("Customer: ${widget.c.name}", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                            Text("Date: $billDate", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 10),

                            // Table Headers
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("ITEM DETAILS", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal)),
                                Text("AMOUNT", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal)),
                              ],
                            ),
                            const Divider(height: 10, thickness: 1),

                            // // Scrollable Items Section
                            // Flexible(
                            //   child: SingleChildScrollView(
                            //     child: Column(
                            //       children: items.asMap().entries.map((entry) {

                            // Items Section (no inner scroll)
                            Column(
                              children: items.asMap().entries.map((entry) {

                                    int index = entry.key;
                                    var item = entry.value;

                                    String itemName = item['name']?.toString() ?? 'Unknown Item';
                                  double itemPrice = double.tryParse(item['totalPrice']?.toString() ?? '0') ?? 0.0;
                                  String historyText = item['history']?.toString() ?? '';

                                  String qty = item['prePriceQty']?.toString() ?? '';
                                  String unit = item['originalUnit']?.toString() ?? '';
                                  String rate = item['rate']?.toString() ?? '';

                                  Color rowBgColor = index % 2 == 0
                                  ? Colors.grey.shade100
                                  : Colors.white;

                                  return Container(
                                    decoration: BoxDecoration(
                                      color: rowBgColor,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.grey.shade400, width: 0.5),
                                    ),
                                    margin: const EdgeInsets.symmetric(vertical: 2.0),
                                    padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 5.0),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    itemName,
                                                    style: const TextStyle(
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.bold,
                                                      color: Colors.black87,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    "$qty $unit × $rate টাকা",
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w600,
                                                      color: Colors.teal.shade700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              "${_formatMoney(itemPrice)} টাকা",
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.black,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (historyText.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade50,
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: Colors.green.shade50, width: 0.5),
                                            ),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Icon(Icons.history, size: 14, color: Colors.amber.shade800),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    historyText,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.lightGreen.shade900,
                                                      fontStyle: FontStyle.italic,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );

                            //       }).toList(),
                            //     ),
                            //   ),
                            // ),

                              }).toList(),
                            ),

                            const Divider(height: 15, thickness: 1.5),

                            // Total Section
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.teal.shade200),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text("Total Bill Amount", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                  Text(
                                    "${_formatMoney(double.tryParse(basicAmountStr) ?? 0.0)} টাকা",
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal, fontSize: 16),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            // Close Button
            Positioned(
              top: 40,
              right: 20,
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.7),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 24),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }








  // ==========================================================
  // SAVE AND DELETE CONTACTS LOGIC (WITH WARNINGS)
  // ==========================================================

  Future<void> _saveToPhoneContacts() async {
    if (widget.c.phone.isEmpty) return;

    // 🛑 CONFIRMATION DIALOG WITH OVERWRITE WARNING
    bool confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.blue),
            SizedBox(width: 8),
            Text("Save Contact?"),
          ],
        ),
        content: Text("আপনি কি ${widget.c.name} সংরক্ষণ করতে নিশ্চিত?\n\n⚠️ সতর্কীকরণ: যদি এই নম্বরটি ইতিমধ্যেই অন্য কোনো নামে সংরক্ষিত থাকে, তাহলে এটি আপনার ডিভাইসে পূর্ববর্তী নম্বরটিকে ওভাররাইট করবে অথবা একটি ডুপ্লিকেট কন্ট্যাক্ট তৈরি করবে।"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("CANCEL", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("SAVE"),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    if (await FlutterContacts.requestPermission()) {
      try {
        final newContact = Contact()
        ..name.first = widget.c.name
        ..phones = [Phone(widget.c.phone)];

        await newContact.insert();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("${widget.c.name} saved to phone contacts!"), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to save: $e")));
      }
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Contacts permission denied")));
    }
  }

  Future<void> _deleteFromPhoneContacts() async {
    if (widget.c.phone.isEmpty) return;

    // 🛑 CONFIRMATION DIALOG WITH DELETION WARNING
    bool confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text("Delete Contact?"),
          ],
        ),
        content: Text("⚠️ সতর্কীকরণ: এটি আপনার ফোনের স্টোরেজ ডিরেক্টরি থেকে '${widget.c.name}'-এর জন্য সংরক্ষিত সংশ্লিষ্ট কন্ট্যাক্টটি স্থায়ীভাবে মুছে ফেলবে।"),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("CANCEL", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("DELETE"),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    if (await FlutterContacts.requestPermission()) {
      try {
        final contacts = await FlutterContacts.getContacts(withProperties: true);
        String targetPhone = widget.c.phone.replaceAll(RegExp(r'\D'), '');

        Contact? contactToDelete;
        for (var contact in contacts) {
          for (var phone in contact.phones) {
            if (phone.number.replaceAll(RegExp(r'\D'), '').endsWith(targetPhone)) {
              contactToDelete = contact;
              break;
            }
          }
          if (contactToDelete != null) break;
        }

        if (contactToDelete != null) {
          await contactToDelete.delete();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text("${widget.c.name} deleted from phone!"), backgroundColor: Colors.redAccent),
            );
          }
        } else {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Contact not found in phone")));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to delete: $e")));
      }
    }
  }






  // 🔴 ADD THIS FUNCTION to handle history deletion with a confirm dialog
  Future<void> _deleteDueHistory(String timestampKey) async {
    bool confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Delete History?"),
        content: const Text("Are you sure you want to delete this due history entry?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("CANCEL", style: TextStyle(color: Colors.grey))
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("DELETE")
          ),
        ],
      )
    ) ?? false;

    if (confirm) {
      await DBHelper.deleteCustomerDueHistory(widget.c.id!, timestampKey);

      BackupService.autoBackupOnAppOpen(); // <-- ADD THIS LINE

      final updatedHistory = await DBHelper.getCustomerDueHistory(widget.c.id!);
      setState(() {
        _dueHistory = updatedHistory;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("History entry deleted"), backgroundColor: Colors.redAccent));
      }
    }
  }




  // ==========================================================
  // 📤 SHARE CUSTOMER PROFILE DETAILS & TRANSACTIONS WITH IMAGES
  // ==========================================================
  // Future<void> _shareCustomerDetails() async {
  //   try {
  //     // Fetch latest transactions for this customer from database
  //     final transactions = await DBHelper.getTransactions(widget.c.id!);
  //
  //     // Construct professional, easy-to-read text summary
  //     StringBuffer sb = StringBuffer();
  //     sb.writeln("Dear ${widget.c.name}");
  //
  //     // // Handle optional contact/address info dynamically
  //     // List<String> contactInfo = [];
  //     // if (widget.c.address.trim().isNotEmpty) {
  //     //   contactInfo.add("📍 ${widget.c.address.trim()}");
  //     // }
  //     // if (widget.c.phone.trim().isNotEmpty) {
  //     //   contactInfo.add("📞 ${widget.c.phone.trim()}");
  //     // }
  //     // if (contactInfo.isNotEmpty) {
  //     //   sb.writeln(contactInfo.join(", "));
  //     // }
  //     sb.writeln(); // Add line gap
  //
  //     // Skip transaction details section completely if there are no records
  //     if (transactions.isNotEmpty && _totalPaid > 0) {
  //       sb.writeln("✅ You already paid Rs. ${_totalPaid.toStringAsFixed(2)} on");
  //       for (var t in transactions) {
  //         String date = t['date'] ?? '';
  //         String amount = t['amount']?.toString() ?? '0';
  //         sb.writeln("date: $date : Rs. $amount");
  //       }
  //       sb.writeln(); // Add line gap
  //     }
  //
  //     double actualDue = double.tryParse(widget.c.due) ?? 0;
  //     double displayDue = actualDue < 0 ? 0.0 : actualDue;
  //     sb.writeln("💰 Your current due is : Rs. ${displayDue.toStringAsFixed(2)}");
  //     sb.writeln();
  //
  //     sb.writeln("Pay your due online amount on upi id: ashagrillhouse@upi For any queries contact us.");
  //     sb.writeln("-- Asha Grill House");
  //
  //     String shareMessageText = sb.toString();
  //
  //     // Collect any valid active attached image files
  //     List<XFile> xFilesToShare = [];
  //     for (String imgPath in imgs) {
  //       if (imgPath.trim().isNotEmpty) {
  //         File physicalFile = File(imgPath.trim());
  //         if (await physicalFile.exists()) {
  //           xFilesToShare.add(XFile(imgPath.trim()));
  //         }
  //       }
  //     }
  //
  //     // 🛠️ NEW LOGIC: Send text and images together automatically
  //     if (xFilesToShare.isNotEmpty) {
  //       // This will send the text and images directly.
  //       // Note: WhatsApp might duplicate this text as a caption on every image.
  //       await Share.shareXFiles(xFilesToShare, text: shareMessageText);
  //     } else {
  //       // No images, just share the text
  //       await Share.share(shareMessageText);
  //     }
  //
  //   } catch (e) {
  //     if (context.mounted) {
  //       ScaffoldMessenger.of(context).showSnackBar(
  //         SnackBar(content: Text("Error generating share card: $e"), backgroundColor: Colors.redAccent),
  //       );
  //     }
  //   }
  // }



  // Add this controller at the top of your state class variables
  final ScreenshotController _screenshotController = ScreenshotController();

  MemoryImage? _logoProvider;
  String? _loadedLogoPath;

  Future<void> _ensureLogoLoaded({String? customLogoPath}) async {
    final String path = (customLogoPath ?? '').trim();

    try {
      if (_logoProvider == null || _loadedLogoPath != path) {
        Uint8List? bytes;

        if (path.isNotEmpty) {
          final file = File(path);
          if (await file.exists()) {
            bytes = await file.readAsBytes();
          }
        }

        if (bytes == null || bytes.isEmpty) {
          final ByteData data =
          await rootBundle.load('assets/images/app_icon.png');
          bytes = data.buffer.asUint8List();
        }

        _logoProvider = MemoryImage(bytes);
        _loadedLogoPath = path;
      }

      if (mounted && _logoProvider != null) {
        await precacheImage(_logoProvider!, context);
      }
    } catch (e) {
      debugPrint("Logo preload failed: $e");
    }
  }




  // ==========================================================
  // 📤 SHARE CUSTOMER PROFILE DETAILS & TRANSACTIONS WITH IMAGES
  // ==========================================================

  Future<void> _shareCustomerDetails() async {
    // Start with all available items selected by default
    List<String> selectedShareItems = List.from(imgs);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(20),
              height: MediaQuery.of(context).size.height * 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Select items to share", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: imgs.isEmpty
                    ? const Center(child: Text("No images or receipts available."))
                    : ListView.builder(
                      itemCount: imgs.length,
                      itemBuilder: (context, index) {
                        String item = imgs[index];
                        bool isReceipt = _isReceipt(item);
                        bool isSelected = selectedShareItems.contains(item);

                        return CheckboxListTile(
                          activeColor: Colors.teal,
                          value: isSelected,
                          onChanged: (bool? val) {
                            setModalState(() {
                              if (val == true) {
                                selectedShareItems.add(item);
                              } else {
                                selectedShareItems.remove(item);
                              }
                            });
                          },
                          title: Text(isReceipt ? "Receipt" : "Physical Image", style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: isReceipt
                          ? Text("Bill ID: ${_parseReceiptData(item)['billId'] ?? ''}")
                          : const Text("Attached photo"),
                          secondary: isReceipt
                          ? const Icon(Icons.receipt_long, color: Colors.teal, size: 36)
                          : ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.file(
                              File(item),
                              width: 40,
                              height: 40,
                              fit: BoxFit.cover,
                              errorBuilder: (c, e, s) => const Icon(Icons.broken_image)
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.share),
                      label: const Text("SHARE SELECTED", style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () {
                        Navigator.pop(context);
                        _executeShare(selectedShareItems); // Process and share
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // --- CORE SHARE EXECUTION ---
  Future<void> _executeShare(List<String> selectedItems) async {
    final List<XFile> xFilesToShare = [];
    String shareMessageText = '';

    bool loadingDialogShown = false;
    Object? preparationError;

    try {
      // Show loading indicator
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => const Center(
          child: CircularProgressIndicator(color: Colors.teal),
        ),
      );

      loadingDialogShown = true;

      // Load dynamic shop settings
      final settings = await DBHelper.getAppSettings();
      final String savedShopName =
      settings['shopName']?.toString().trim() ?? '';
      final String shopName =
      savedShopName.isNotEmpty ? savedShopName : 'Asha Grill House';

      final String savedUpi = settings['upiId']?.toString().trim() ?? '';
      final String upiId =
      savedUpi.isNotEmpty ? savedUpi : 'ashagrillhouse@upi';

      // Prefer short square appIcon for the small receipt icon; fallback to appLogo
      final String savedAppIcon = settings['appIcon']?.toString().trim() ?? '';
      final String savedAppLogo = settings['appLogo']?.toString().trim() ?? '';
      final String iconPath =
      savedAppIcon.isNotEmpty ? savedAppIcon : savedAppLogo;

      // Get payment history
      final transactions = await DBHelper.getTransactions(widget.c.id!);

      // Calculate bill amounts
      final double actualDue =
      double.tryParse(widget.c.due.toString()) ?? 0.0;

      final double displayDue = actualDue < 0 ? 0.0 : actualDue;
      final double totalPaid = _totalPaid;
      final double totalBill = displayDue + totalPaid;

      // Create share message
      final StringBuffer sb = StringBuffer();
      sb.writeln();
      sb.writeln("Hi ${widget.c.name}");
      sb.writeln();

      sb.writeln(
        "🧾 *Total Bill Amount:* Rs. ${totalBill.toStringAsFixed(2)}",
      );

      sb.writeln(
        "💰 *Current Due:* Rs. ${displayDue.toStringAsFixed(2)}",
      );

      // Payment history
      if (transactions.isNotEmpty && totalPaid > 0) {
        sb.writeln(
          "✅ *Payment Received* (Total  Rs. "
          "${totalPaid.toStringAsFixed(2)})",
        );

        for (final t in transactions) {
          final String date = t['date']?.toString() ?? '';

          final double amount =
          double.tryParse(t['amount']?.toString() ?? '') ?? 0.0;

          sb.writeln(
            "- Rs. ${amount.toStringAsFixed(2)} on $date",
          );
        }

        sb.writeln();
      }

      sb.writeln("💳 *Pay your due via UPI*: $upiId");
      sb.writeln();
      sb.writeln("🔗 *View detailed bill here:* 👇");

      final String phone = widget.c.phone.trim();

      if (phone.isNotEmpty) {
        final String encodedPhone = Uri.encodeQueryComponent(phone);

        sb.writeln(
          "https://ashagrillhouse.github.io/site/bill.html?q=$encodedPhone",
        );
      } else {
        sb.writeln(
          "https://ashagrillhouse.github.io/site/bill.html",
        );
      }
      sb.writeln();
      sb.writeln("Thank you. Contact us for any queries");
      sb.writeln();
      sb.writeln(shopName);

      shareMessageText = sb.toString();

      // Process selected items
      for (final item in selectedItems) {
        final String path = item.trim();

        if (path.isEmpty) continue;

        if (_isReceipt(path)) {
          // Generate temporary receipt image with dynamic shop name & icon
          final XFile? receiptImg = await _generateReceiptImage(
            path,
            shopName: shopName,
            customLogoPath: iconPath,
          );

          if (receiptImg != null) {
            xFilesToShare.add(receiptImg);
          }
        } else {
          // Check existing physical file
          final File physicalFile = File(path);

          if (await physicalFile.exists()) {
            xFilesToShare.add(XFile(path));
          }
        }
      }
    } catch (e) {
      preparationError = e;
    } finally {
      // Close only the loading dialog opened by this method
      if (loadingDialogShown && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }

    if (!mounted) return;

    // Report any error while preparing the share
    if (preparationError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Error generating share card: $preparationError",
          ),
          backgroundColor: Colors.redAccent,
        ),
      );

      return;
    }

    // Trigger sharing separately from loading-dialog handling
    try {
      if (xFilesToShare.isNotEmpty) {
        await Share.shareXFiles(
          xFilesToShare,
          text: shareMessageText,
        );
      } else {
        await Share.share(shareMessageText);
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error sharing: $e"),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }



  // --- CONVERT RECEIPT DATA TO COMPACT IMAGE ---
  Future<XFile?> _generateReceiptImage(
    String receiptItem, {
      required String shopName,
      String? customLogoPath,
    }) async {
      final basicData = _parseReceiptData(receiptItem);
      String billId = basicData['billId'] ?? '';
      String basicAmountStr = basicData['amount'] ?? '0';
      String fallbackDate = basicData['date'] ?? '';

      final billData = await _fetchFullReceiptDetails(billId);
      if (billData == null) return null;

      await _ensureLogoLoaded(customLogoPath: customLogoPath);

      List<dynamic> items = billData['items'] ?? [];
      String billDate = fallbackDate;

      // High-density compact receipt widget with proper table & safe logo
      Widget receiptWidget = Material(
        color: Colors.white,
        child: Directionality(
          textDirection: ui.TextDirection.ltr,
          child: Container(
            width: 450,
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // --- HEADER ROW (SAFE LOGO & BILL INFO) ---
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.teal.shade200,
                                width: 1,
                              ),
                            ),
                            child: ClipOval(
                              child: _logoProvider != null
                              ? Image(
                                image: _logoProvider!,
                                width: 34,
                                height: 34,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              )
                              : const Icon(
                                Icons.store_rounded,
                                color: Colors.teal,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              shopName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          "Bill #$billId",
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        Text(
                          billDate,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

              // Customer Details
              Text("Name: ${widget.c.name}, Phone: ${widget.c.phone==''?'Not avilable':widget.c.phone}", style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black87)),
              const SizedBox(height: 12),

              // --- PROPER COLORED TABLE ---
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.teal.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Column(
                    children: [
                      // Table Header
                      Container(
                        color: Colors.teal.shade600,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: const Row(
                          children: [
                            Expanded(flex: 5, child: Text("ITEM", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white))),
                            Expanded(flex: 4, child: Text("QTY × RATE", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white))),
                            Expanded(flex: 3, child: Text("AMOUNT", textAlign: TextAlign.right, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white))),
                          ],
                        ),
                      ),

                      // Table Rows
                      ...items.asMap().entries.map((entry) {
                        int index = entry.key;
                        var item = entry.value;

                        String itemName = item['name']?.toString() ?? 'Unknown';
                      double itemPrice = double.tryParse(item['totalPrice']?.toString() ?? '0') ?? 0.0;
                      String qty = item['prePriceQty']?.toString() ?? '';
                      String unit = item['originalUnit']?.toString() ?? '';
                      String rate = item['rate']?.toString() ?? '';

                      Color rowColor = index % 2 == 0 ? Colors.white : Colors.teal.shade50.withOpacity(0.6);

                      return Container(
                        color: rowColor,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Text(
                                itemName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.black87),
                              ),
                            ),
                            Expanded(
                              flex: 6,
                              child: Text(
                                "$qty $unit × $rate ₹",
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                "${_formatMoney(itemPrice)} ₹",
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black),
                              ),
                            ),
                          ],
                        ),
                      );
                      }).toList(),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // --- COMPACT TOTAL FOOTER ---
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.teal.shade700,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(color: Colors.teal.shade200, blurRadius: 4, offset: const Offset(0, 2))
                  ]
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("Total Bill Amount", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white)),
                    Text("${_formatMoney(double.tryParse(basicAmountStr) ?? 0.0)} টাকা", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 15)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final Uint8List imageBytes = await _screenshotController.captureFromWidget(
        receiptWidget,
        delay: const Duration(milliseconds: 400), // gives time for first paint
        pixelRatio: 3.0,                          // sharper image on WhatsApp
        context: context,
      );

      final directory = await getTemporaryDirectory();
      //final imagePath = await File('${directory.path}/receipt_share_$billId.png').create();
      final imagePath = await File('${directory.path}/receipt_share_${billId}_${DateTime.now().millisecondsSinceEpoch}.png').create();
      await imagePath.writeAsBytes(imageBytes);
      return XFile(imagePath.path);
    } catch (e) {
      debugPrint("Error generating temporary receipt image: $e");
      return null;
    }
  }





























  void _loadImages() {
    imgs = widget.c.images.split(",").where((s) => s.trim().isNotEmpty).toList();
  }

  Future<void> _refreshCustomerData() async {
    if (widget.c.id == null) return;

    try {
      final transactions = await DBHelper.getTransactions(widget.c.id!);
      double total = 0.0;

      for (var t in transactions) {
        double? amount = double.tryParse(t['amount'].toString());
        if (amount != null) {
          total += amount;
        }
      }

      final allCustomers = await DBHelper.getCustomers();
      final updatedCustomer = allCustomers.firstWhere((cust) => cust.id == widget.c.id);


      // NEW: Fetch messages for this customer
      final messageHistory = await DBHelper.getMessages(widget.c.id!);

      // // NEW: Check if this customer is pinned
      // final pinned = await DBHelper.isCustomerPinned(widget.c.id!);
      //
      // setState(() {
      //   _totalPaid = total;
      //   widget.c.due = updatedCustomer.due;
      //   _messages = messageHistory; // Update the list
      //   _isPinned = pinned; // Update pin status
      // });
      // NEW: Check if this customer is pinned
      final pinned = await DBHelper.isCustomerPinned(widget.c.id!);

      // 🔴 ADD THIS: Fetch due history
      final dueHistory = await DBHelper.getCustomerDueHistory(widget.c.id!);

      setState(() {
        _totalPaid = total;
        widget.c.due = updatedCustomer.due;
        _messages = messageHistory;
        _isPinned = pinned;
        _dueHistory = dueHistory; // 🔴 ADD THIS inside setState
      });




    } catch (e) {
      debugPrint("Error refreshing customer data: $e");
    }
  }



  Future<void> _togglePin() async {
    if (_isPinned) {
      await DBHelper.unpinCustomer(widget.c.id!);
      setState(() => _isPinned = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Customer unpinned.")));
    } else {
      // Check limit before asking confirmation
      int count = await DBHelper.getPinCount();
      if (count >= 3) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Maximum 3 customers can be pinned!"),
          backgroundColor: Colors.redAccent,
        ));
        return;
      }

      bool confirm = await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text("Pin Customer?"),
          content: const Text("This customer will be pinned to the top of your list."),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("CANCEL")),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("CONFIRM PIN", style: TextStyle(fontWeight: FontWeight.bold))
            ),
          ],
        ),
      ) ?? false;

      if (confirm) {
        await DBHelper.pinCustomer(widget.c.id!);
        setState(() => _isPinned = true);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Customer pinned successfully!")));
      }
    }
  }



  // 📞 FETCH RECENT CALLS (For Edit Profile Bottom Sheet)
  Future<void> _showRecentCalls(BuildContext sheetContext, TextEditingController phoneController) async {
    PermissionStatus status = await Permission.phone.request();

    if (status.isGranted) {
      Iterable<CallLogEntry> entries = await CallLog.get();

      if (!sheetContext.mounted) return;

      showModalBottomSheet(
        context: sheetContext,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (context) {
          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Recent Calls",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: entries.length > 20 ? 20 : entries.length,
                    itemBuilder: (context, index) {
                      CallLogEntry entry = entries.elementAt(index);

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.deepOrange.shade100,
                          child: const Icon(Icons.phone, color: Colors.deepOrange),
                        ),
                        title: Text(entry.name ?? "Unknown"),
                        subtitle: Text(entry.number ?? ""),
                        onTap: () {
                          if (entry.number != null) {
                            String cleanNumber = entry.number!.replaceAll(RegExp(r'\D'), '');
                            if (cleanNumber.length > 10) {
                              cleanNumber = cleanNumber.substring(cleanNumber.length - 10);
                            }

                            // Instantly update the text field
                            phoneController.text = cleanNumber;
                          }
                          Navigator.pop(context); // Close the call log list
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Call log permission denied", style: TextStyle(color: Colors.white)),
          backgroundColor: Colors.redAccent,
        )
      );
    }
  }




  Future<void> _updateImagesInDB() async {
    String newImageString = imgs.join(",");
    await DBHelper.updateCustomerImages(widget.c.id!, newImageString);

    BackupService.autoBackupOnAppOpen(); // <-- ADD THIS LINE

    setState(() {
      widget.c.images = newImageString;
      _hasModifiedData = true;
    });
  }

  void _showEditCustomerBottomSheet() {
    final TextEditingController nameCtrl = TextEditingController(text: widget.c.name);
    final TextEditingController phoneCtrl = TextEditingController(text: widget.c.phone);
    final TextEditingController addressCtrl = TextEditingController(text: widget.c.address);

    stt.SpeechToText speech = stt.SpeechToText();
    bool isListeningName = false;
    bool isListeningAddress = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            void listenToSpeech(TextEditingController controller, String field) async {
              bool isCurrentlyListening = field == 'name' ? isListeningName : isListeningAddress;

              if (!isCurrentlyListening) {
                bool available = await speech.initialize(
                  onError: (val) => print('Error: $val'),
                  onStatus: (val) => print('Status: $val'),
                );

                if (available) {
                  setModalState(() {
                    if (field == 'name') isListeningName = true;
                    if (field == 'address') isListeningAddress = true;
                  });
                    // 🔥 CHANGED: Added localeId to ensure it listens in Bengali
                    speech.listen(
                      localeId: "bn_IN",
                      onResult: (val) {
                        setModalState(() {
                          controller.text = val.recognizedWords;
                        });
                      }
                    );
                }
              } else {
                setModalState(() {
                  if (field == 'name') isListeningName = false;
                  if (field == 'address') isListeningAddress = false;
                });
                  speech.stop();
              }
            }

            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 20, right: 20, top: 16
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [

                    Container(
                      width: 50, height: 5,
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                    ),
                    const SizedBox(height: 20),
                    const Row(
                      children: [
                        Icon(Icons.edit_note_rounded, color: Colors.blue, size: 28),
                        SizedBox(width: 10),
                        Text("Edit Profile", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ],
                    ),


                    const SizedBox(height: 24),


                    // _buildStyledTextField(
                    //   nameCtrl, "Customer Name", Icons.person_outline,
                    //   hasMic: true,
                    //   isListening: isListeningName,
                    //   onMicTap: () => listenToSpeech(nameCtrl, 'name'),
                    // ),
                    // const SizedBox(height: 16),
                    //
                    // _buildStyledTextField(phoneCtrl, "Phone Number", Icons.phone_outlined, isPhone: true),
                    //
                    // const SizedBox(height: 16),
                    //
                    // _buildStyledTextField(
                    //   addressCtrl, "Address", Icons.location_on_outlined,
                    //   hasMic: true,
                    //   isListening: isListeningAddress,
                    //   onMicTap: () => listenToSpeech(addressCtrl, 'address'),
                    // ),

                    _buildStyledTextField(
                      nameCtrl, "Customer Name", Icons.person_outline,
                      hasMic: true,
                      isListening: isListeningName,
                      onMicTap: () => listenToSpeech(nameCtrl, 'name'),
                    ),
                    const SizedBox(height: 16),

                    // 🔥 UPDATED PHONE TEXT FIELD
                    _buildStyledTextField(
                      phoneCtrl, "Phone Number", Icons.phone_outlined,
                      isPhone: true,
                      hasCallLog: true,
                      onCallLogTap: () => _showRecentCalls(context, phoneCtrl), // Pass the inner context
                    ),
                    // 🔥 END OF UPDATE

                    const SizedBox(height: 16),
                    _buildStyledTextField(
                      addressCtrl, "Address", Icons.location_on_outlined,
                      hasMic: true,
                      isListening: isListeningAddress,
                      onMicTap: () => listenToSpeech(addressCtrl, 'address'),
                    ),

                    const SizedBox(height: 30),

                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 2,
                        ),
                        onPressed: () async {
                          String newName = nameCtrl.text.trim();
                          String newPhone = phoneCtrl.text.trim();
                          String newAddress = addressCtrl.text.trim();

                          if (newName.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Name cannot be empty!")));
                            return;
                          }

                          if (newName == widget.c.name && newPhone == widget.c.phone && newAddress == widget.c.address) {
                            Navigator.pop(context);
                            return;
                          }

                          bool exists = await DBHelper.customerExists(newName, newPhone, newAddress);
                          if (exists) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                content: Text("A customer with these exact details already exists!"),
                                backgroundColor: Colors.redAccent,
                              ));
                            }
                            return;
                          }

                          await DBHelper.updateCustomerDetails(widget.c.id!, newName, newPhone, newAddress);

                          BackupService.autoBackupOnAppOpen(); // <-- ADD THIS LINE

                          setState(() {
                            widget.c.name = newName;
                            widget.c.phone = newPhone;
                            widget.c.address = newAddress;
                            _hasModifiedData = true;
                          });

                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text("Customer updated successfully!"),
                              backgroundColor: Colors.green,
                            ));
                          }
                        },
                        child: const Text("SAVE CHANGES", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            );
          }
        );
      },
    ).whenComplete(() {
      speech.stop();
    });
  }

  // ==========================================================
  // 💰 UPDATE DUE AMOUNT BOTTOM SHEET
  // ==========================================================
  void _showUpdateDueBottomSheet() {
    final TextEditingController dueCtrl = TextEditingController();
    bool sendSMS = widget.c.phone.isNotEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,


      builder: (context) {
        return StatefulBuilder(
        builder: (context, setModalState) {
          double actualDue = double.tryParse(widget.c.due) ?? 0;
          double displayDue = actualDue > 0 ? actualDue : 0.0;
          double advanceAmount = actualDue < 0 ? actualDue.abs() : 0.0;

          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 20, right: 20, top: 16
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 50, height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Row(
                    children: [
                      Icon(Icons.currency_rupee_rounded, color: Colors.orange, size: 28),
                      SizedBox(width: 10),
                      Text("Update Due Amount", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),






                  // Show current due visually
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("বর্তমানে পাবেন", style: TextStyle(fontSize: 16, color: Colors.orange.shade900)),
                        // Text(
                        //   "${displayDue.toStringAsFixed(2)} ₹",
                        //   style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.orange.shade900)
                        // ),
                        Text(
                          "${_formatMoney(displayDue)} ₹",
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.orange.shade900)
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),








                  _buildStyledTextField(dueCtrl, "এখন এনার কাছে পাবেন", Icons.edit_note_rounded, isNumeric: true),
                  const SizedBox(height: 16),

                  // Send SMS Checkbox
                  if (widget.c.phone.isNotEmpty)
                    Row(
                      children: [
                        Checkbox(
                          value: sendSMS,
                          activeColor: Colors.orange.shade600,
                          onChanged: (v) => setModalState(() => sendSMS = v ?? false),
                        ),
                        const Text("Send SMS Notification", style: TextStyle(fontWeight: FontWeight.w500)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange.shade600,
                          foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 2,
                        ),
                        onPressed: () async {
                          if (dueCtrl.text.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter a new due amount.")));
                            return;
                          }

                          double? newAmount = double.tryParse(dueCtrl.text);
                          if (newAmount == null) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid number format.")));
                            return;
                          }

                          // Ask for confirmation
                          bool confirm = await showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              title: const Text("Confirm Update"),
                              content: Text("Are you sure you want to change the due amount to $newAmount ₹ ?"),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text("CANCEL", style: TextStyle(color: Colors.grey)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.orange.shade600,
                                    foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
                                  ),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text("UPDATE"),
                                ),
                              ],
                            ),
                          ) ?? false;

                          if (confirm) {
                            await DBHelper.updateCustomerDue(widget.c.id!, newAmount);

                            BackupService.autoBackupOnAppOpen(); // <-- ADD THIS LINE

                            // 🔴 2. ADD THIS LINE: Refreshes the page data instantly (including history)
                            await _refreshCustomerData();

                            // Send SMS if checked
                            if (sendSMS && widget.c.phone.isNotEmpty) {
                              final settings = await DBHelper.getAppSettings();
                              final String savedShopName =
                              settings['shopName']?.toString().trim() ?? '';
                              final String shopName = savedShopName.isNotEmpty
                              ? savedShopName
                              : 'Asha Grill House';

                              String? status = await DBHelper.getStatus();
                              String msg;

                              final String digits = widget.c.phone
                              .replaceAll(RegExp(r'\D'), '');
                              final String last10 = digits.length >= 10
                              ? digits.substring(digits.length - 10)
                              : digits;

                              if (status == "active") {
                                msg = "Dear ${widget.c.name}\n"
                                "Your due amount has been updated.\n"
                                "New Due Balance is Rs. $newAmount\n\n"
                                "- $shopName\n"
                                "View details: https://ashagrillhouse.github.io/site/bill.html?q=$last10";
                              } else {
                                msg = "Dear ${widget.c.name}\n"
                                "Your due amount has been updated.\n"
                                "New Due Balance is Rs. $newAmount\n\n"
                                "- $shopName";
                              }

                              String now =
                              "${DateTime.now().day}-${DateTime.now().month}-${DateTime.now().year} "
                              "${DateTime.now().hour}:${DateTime.now().minute}";

                                if (widget.c.id != null) {
                                  await DBHelper.insertMessage(
                                    widget.c.id!,
                                    msg,
                                    now,
                                  );
                                } else {
                                  debugPrint("Error: Customer ID is missing!");
                                }

                                await SmsHelper.sendSMS(
                                  phone: widget.c.phone,
                                  message: msg,
                                );
                            }

                            setState(() {
                              widget.c.due = newAmount.toStringAsFixed(2);
                              _hasModifiedData = true;
                            });


                            if (context.mounted) {
                              Navigator.pop(context); // Close bottom sheet
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text("Due amount updated!"), backgroundColor: Colors.green)
                              );
                            }
                          }
                        },
                        child: const Text("SAVE NEW AMOUNT", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
                      ),
                    ),
                    const SizedBox(height: 30),
                ],
              ),
            ),
          );
        }
        );
      },
    );
  }

  // Widget _buildStyledTextField(
  //   TextEditingController controller,
  //   String label,
  //   IconData icon,
  //   {bool isPhone = false, bool isNumeric = false, bool hasMic = false, bool isListening = false, VoidCallback? onMicTap}
  // ) {
  //   return TextField(
  //     controller: controller,
  //     keyboardType: isNumeric ? TextInputType.number : (isPhone ? TextInputType.phone : TextInputType.text),
  //     decoration: InputDecoration(
  //       labelText: label,
  //       prefixIcon: Icon(icon, color: Colors.grey.shade600),
  //       suffixIcon: hasMic
  //       ? IconButton(
  //         icon: Icon(isListening ? Icons.mic : Icons.mic_none_rounded),
  //         color: isListening ? Colors.red : Colors.blue,
  //         onPressed: onMicTap,
  //       )
  //       : null,
  //       filled: true,
  //       fillColor: Colors.grey.shade50,
  //       enabledBorder: OutlineInputBorder(
  //         borderRadius: BorderRadius.circular(16),
  //         borderSide: BorderSide(color: Colors.grey.shade300),
  //       ),
  //       focusedBorder: OutlineInputBorder(
  //         borderRadius: BorderRadius.circular(16),
  //         borderSide: const BorderSide(color: Colors.blue, width: 2),
  //       ),
  //     ),
  //   );
  // }


  Widget _buildStyledTextField(
    TextEditingController controller,
    String label,
    IconData icon,
    // 🔥 NEW PARAMETERS ADDED HERE:
    {bool isPhone = false, bool isNumeric = false, bool hasMic = false, bool isListening = false, VoidCallback? onMicTap, bool hasCallLog = false, VoidCallback? onCallLogTap}
  ) {
    return TextField(
      controller: controller,
      keyboardType: isNumeric ? TextInputType.number : (isPhone ? TextInputType.phone : TextInputType.text),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.grey.shade600),

        // 🔥 UPDATED SUFFIX ICON LOGIC:
        suffixIcon: hasMic
        ? IconButton(
          icon: Icon(isListening ? Icons.mic : Icons.mic_none_rounded),
          color: isListening ? Colors.red : Colors.blue,
          onPressed: onMicTap,
        )
        : hasCallLog
        ? IconButton(
          icon: const Icon(Icons.history_rounded, color: Colors.deepOrange),
          tooltip: "Fetch from call log",
          onPressed: onCallLogTap,
        )
        : null,

        filled: true,
        fillColor: Colors.grey.shade50,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.blue, width: 2),
        ),
      ),
    );
  }



  Future<String> _getDir() async {
    if (await Permission.manageExternalStorage.isDenied) {
      await Permission.manageExternalStorage.request();
    }
    if (await Permission.storage.isDenied) {
      await Permission.storage.request();
    }

    String? sdCardRootPath;
    String internalRootPath = '/storage/emulated/0';

    try {
      final List<Directory>? extDirs = await getExternalStorageDirectories();
      if (extDirs != null && extDirs.length > 1) {
        String appSpecificSdPath = extDirs[1].path;
        int androidIndex = appSpecificSdPath.indexOf('/Android/');
        if (androidIndex != -1) {
          sdCardRootPath = appSpecificSdPath.substring(0, androidIndex);
        }
      }
    } catch (e) {
      print("❌ Error finding SD card directories: $e");
    }

    Directory targetFolder;

    if (sdCardRootPath != null) {
      targetFolder = Directory("$sdCardRootPath/Pictures/.AshaGrillHouse/customers");
      try {
        if (!await targetFolder.exists()) {
          await targetFolder.create(recursive: true);
        }
        return targetFolder.path;
      } catch (e) {
        print("⚠️ OS Blocked SD Card 'Pictures' access: $e");
      }
    }

    targetFolder = Directory("$internalRootPath/Pictures/.AshaGrillHouse/customers");
    try {
      if (!await targetFolder.exists()) {
        await targetFolder.create(recursive: true);
      }
    } catch (e) {
      print("❌ CRITICAL ERROR creating folder in Internal Storage: $e");
    }

    return targetFolder.path;
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        imageQuality: 50,
        maxWidth: 1080,
        maxHeight: 1080,
      );

      if (image != null) {
        String permanentDirPath = await _getDir();
        String uniqueFileName = "CUST_${widget.c.id}_${DateTime.now().millisecondsSinceEpoch}.jpg";
        String permanentFilePath = "$permanentDirPath/$uniqueFileName";

        File cachedImage = File(image.path);
        await cachedImage.copy(permanentFilePath);

        setState(() => imgs.add(permanentFilePath));
        await _updateImagesInDB();

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Image saved successfully")));
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to pick/save image: $e")));
      }
    }
  }

  Future<void> _deleteImage(int index) async {
    bool confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Image?"),
        content: const Text("Are you sure you want to remove this image?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("CANCEL", style: TextStyle(color: Colors.grey))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("DELETE", style: TextStyle(color: Colors.red))),
        ],
      ),
    ) ?? false;

    if (confirm) {
      String pathToRemove = imgs[index];
      setState(() => imgs.removeAt(index));
      await _updateImagesInDB();

      try {
        final file = File(pathToRemove);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint("Error deleting file: $e");
      }
    }
  }

  Future<void> _deleteCustomer(BuildContext context) async {
    bool confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text("Delete Customer?"),
          ],
        ),
        content: Text("Are you sure you want to delete ${widget.c.name}? This will permanently remove all their details, images, and transaction history."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("CANCEL", style: TextStyle(color: Colors.black54))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("DELETE", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
        ],
      ),
    ) ?? false;

    // if (confirm) {
    //   for (String path in imgs) {
    //     if (path.isNotEmpty) {
    //       final file = File(path.trim());
    //       if (await file.exists()) await file.delete();
    //     }
    //   }
    //
    //   //second unpin if already pined
    //   if (_isPinned) {
    //     await DBHelper.unpinCustomer(widget.c.id!);
    //     setState(() => _isPinned = false);
    //     //ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Customer unpinned.")));
    //   }
    //
    //   await DBHelper.deleteCustomerCompletely(widget.c.id!);
    //
    //   if (context.mounted) {
    //     ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${widget.c.name} deleted successfully.")));
    //     Navigator.pop(context, true);
    //   }
    // }



    if (confirm) {
      // ✅ This successfully deletes all physical images from device storage
      for (String path in imgs) {
        if (path.isNotEmpty) {
          final file = File(path.trim());
          if (await file.exists()) await file.delete();
        }
      }

      // Unpin locally for UI state
      if (_isPinned) {
        await DBHelper.unpinCustomer(widget.c.id!);
        setState(() => _isPinned = false);
      }

      // ✅ This now triggers the updated global DB cleanup
      await DBHelper.deleteCustomerCompletely(widget.c.id!);

      BackupService.autoBackupOnAppOpen(); // <-- ADD THIS LINE

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${widget.c.name} deleted successfully.")));
        Navigator.pop(context, true);
      }
    }




  }





  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text("Add Photo", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.blue),
              title: const Text("Take a Picture"),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.purple),
              title: const Text("Choose from Gallery"),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double actualDue = double.tryParse(widget.c.due) ?? 0;
    double displayDue = actualDue > 0 ? actualDue : 0.0;
    double advanceAmount = actualDue < 0 ? actualDue.abs() : 0.0;


    return WillPopScope(
      onWillPop: () async {
        Navigator.pop(context, _hasModifiedData);
        return false;
      },
      child: Scaffold(
        backgroundColor: const Color(0xfff4f6fb),
        // appBar: AppBar(
        //   title: const Text("খদ্দেরের বিস্তারিত", style: TextStyle(fontWeight: FontWeight.w600)),
        //   backgroundColor: Colors.white,
        //   foregroundColor: Colors.black87,
        //     elevation: 0,
        //     actions: [
        //       IconButton(
        //         icon: Icon(
        //           _isPinned ? Icons.push_pin : Icons.push_pin_outlined,
        //           color: _isPinned ? Colors.blue : Colors.grey
        //         ),
        //         tooltip: "Pin Customer",
        //         onPressed: _togglePin,
        //       ),
        //       IconButton(
        //         icon: const Icon(Icons.delete_outline, color: Colors.red),
        //         tooltip: "Delete Customer",
        //         onPressed: () => _deleteCustomer(context),
        //       )
        //     ],
        // ),
        appBar: AppBar(
          title: const Text("খদ্দেরের বিস্তারিত", style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
            elevation: 0.5,
            actions: [
              // 📌 PIN BUTTON (Light Green when active)
              IconButton(
                onPressed: _togglePin,
                icon: Icon(
                  _isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                  color: _isPinned ? Colors.lightGreen : Colors.grey.shade400,
                  size: 26,
                ),
                tooltip: _isPinned ? "Unpin" : "Pin",
              ),

              // Spacing between buttons
              const SizedBox(width: 4),

              // 🗑️ DELETE BUTTON (Red and spaced from the edge)
              IconButton(
                onPressed: () => _deleteCustomer(context),
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 26),
                tooltip: "Delete",
              ),

              // Padding to keep it away from the very right edge
              const SizedBox(width: 12),
            ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 🔥 TOP CARD
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.red.shade400, Colors.red.shade300],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(color: Colors.red.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4))
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), shape: BoxShape.circle),
                      child: const Icon(Icons.person, color: Colors.white, size: 32),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.c.name,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          // const SizedBox(height: 4),
                          // const Text("Customer Profile", style: TextStyle(color: Colors.white70)),
                        ],
                      ),
                    ),




                    // Container(
                    //   decoration: BoxDecoration(
                    //     color: Colors.white.withOpacity(0.2),
                    //     borderRadius: BorderRadius.circular(12)
                    //   ),
                    //   child: IconButton(
                    //     icon: const Icon(Icons.edit, color: Colors.white),
                    //     tooltip: "Edit Profile",
                    //     onPressed: _showEditCustomerBottomSheet,
                    //   ),
                    // ),


                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [

                        // ✏️ EDIT BUTTON
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12)
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.edit, color: Colors.white),
                            tooltip: "Edit Profile",
                            onPressed: _showEditCustomerBottomSheet,
                          ),
                        ),

                        const SizedBox(width: 8), // Space between buttons

                        // 📤 SHARE BUTTON
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12)
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.share, color: Colors.white),
                            tooltip: "Share Details",
                            onPressed: _shareCustomerDetails,
                          ),
                        ),
                      ],
                    ),







                  ],
                ),
              ),




              const SizedBox(height: 16),

              // 📱 NEW CLEAN CONTACT MANAGEMENT BUTTON ROW
              if (widget.c.phone.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    children: [
                      // 💾 RESPONSIVE SAVE BUTTON
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: const Text("Save Contact", style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade50,
                            foregroundColor: Colors.blue.shade700,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _saveToPhoneContacts,
                        ),
                      ),
                      const SizedBox(width: 12),

                      // 🗑️ RESPONSIVE DELETE BUTTON
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.person_remove, size: 18),
                          label: const Text("Delete Contact", style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade50,
                            foregroundColor: Colors.red.shade700,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _deleteFromPhoneContacts,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

              // 📦 INFO CARD
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(blurRadius: 15, color: Colors.black.withOpacity(0.04), offset: const Offset(0, 5))
                  ],
                ),
                child: Column(
                  children: [
                    rowItem(
                      Icons.phone_rounded,
                      Colors.green,
                      widget.c.phone.isEmpty ? "No Phone Provided" : widget.c.phone,
                      trailing: widget.c.phone.isNotEmpty
                      ? IconButton(
                        icon: const Icon(Icons.call, color: Colors.green),
                        onPressed: () async {
                          final Uri callUri = Uri(scheme: 'tel', path: widget.c.phone);
                          if (await canLaunchUrl(callUri)) {
                            await launchUrl(callUri);
                          } else {
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Could not launch dialer")));
                          }
                        },
                      )
                      : null,
                      subtitle:'ইনার মোবাইল নম্বর',
                    ),



                    Divider(color: Colors.grey.shade200, height: 1),



                    rowItem(Icons.location_on_rounded, Colors.blue, widget.c.address.isEmpty ? "No Address Provided" : widget.c.address,subtitle:'ইনার ঠিকানা'),




                    Divider(color: Colors.grey.shade200, height: 1),



                    // 💵 TOTAL PAID
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.payments_rounded, color: Colors.green, size: 20),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text("ইনি মোট দিয়েছেন", style: TextStyle(fontSize: 12, color: Colors.grey)),
                                const SizedBox(height: 4),
                                // Text(
                                //   "${_totalPaid.toStringAsFixed(2)} টাকা",
                                //   style: const TextStyle(
                                //     fontSize: 15,
                                //     fontWeight: FontWeight.bold,
                                //     color: Colors.green,
                                //   ),
                                // ),
                                Text(
                                  "${_formatMoney(_totalPaid)} টাকা",
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(color: Colors.grey.shade200, height: 1),



                    // 🔴 --- NEW ADVANCE SECTION ---
                    if (advanceAmount > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.green, size: 20),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text("অ্যাডভান্স জমা আছে", style: TextStyle(fontSize: 12, color: Colors.grey)),
                                  const SizedBox(height: 4),
                                  Text(
                                    "${_formatMoney(advanceAmount)} টাকা",
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.green),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (advanceAmount > 0)
                        Divider(color: Colors.grey.shade200, height: 1),

                        // 🔴 --- NEW DUE HISTORY SECTION ---
                        if (_dueHistory.isNotEmpty) ...[
                          InkWell(
                            onTap: () {
                              setState(() {
                                _showDueHistory = !_showDueHistory;
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text("Due Update History", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black54)),
                                  Icon(
                                    _showDueHistory ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                    color: Colors.black54
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Only show the list if expanded
                          if (_showDueHistory)
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _dueHistory.length,
                              itemBuilder: (context, index) {
                                String dateKey = _dueHistory.keys.elementAt(_dueHistory.length - 1 - index);
                                double parsedAmount = double.tryParse(_dueHistory[dateKey].toString()) ?? 0.0;
                                String formattedAmount = parsedAmount.toStringAsFixed(2);

                                return ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                                  leading: const Icon(Icons.history, color: Colors.blue, size: 18),
                                  title: Text(
                                    "Updated to: $formattedAmount ₹",
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)
                                  ),
                                  subtitle: Text(dateKey, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                    onPressed: () => _deleteDueHistory(dateKey),
                                  ),
                                );
                              },
                            ),
                            Divider(color: Colors.grey.shade200, height: 1),
                        ],



                    // 💰 CURRENT DUE
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.currency_rupee_rounded, color: Colors.orange, size: 20),
                          ),
                          const SizedBox(width: 16),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                                                                "বর্তমান টাকা পাবেন",
                                  style: TextStyle(fontSize: 12, color: Colors.grey)
                                ),
                                const SizedBox(height: 4),
                                // Text(
                                //   "${displayDue.toStringAsFixed(2)} টাকা",
                                //   style: TextStyle(
                                //     fontSize: 15,
                                //     fontWeight: FontWeight.bold,
                                //     color: displayDue > 0 ? Colors.red : Colors.green,
                                //   ),
                                // ),
                                Text(
                                  "${_formatMoney(displayDue)} টাকা",
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: displayDue > 0 ? Colors.red : Colors.green,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // EDIT DUE BUTTON
                          TextButton.icon(
                            onPressed: _showUpdateDueBottomSheet,
                            icon: const Icon(Icons.edit, size: 16, color: Colors.orange),
                            label: const Text("Edit", style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.orange.shade50,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                            ),
                          )
                        ],
                      ),
                    ),
                    Divider(color: Colors.grey.shade200, height: 1),
                    rowItem(
                      Icons.calendar_month_rounded,
                      Colors.purple,
                      _formatDateString(widget.c.createdAt),
                      subtitle: "Added On"
                    ),                  ],
                ),
              ),

              const SizedBox(height: 24),









              // Append this button inside your Scaffold actions, floating action hooks, or row items list inside customer_detail_page.dart:
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade700,
                  foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.calculate_outlined, size: 22),
                label: const Text("বিল তৈরী করুন", style: TextStyle(fontWeight: FontWeight.bold)),


                // 🔴 FIND YOUR NAVIGATION CODE IN customer_detail_page.dart AND UPDATE IT TO THIS:
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => CustomerReceiptPage(customer: widget.c),
                    ),
                  );

                  // 🔥 THIS WILL RUN INSTANTLY WHEN YOU COME BACK
                  setState(() {
                    _loadImages();            // Reloads your image list
                    _refreshCustomerData();    // Reloads all text/due information
                  });
                },





              ),



              const SizedBox(height: 24),






              // 🔘 TRANSACTION BUTTON
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.receipt_long_rounded, color: Colors.white),
                  label: const Text("টাকা জমা করুন", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    backgroundColor: Colors.indigo.shade600, // 🔥 CHANGED: Beautiful indigo color instead of black
                    foregroundColor: Colors.white,
                      elevation: 4,
                      shadowColor: Colors.indigo.shade200,
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => TransactionPage(customer: widget.c)),
                    ).then((_) {
                      setState(() { _hasModifiedData = true; });
                      _refreshCustomerData();
                    });
                  },
                ),
              ),















              const SizedBox(height: 30),

              // 🖼 IMAGES HEADER
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Attached Images", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87)),
                  TextButton.icon(
                    onPressed: _showImagePickerOptions,
                    icon: const Icon(Icons.add_a_photo, color: Colors.redAccent, size: 18),
                    label: const Text("Add", style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.red.shade50,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))
                    ),
                  )
                ],
              ),
              const SizedBox(height: 12),

              // 🖼 IMAGE GRID
//               imgs.isNotEmpty
//               ? GridView.builder(
//                 shrinkWrap: true,
//                 physics: const NeverScrollableScrollPhysics(),
//                 itemCount: imgs.length,
//                 gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
//                   crossAxisCount: 3,
//                   crossAxisSpacing: 10,
//                   mainAxisSpacing: 10,
//                 ),
//                 itemBuilder: (_, i) {
//                   return Stack(
//                     children: [
//                       GestureDetector(
//                         onTap: () {
//                           showDialog(
//                             context: context,
//                             builder: (_) => Dialog(
//                               backgroundColor: Colors.black, // কালো ব্যাকগ্রাউন্ডে ছবি ভালো দেখা যাবে
//                               insetPadding: EdgeInsets.zero, // স্ক্রিনের সম্পূর্ণ জায়গা ব্যবহার করবে
//                               shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
//                               child: Stack(
//                                 children: [
//                                   // জুম এবং প্যান করার জন্য ফুল-স্ক্রিন ভিউয়ার
//                                   SizedBox(
//                                     width: MediaQuery.of(context).size.width,
//                                     height: MediaQuery.of(context).size.height,
//                                     child: InteractiveViewer(
//                                       panEnabled: true,
//                                       minScale: 0.5,
//                                       maxScale: 6.0, // লম্বা ছবির জন্য জুম লিমিট বাড়ানো হয়েছে
//                                       clipBehavior: Clip.none,
//                                       child: Image.file(
//                                         File(imgs[i]),
//                                         fit: BoxFit.contain, // প্রথমে পুরো ছবি স্ক্রিনে ফিট করে দেখাবে
//                                         errorBuilder: (context, error, stackTrace) => _missingImageDialogPlaceholder(),
//                                       ),
//                                     ),
//                                   ),
//
//                                   // পরিষ্কারভাবে দৃশ্যমান ক্লোজ (X) বাটন
//                                   Positioned(
//                                     top: 40, // সেফ এরিয়া মার্জিন
//                                     right: 20,
//                                     child: GestureDetector(
//                                       onTap: () => Navigator.pop(context),
//                                       child: Container(
//                                         padding: const EdgeInsets.all(8),
//                                         decoration: BoxDecoration(
//                                           color: Colors.black.withOpacity(0.7), // বাটনের পেছনের ডার্ক ব্যাকগ্রাউন্ড
//                                           shape: BoxShape.circle,
//                                           border: Border.all(color: Colors.white, width: 1.5),
//                                         ),
//                                         child: const Icon(Icons.close, color: Colors.white, size: 26),
//                                       ),
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             ),
//                           );
//                         },
//                         child: Container(
//                           width: double.infinity,
//                           height: double.infinity,
//                           decoration: BoxDecoration(
//                             borderRadius: BorderRadius.circular(12),
//                             boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
//                           ),
//                           child: ClipRRect(
//                             borderRadius: BorderRadius.circular(12),
//                             child: Image.file(
//                               File(imgs[i]),
//                               fit: BoxFit.cover,
//                               errorBuilder: (context, error, stackTrace) => Container(
//                                 decoration: BoxDecoration(
//                                   color: Colors.grey.shade100,
//                                   borderRadius: BorderRadius.circular(12),
//                                   border: Border.all(color: Colors.grey.shade300, width: 1),
//                                 ),
//                                 child: Column(
//                                   mainAxisAlignment: MainAxisAlignment.center,
//                                   children: [
//                                     Icon(Icons.image_not_supported_rounded, color: Colors.grey.shade400, size: 28),
//                                     const SizedBox(height: 4),
//                                     Text("Missing", style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w600)),
//                                   ],
//                                 ),
//                               ),
//                             ),
//                           ),
//                         ),
//                       ),
//
//                       // DELETE BUTTON OVERLAY
//                       Positioned(
//                         top: 4,
//                         right: 4,
//                         child: GestureDetector(
//                           onTap: () => _deleteImage(i),
//                           child: Container(
//                             padding: const EdgeInsets.all(4),
//                             decoration: BoxDecoration(
//                               color: Colors.black.withOpacity(0.6),
//                               shape: BoxShape.circle,
//                             ),
//                             child: const Icon(Icons.delete, color: Colors.white, size: 16),
//                           ),
//                         ),
//                       )
//                     ],
//                   );
//                 },
//               )
//


// 🖼 IMAGE & RECEIPT GRID
imgs.isNotEmpty
? GridView.builder(
  shrinkWrap: true,
  physics: const NeverScrollableScrollPhysics(),
  itemCount: imgs.length,
  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 3,
    crossAxisSpacing: 10,
    mainAxisSpacing: 10,
  ),
  itemBuilder: (_, i) {
    final String currentItem = imgs[i];
    final bool isReceiptItem = _isReceipt(currentItem);

    // return Stack(
    //   children: [
    //     GestureDetector(
    //       onTap: () {
    //         if (isReceiptItem) {
    //           _showReceiptDialog(context, currentItem);
    //         } else {
    //           showDialog(
    //             context: context,
    //             builder: (_) => Dialog(
    //               backgroundColor: Colors.black,
    //               insetPadding: EdgeInsets.zero,
    //               shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    //               child: Stack(
    //                 children: [
    //                   SizedBox(
    //                     width: MediaQuery.of(context).size.width,
    //                     height: MediaQuery.of(context).size.height,
    //                     child: InteractiveViewer(
    //                       panEnabled: true,
    //                       minScale: 0.5,
    //                       maxScale: 6.0,
    //                       clipBehavior: Clip.none,
    //                       child: Image.file(
    //                         File(currentItem),
    //                         fit: BoxFit.contain,
    //                         errorBuilder: (context, error, stackTrace) => _missingImageDialogPlaceholder(),
    //                       ),
    //                     ),
    //                   ),
    //                   Positioned(
    //                     top: 40,
    //                     right: 20,
    //                     child: GestureDetector(
    //                       onTap: () => Navigator.pop(context),
    //                       child: Container(
    //                         padding: const EdgeInsets.all(8),
    //                         decoration: BoxDecoration(
    //                           color: Colors.black.withOpacity(0.7),
    //                           shape: BoxShape.circle,
    //                           border: Border.all(color: Colors.white, width: 1.5),
    //                         ),
    //                         child: const Icon(Icons.close, color: Colors.white, size: 26),
    //                       ),
    //                     ),
    //                   ),
    //                 ],
    //               ),
    //             ),
    //           );
    //         }
    //       },
    //
    //       child: isReceiptItem
    //       ? Builder(
    //         builder: (context) {
    //           // Parse the data once for this tile
    //           final parsedData = _parseReceiptData(currentItem);
    //           double receiptAmt = double.tryParse(parsedData['amount'] ?? '0') ?? 0.0;
    //
    //           return Container(
    //             width: double.infinity,
    //             height: double.infinity,
    //             padding: const EdgeInsets.all(6),
    //             decoration: BoxDecoration(
    //               gradient: LinearGradient(
    //                 colors: [Colors.teal.shade700, Colors.teal.shade400],
    //                 begin: Alignment.topLeft,
    //                 end: Alignment.bottomRight,
    //               ),
    //               borderRadius: BorderRadius.circular(12),
    //               boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
    //             ),
    //             child: Column(
    //               mainAxisAlignment: MainAxisAlignment.center,
    //               children: [
    //                 const Icon(Icons.receipt_long, color: Colors.white, size: 24),
    //                 const SizedBox(height: 2),
    //                 Text(
    //                   "${_formatMoney(receiptAmt)} ₹", // Correctly shows receipt amount
    //                   style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
    //                 ),
    //                 const SizedBox(height: 1),
    //                 Text(
    //                   parsedData['date'] ?? '', // Correctly shows receipt date
    //                   maxLines: 1,
    //                   overflow: TextOverflow.ellipsis,
    //                   style: const TextStyle(color: Colors.white70, fontSize: 9),
    //                 ),
    //               ],
    //             ),
    //           );
    //         }
    //       )
    //       : Container(
    //         width: double.infinity,
    //         height: double.infinity,
    //         decoration: BoxDecoration(
    //           borderRadius: BorderRadius.circular(12),
    //           boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
    //         ),
    //         child: ClipRRect(
    //           borderRadius: BorderRadius.circular(12),
    //           child: Image.file(
    //             File(currentItem),
    //             fit: BoxFit.cover,
    //             errorBuilder: (context, error, stackTrace) => Container(
    //               decoration: BoxDecoration(
    //                 color: Colors.grey.shade100,
    //                 borderRadius: BorderRadius.circular(12),
    //                 border: Border.all(color: Colors.grey.shade300, width: 1),
    //               ),
    //               child: Column(
    //                 mainAxisAlignment: MainAxisAlignment.center,
    //                 children: [
    //                   Icon(Icons.image_not_supported_rounded, color: Colors.grey.shade400, size: 28),
    //                   const SizedBox(height: 4),
    //                   Text("Missing", style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w600)),
    //                 ],
    //               ),
    //             ),
    //           ),
    //         ),
    //       ),
    //     ),
    //       // DELETE BUTTON OVERLAY
    //       Positioned(
    //         top: 4,
    //         right: 4,
    //         child: GestureDetector(
    //           onTap: () => _deleteImage(i),
    //           child: Container(
    //             padding: const EdgeInsets.all(4),
    //             decoration: BoxDecoration(
    //               color: Colors.black.withOpacity(0.6),
    //               shape: BoxShape.circle,
    //             ),
    //             child: const Icon(Icons.delete, color: Colors.white, size: 16),
    //           ),
    //         ),
    //       )
    //   ],
    // );

    return Stack(
      children: [
        GestureDetector(
          onTap: () {
            if (isReceiptItem) {
              _showReceiptDialog(context, currentItem);
            } else {
              showDialog(
                context: context,
                builder: (_) => Dialog(
                  backgroundColor: Colors.black,
                  insetPadding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                  child: Stack(
                    children: [
                      SizedBox(
                        width: MediaQuery.of(context).size.width,
                        height: MediaQuery.of(context).size.height,
                        child: InteractiveViewer(
                          panEnabled: true,
                          minScale: 0.5,
                          maxScale: 6.0,
                          clipBehavior: Clip.none,
                          child: Image.file(
                            File(currentItem),
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => _missingImageDialogPlaceholder(),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 40,
                        right: 20,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.7),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: const Icon(Icons.close, color: Colors.white, size: 26),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
          },

          child: isReceiptItem
          ? Builder(
            builder: (context) {
              final parsedData = _parseReceiptData(currentItem);
              double receiptAmt = double.tryParse(parsedData['amount'] ?? '0') ?? 0.0;

              return Container(
                width: double.infinity,
                height: double.infinity,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.teal.shade700, Colors.teal.shade400],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.receipt_long, color: Colors.white, size: 24),
                    const SizedBox(height: 2),
                    Text(
                      "${_formatMoney(receiptAmt)} ₹",
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      parsedData['date'] ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 9),
                    ),
                  ],
                ),
              );
            }
          )
          : Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(currentItem),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300, width: 1),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.image_not_supported_rounded, color: Colors.grey.shade400, size: 28),
                      const SizedBox(height: 4),
                      Text("Missing", style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // DELETE BUTTON OVERLAY (Shows only if NOT a receipt, no curly braces)
        if (!isReceiptItem)
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: () => _deleteImage(i),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.delete, color: Colors.white, size: 16),
              ),
            ),
          ),
      ],
    );



  },
)






              : Container(
                width: double.infinity,
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                ),
                child: Column(
                  children: [
                    Icon(Icons.image_not_supported_outlined, size: 40, color: Colors.grey.shade400),
                    const SizedBox(height: 8),
                    Text("No images attached", style: TextStyle(color: Colors.grey.shade500)),
                  ],
                ),
              ),







              // 💬 MESSAGE HISTORY HEADER WITH DROPDOWN TOGGLE
              const SizedBox(height: 30),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  setState(() {
                    _showMessageHistory = !_showMessageHistory;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.history_edu_rounded, color: Colors.blueGrey, size: 22),
                          const SizedBox(width: 8),
                          Text(
                            "Message History (${_messages.length})",
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                        ],
                      ),
                      Icon(
                        _showMessageHistory ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                        color: Colors.black54,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 💬 MESSAGE LIST (Toggles visibility based on _showMessageHistory)
              if (_showMessageHistory)
                _messages.isNotEmpty
                ? ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final msg = _messages[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                msg['date'] ?? "",
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.bold),
                              ),
                              GestureDetector(
                                onTap: () async {
                                  bool confirm = await showDialog(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                      title: const Text("Delete Record?"),
                                      content: const Text("Are you sure you want to remove this message log?"),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(context, false),
                                          child: const Text("CANCEL", style: TextStyle(color: Colors.grey)),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.pop(context, true),
                                          child: const Text("DELETE", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                  ) ?? false;

                                  if (confirm) {
                                    await DBHelper.deleteMessage(msg['id']);

                                    BackupService.autoBackupOnAppOpen(); // <-- ADD THIS LINE

                                    await _refreshCustomerData(); // Updates the UI instantly
                                  }
                                },
                                child: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          // Updated: Linkify widget added here to handle clickable URLs
                          Linkify(
                            onOpen: (link) async {
                              final Uri url = Uri.parse(link.url);
                              if (await canLaunchUrl(url)) {
                                await launchUrl(url, mode: LaunchMode.externalApplication);
                              }
                            },
                            text: msg['message'] ?? "",
                            style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.4),
                            linkStyle: const TextStyle(color: Colors.blue, decoration: TextDecoration.underline),
                            options: const LinkifyOptions(humanize: false),
                          ),
                        ],
                      ),
                    );
                  },
                )
                : Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(30),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 40, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      Text("No message history", style: TextStyle(color: Colors.grey.shade500)),
                    ],
                  ),
                ),
















              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _missingImageDialogPlaceholder() {
    return Container(
      width: 300,
      height: 300,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image_rounded, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            "Image file not found on device",
            style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget rowItem(IconData icon, Color iconColor, String text, {String? subtitle, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null) ...[
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 4),
                ],
                Text(
                  text,
                  style: const TextStyle(fontSize: 15, color: Colors.black87, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }
}
