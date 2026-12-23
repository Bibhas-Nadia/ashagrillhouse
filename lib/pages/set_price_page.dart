import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/measurement.dart';
import '../db_helper.dart';
import '../utils/sms_helper.dart';

class PriceItem {
  String selectedType;
  TextEditingController priceController;

  PriceItem({required this.selectedType})
  : priceController = TextEditingController();
}

class SetPricePage extends StatefulWidget {
  final Measurement measurement;

  const SetPricePage({super.key, required this.measurement});

  @override
  State<SetPricePage> createState() => _SetPricePageState();
}

class _SetPricePageState extends State<SetPricePage> {
  static const String _defaultShopName = 'Asha Grill House';

  final List<String> itemTypes = [
    "লোহা",
    "সিট্",
    "ফুল",
    "পাতা",
    "কব্জা",
    "ফুট হিসাবে",
    "মজুরি",
    "পুরানো লোহা",
    "হ্যান্ডেল",
    "অন্যান্য",
  ];

  JsonMap _appSettings = {};
  List<PriceItem> items = [];
  bool sendSms = true;
  bool isLoading = true;
  bool isEditing = false;

  JsonMap? existingAgreement;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _disposeItemControllers();
    super.dispose();
  }

  void _disposeItemControllers() {
    for (final item in items) {
      item.priceController.dispose();
    }
    items.clear();
  }

  String _setting(String key, String fallback) {
    final val = _appSettings[key]?.toString().trim() ?? '';
    return val.isNotEmpty ? val : fallback;
  }

  Future<void> _loadInitialData() async {
    setState(() => isLoading = true);
    try {
      final results = await Future.wait([
        DBHelper.getAppSettings(),
        DBHelper.getPriceAgreement(widget.measurement.id!),
      ]);

      if (!mounted) return;

      _appSettings = results[0] as JsonMap;
      final data = results[1] as JsonMap?;

      if (data != null) {
        existingAgreement = data;
        final List<dynamic> parsedItems = jsonDecode(data['priceListJson']);
        _populateItemsList(parsedItems);
        isEditing = false;
      } else {
        existingAgreement = null;
        _disposeItemControllers();
        items = [PriceItem(selectedType: "লোহা")];
        isEditing = true;
      }
    } catch (e) {
      debugPrint("Error loading price agreement or settings: $e");
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _loadExistingAgreement() async {
    setState(() => isLoading = true);
    try {
      final data = await DBHelper.getPriceAgreement(widget.measurement.id!);
      if (!mounted) return;

      if (data != null) {
        existingAgreement = data;
        final List<dynamic> parsedItems = jsonDecode(data['priceListJson']);
        _populateItemsList(parsedItems);
        isEditing = false;
      } else {
        existingAgreement = null;
        _disposeItemControllers();
        items = [PriceItem(selectedType: "লোহা")];
        isEditing = true;
      }
    } catch (e) {
      debugPrint("Error loading agreement: $e");
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _populateItemsList(List<dynamic> savedItems) {
    _disposeItemControllers();
    for (final item in savedItems) {
      final String type = item['type'].toString();
      if (!itemTypes.contains(type)) {
        itemTypes.add(type);
      }
      final priceItem = PriceItem(selectedType: type);
      priceItem.priceController.text = item['price'].toString();
      items.add(priceItem);
    }
    if (items.isEmpty) {
      items.add(PriceItem(selectedType: "লোহা"));
    }
  }

  void _addItem() {
    setState(() => items.add(PriceItem(selectedType: "লোহা")));
  }

  void _removeItem(int index) {
    if (items.length > 1) {
      setState(() {
        items[index].priceController.dispose();
        items.removeAt(index);
      });
    } else {
      _showSnack("You must have at least one item.", color: Colors.redAccent);
    }
  }

  void _showSnack(String text, {Color color = Colors.indigo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _handleAgreeAndSave() async {
    for (final item in items) {
      if (item.priceController.text.trim().isEmpty) {
        _showSnack(
          "Please enter a price for all items.",
          color: Colors.redAccent,
        );
        return;
      }
    }

    setState(() => isLoading = true);

    try {
      final List<JsonMap> itemsList = [];
      final StringBuffer detailsBuffer = StringBuffer();

      for (final item in items) {
        final String type = item.selectedType;
        final String price = item.priceController.text.trim();

        itemsList.add({'type': type, 'price': price});
        detailsBuffer.writeln("- $type: Rs. $price");
      }

      final String priceListJson = jsonEncode(itemsList);
      final String shopName = _setting('shopName', _defaultShopName);
      final bool canSendSms = widget.measurement.phone.trim().isNotEmpty;

      String message = "";
      if (canSendSms) {
        message = "Dear ${widget.measurement.name},\n"
        "We have agreed on the following prices for your order:\n"
        "${detailsBuffer.toString().trimRight()}\n\n"
        "- $shopName";
      }

      await DBHelper.insertPriceAgreement(
        measurementId: widget.measurement.id!,
        priceListJson: priceListJson,
        sentMessage: sendSms && canSendSms
        ? message
        : "SMS Not Sent (Or no phone number)",
      );

      if (sendSms && canSendSms) {
        await SmsHelper.sendSMS(
          phone: widget.measurement.phone,
          message: message,
        );
      }

      if (!mounted) return;
      _showSnack("Prices saved successfully!", color: Colors.green.shade700);
      await _loadExistingAgreement();
    } catch (e) {
      if (mounted) {
        _showSnack("Error: $e", color: Colors.red);
        setState(() => isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasPhone = widget.measurement.phone.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          "Price Agreement",
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: Colors.white,
            fontSize: 20,
            letterSpacing: 0.2,
          ),
        ),
        backgroundColor: Colors.indigo.shade700,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: isLoading
      ? Center(
        child: CircularProgressIndicator(color: Colors.indigo.shade700),
      )
      : SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildCustomerProfile(hasPhone),
            const SizedBox(height: 20),
            if (!isEditing && existingAgreement != null)
              _buildExistingDataReceipt()
              else
                _buildForm(hasPhone),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // UI: CUSTOMER PROFILE CARD
  // ==========================================
  Widget _buildCustomerProfile(bool hasPhone) {
    final String initial = widget.measurement.name.trim().isNotEmpty
    ? widget.measurement.name.trim()[0].toUpperCase()
    : '?';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.indigo.withOpacity(0.14), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.indigo.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.indigo.shade700,
                      Colors.indigoAccent.shade400,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.measurement.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.phone_rounded,
                          size: 16,
                          color: hasPhone
                          ? Colors.green.shade700
                          : Colors.redAccent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            hasPhone
                            ? widget.measurement.phone
                            : "No Phone Number",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              color: hasPhone
                              ? const Color(0xFF334155)
                              : Colors.redAccent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.measurement.address.trim().isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: Colors.grey.shade200),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.location_on_rounded,
                  size: 18,
                  color: Colors.orange.shade700,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.measurement.address,
                    style: TextStyle(
                      fontSize: 14.5,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // UI: EXISTING AGREEMENT RECEIPT
  // ==========================================
  Widget _buildExistingDataReceipt() {
    final String storedMessage =
    existingAgreement?['sentMessage']?.toString() ?? 'No message stored';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.verified_rounded,
                   color: Colors.green.shade700, size: 19),
                   const SizedBox(width: 6),
                   Text(
                     "Fixed Prices Saved",
                     style: TextStyle(
                       fontSize: 14,
                       fontWeight: FontWeight.w700,
                       color: Colors.green.shade800,
                     ),
                   ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.green.shade200, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "AGREED ITEMS",
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Colors.grey.shade600,
                      fontSize: 12,
                      letterSpacing: 0.8,
                    ),
                  ),
                  Text(
                    "${items.length} ${items.length == 1 ? 'item' : 'items'}",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.indigo.shade600,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...items.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade400,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.selectedType,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              "₹ ${item.priceController.text}",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Colors.indigo.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (idx < items.length - 1)
                      Divider(height: 1, color: Colors.grey.shade100),
                  ],
                );
              }),
              const SizedBox(height: 16),
              Divider(height: 1, color: Colors.grey.shade200),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.sms_outlined,
                       size: 16, color: Colors.indigo.shade600),
                  const SizedBox(width: 6),
                  Text(
                    "MESSAGE SENT TO CUSTOMER",
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Colors.grey.shade600,
                      fontSize: 12,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.indigo.withOpacity(0.12)),
                ),
                child: Text(
                  storedMessage,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => isEditing = true),
            icon: Icon(Icons.edit_rounded,
                       size: 22, color: Colors.indigo.shade700),
                       label: Text(
                         "EDIT PRICES",
                         style: TextStyle(
                           fontSize: 16,
                           fontWeight: FontWeight.w800,
                           color: Colors.indigo.shade700,
                           letterSpacing: 0.6,
                         ),
                       ),
                       style: OutlinedButton.styleFrom(
                         backgroundColor: Colors.white,
                         side: BorderSide(color: Colors.indigo.shade300, width: 1.6),
                         shape: RoundedRectangleBorder(
                           borderRadius: BorderRadius.circular(16),
                         ),
                       ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // UI: NEW / EDIT AGREEMENT FORM
  // ==========================================
  Widget _buildForm(bool hasPhone) {
    final String shopName = _setting('shopName', _defaultShopName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              existingAgreement == null ? "Set New Prices" : "Edit Prices",
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                "${items.length} ${items.length == 1 ? 'item' : 'items'}",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.indigo.shade700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          itemBuilder: (context, index) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: items[index].selectedType,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: Color(0xFF0F172A),
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        labelText: "Material",
                        labelStyle: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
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
                          borderSide: BorderSide(
                            color: Colors.indigo.shade500,
                            width: 1.6,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                      ),
                      items: itemTypes
                      .map(
                        (type) => DropdownMenuItem(
                          value: type,
                          child: Text(
                            type,
                            style: const TextStyle(fontSize: 15.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => items[index].selectedType = val);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TextFormField(
                      controller: items[index].priceController,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        labelText: "Price",
                        labelStyle: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                        prefixIcon: const Icon(
                          Icons.currency_rupee_rounded,
                          size: 17,
                        ),
                        prefixIconConstraints:
                        const BoxConstraints(minWidth: 32),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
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
                          borderSide: BorderSide(
                            color: Colors.indigo.shade500,
                            width: 1.6,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                    tooltip: "Remove item",
                    icon: Icon(
                      Icons.remove_circle_rounded,
                      color: items.length > 1
                      ? Colors.redAccent
                      : Colors.grey.shade300,
                      size: 28,
                    ),
                    onPressed: () => _removeItem(index),
                  ),
                ],
              ),
            );
          },
        ),

        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _addItem,
            icon: Icon(Icons.add_circle_outline_rounded,
                       color: Colors.indigo.shade700, size: 22),
                       label: Text(
                         "Add Another Material",
                         style: TextStyle(
                           color: Colors.indigo.shade700,
                           fontWeight: FontWeight.w700,
                           fontSize: 15.5,
                         ),
                       ),
                       style: OutlinedButton.styleFrom(
                         padding: const EdgeInsets.symmetric(vertical: 13),
                         backgroundColor: Colors.indigo.withOpacity(0.04),
                         side: BorderSide(
                           color: Colors.indigo.withOpacity(0.25),
                           width: 1.2,
                         ),
                         shape: RoundedRectangleBorder(
                           borderRadius: BorderRadius.circular(14),
                         ),
                       ),
          ),
        ),

        const SizedBox(height: 18),

        if (hasPhone)
          Container(
            decoration: BoxDecoration(
              color: sendSms ? Colors.green.shade50 : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: sendSms ? Colors.green.shade400 : Colors.grey.shade300,
                width: 1.4,
              ),
            ),
            child: SwitchListTile(
              value: sendSms,
              activeColor: Colors.green.shade700,
              title: const Text(
                "Send Confirmation SMS",
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
              ),
              subtitle: Text(
                "Sends price receipt signed by \"$shopName\".",
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              secondary: Icon(
                Icons.sms_rounded,
                color: sendSms ? Colors.green.shade700 : Colors.grey,
              ),
              onChanged: (val) => setState(() => sendSms = val),
            ),
          )
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                       color: Colors.orange.shade800, size: 26),
                       const SizedBox(width: 10),
                       Expanded(
                         child: Text(
                           "Cannot send SMS: No phone number provided for this customer.",
                           style: TextStyle(
                             color: Colors.orange.shade900,
                             fontSize: 14,
                             fontWeight: FontWeight.w600,
                           ),
                         ),
                       ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: _handleAgreeAndSave,
                icon: const Icon(Icons.handshake_rounded,
                                 color: Colors.white, size: 24),
                                 label: Text(
                                   existingAgreement == null
                                   ? "SAVE AGREEMENT"
                                   : "UPDATE AGREEMENT",
                                   style: const TextStyle(
                                     fontSize: 16.5,
                                     fontWeight: FontWeight.w800,
                                     color: Colors.white,
                                     letterSpacing: 0.8,
                                   ),
                                 ),
                                 style: ElevatedButton.styleFrom(
                                   backgroundColor: Colors.indigo.shade700,
                                   shape: RoundedRectangleBorder(
                                     borderRadius: BorderRadius.circular(16),
                                   ),
                                   elevation: 2,
                                 ),
              ),
            ),

            if (existingAgreement != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: TextButton(
                  onPressed: () => setState(() {
                    _populateItemsList(
                      jsonDecode(existingAgreement!['priceListJson']),
                    );
                    isEditing = false;
                  }),
                  child: Text(
                    "Cancel Edit",
                    style: TextStyle(
                      fontSize: 15.5,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
      ],
    );
  }
}

extension _SlateColorHelper on Colors {
  static Color slateGray(BuildContext context) => const Color(0xFF334155);
}
