import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:intl/intl.dart';
import 'customer_detail_page.dart';
import 'add_customer_page.dart';
import '../db_helper.dart';
import '../utils/due_reminder_service.dart';

class CustomersPage extends StatefulWidget {
  final String initialSortType;

  const CustomersPage({
    super.key,
    this.initialSortType = "last_txn",
  });

  @override
  _CustomersPageState createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  final NumberFormat _moneyFormat = NumberFormat('#,##,##0.##', 'en_IN');

  List customers = [];
  List filtered = [];
  final searchController = TextEditingController();

  // Sorting State
  late String sortType;

  late stt.SpeechToText speech;
  bool isListening = false;
  List<int> _pinnedIds = [];
  Map<int, DateTime> _lastTxnDates = {};

  @override
  void initState() {
    super.initState();
    sortType = widget.initialSortType;
    speech = stt.SpeechToText();
    load();
  }

  // 📥 LOAD DATA
  load() async {
    customers = await DBHelper.getCustomers();
    final dbClient = await DBHelper.db;

    // Fetch the list of pinned IDs
    final pins = await dbClient.query("pins");
    _pinnedIds = pins.map((e) => e['customerId'] as int).toList();

    // 🟢 ডাটাবেজ থেকে প্রতিটি কাস্টমারের সর্বশেষ লেনদেনের তারিখ বের করা হচ্ছে
    final txns = await dbClient.query("transactions", columns: ["customerId", "date"]);

    _lastTxnDates.clear();
    for (var txn in txns) {
      int? cId = txn['customerId'] as int?;
      if (cId != null) {
        String dStr = txn['date']?.toString() ?? "";
        DateTime? dt = DueReminderService.parseFlexibleDate(dStr);

        // কেবল ভ্যালিড তারিখ হলেই সর্বশেষ লেনদেন হিসেবে সংরক্ষণ করা হবে
        if (dt != null &&
          (!_lastTxnDates.containsKey(cId) || dt.isAfter(_lastTxnDates[cId]!))) {
          _lastTxnDates[cId] = dt;
          }
      }
    }

    if (!mounted) return;
    _processSearchAndSort();
  }

  // Helper: returns last activity date (latest transaction, or createdAt if none)
  ({DateTime? date, bool hasTxn}) _getLastActivityInfo(var c) {
    DateTime? latest = DueReminderService.parseFlexibleDate(c.createdAt.toString());
    bool hasTxn = false;

    final DateTime? lastTxn = _lastTxnDates[c.id];
    if (lastTxn != null) {
      hasTxn = true;
      if (latest == null || lastTxn.isAfter(latest)) {
        latest = lastTxn;
      }
    }

    return (date: latest, hasTxn: hasTxn);
  }

  // 🔄 UNIFIED SEARCH & SORT LOGIC
  void _processSearchAndSort() {
    String query = searchController.text.toLowerCase().trim();
    final DateTime now = DateTime.now();

    // 1. Filter by Name OR Phone Number
    List temp = customers.where((c) {
      final name = c.name.toString().toLowerCase();
      final phone = c.phone.toString().toLowerCase();
      return name.contains(query) || phone.contains(query);
    }).toList();

    // 1b. Extra filter when viewing Overdue (7+ Days)
    if (sortType == "overdue") {
      temp = temp.where((c) {
        final double due = double.tryParse(c.due.toString().trim()) ?? 0.0;
        if (due < DueReminderService.minDueThreshold) return false;

        final activity = _getLastActivityInfo(c);
        if (activity.date == null) return false;

        return now.difference(activity.date!).inDays >=
        DueReminderService.inactiveDaysThreshold;
      }).toList();
    }

    DateTime parseMyDate(String dateStr) {
      return DueReminderService.parseFlexibleDate(dateStr) ?? DateTime(2000);
    }

    // 2. Sort
    temp.sort((a, b) {
      switch (sortType) {
        case "overdue": // 🔴 সবচেয়ে বেশি বাকি সবার উপরে যাবে
        case "due_high":
          return (double.tryParse(b.due.toString()) ?? 0)
          .compareTo(double.tryParse(a.due.toString()) ?? 0);
        case "last_txn": // 🟢 শেষ লেনদেনকারী খদ্দের সবার উপরে যাবে
          DateTime dtA = _lastTxnDates[a.id] ?? DateTime(2000);
          DateTime dtB = _lastTxnDates[b.id] ?? DateTime(2000);
          return dtB.compareTo(dtA);
        case "name_asc":
          return a.name
          .toString()
          .toLowerCase()
          .compareTo(b.name.toString().toLowerCase());
        case "name_desc":
          return b.name
          .toString()
          .toLowerCase()
          .compareTo(a.name.toString().toLowerCase());
        case "due_low":
          return (double.tryParse(a.due.toString()) ?? 0)
          .compareTo(double.tryParse(b.due.toString()) ?? 0);
        case "date_asc":
          return parseMyDate(a.createdAt.toString())
          .compareTo(parseMyDate(b.createdAt.toString()));
        case "date_desc":
        default:
          return parseMyDate(b.createdAt.toString())
          .compareTo(parseMyDate(a.createdAt.toString()));
      }
    });

    // 3. 🔥 Pinned logic: Split and Re-join
    List pinnedList = temp.where((c) => _pinnedIds.contains(c.id)).toList();
    List unpinnedList = temp.where((c) => !_pinnedIds.contains(c.id)).toList();

    setState(() {
      filtered = [...pinnedList, ...unpinnedList];
    });
  }

  // 🎤 VOICE SEARCH
  void startListening() async {
    bool available = await speech.initialize();
    if (available) {
      setState(() => isListening = true);
      speech.listen(
        localeId: "bn_IN",
        onResult: (result) {
          searchController.text = result.recognizedWords;
          _processSearchAndSort();
          if (result.finalResult) stopListening();
        },
      );
    }
  }

  void stopListening() {
    speech.stop();
    setState(() => isListening = false);
  }

  @override
  Widget build(BuildContext context) {
    final bool isOverdueMode = sortType == "overdue";
    final double overdueTotal = isOverdueMode
    ? filtered.fold<double>(
      0.0,
      (sum, c) => sum + (double.tryParse(c.due.toString().trim()) ?? 0.0),
    )
    : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xfff4f6fb),

      // 🛠 APP BAR WITH POPUP SORT (Orange Theme)
      appBar: AppBar(
        title: Text(
          isOverdueMode ? "বাকি রিমাইন্ডার" : "খদ্দেরের হিসাব",
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.deepOrange,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          // 🆕 "ADD NEW" BUTTON
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
            child: ElevatedButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => AddCustomerPage()),
                );
                load();
              },
              icon: const Icon(
                Icons.add_circle_outline_rounded,
                size: 20,
                color: Colors.deepOrange,
              ),
              label: const Text(
                "Add",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.deepOrange,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                elevation: 2,
                shadowColor: Colors.black.withOpacity(0.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
            ),
          ),

          // 🔽 SORT & FILTER BUTTON
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded),
            onSelected: (value) {
              sortType = value;
              _processSearchAndSort();
            },
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            itemBuilder: (context) => [
              _buildMenuItem(
                "overdue",
                Icons.notifications_active_rounded,
                "Overdue (${DueReminderService.inactiveDaysThreshold}+ Days)",
              ),
              _buildMenuItem("last_txn", Icons.swap_horiz_rounded, "Last Transaction"),
              _buildMenuItem("date_desc", Icons.history, "Newest First"),
              _buildMenuItem("date_asc", Icons.update, "Oldest First"),
              _buildMenuItem("name_asc", Icons.sort_by_alpha, "Name A-Z"),
              _buildMenuItem("name_desc", Icons.sort_by_alpha, "Name Z-A"),
              _buildMenuItem("due_high", Icons.arrow_upward, "Due High → Low"),
              _buildMenuItem("due_low", Icons.arrow_downward, "Due Low → High"),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),

      body: Column(
        children: [
          // 🔍 SEARCH BAR
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                )
              ],
            ),
            child: TextField(
              controller: searchController,
              onChanged: (val) => _processSearchAndSort(),
              style: const TextStyle(
                fontSize: 16,
                color: Colors.black87,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: "Search name or phone...",
                hintStyle: TextStyle(fontSize: 16, color: Colors.grey.shade500),
                prefixIcon:
                const Icon(Icons.search, color: Colors.deepOrange, size: 24),
                suffixIcon: searchController.text.isNotEmpty
                ? IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.deepOrange,
                    size: 24,
                  ),
                  tooltip: "Clear search",
                  onPressed: () {
                    searchController.clear();
                    _processSearchAndSort();
                  },
                )
                : IconButton(
                  icon: Icon(
                    isListening ? Icons.mic : Icons.mic_none,
                    color: isListening ? Colors.red : Colors.grey,
                    size: 24,
                  ),
                  onPressed: isListening ? stopListening : startListening,
                ),
                filled: true,
                fillColor: const Color(0xfff1f3f8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              ),
            ),
          ),

          // ⚠️ COMPACT BANNER (Shown only in Overdue mode)
          if (isOverdueMode)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.red.shade700,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "${filtered.length} Overdue • ₹${_moneyFormat.format(overdueTotal)} (${DueReminderService.inactiveDaysThreshold}+ days)",
                      style: TextStyle(
                        color: Colors.red.shade800,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.deepOrange,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                    ),
                    onPressed: () {
                      sortType = "last_txn";
                      _processSearchAndSort();
                    },
                    child: const Text(
                      "Show All",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),

            // 📋 CUSTOMER LIST
            Expanded(
              child: filtered.isEmpty
              ? Center(
                child: Text(
                  isOverdueMode
                  ? "No Overdue Customers Found"
                  : "No Customers Found",
                  style: const TextStyle(color: Colors.grey, fontSize: 16),
                ),
              )
              : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: filtered.length,
                itemBuilder: (_, i) => _customerCard(filtered[i]),
              ),
            ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildMenuItem(String value, IconData icon, String label) {
    bool isSelected = sortType == value;
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: isSelected ? Colors.deepOrange : Colors.grey),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.deepOrange : Colors.black87,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _customerCard(var c) {
    double due = double.tryParse(c.due.toString()) ?? 0.0;
    final bool isOverdueMode = sortType == "overdue";
    final activity = isOverdueMode ? _getLastActivityInfo(c) : null;
    final int? inactiveDays = activity?.date != null
    ? DateTime.now().difference(activity!.date!).inDays
    : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
        image: const DecorationImage(
          image: AssetImage('assets/images/card_bg1.png'),
          fit: BoxFit.cover,
          opacity: 0.25,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CustomerDetailPage(c: c)),
            );
            load();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // 🖼 IMAGE
                ClipRRect(
                  borderRadius: BorderRadius.circular(50),
                  child: Image.asset(
                    'assets/images/customer.png',
                    width: 50,
                    height: 50,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 50,
                      height: 50,
                      color: Colors.orange.shade50,
                      child: const Icon(Icons.person, color: Colors.deepOrange),
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // INFO
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_pinnedIds.contains(c.id))
                            const Padding(
                              padding: EdgeInsets.only(left: 8.0),
                              child: Icon(
                                Icons.push_pin,
                                size: 14,
                                color: Colors.lightGreen,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.phone, size: 14, color: Colors.grey),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              c.phone.toString().isEmpty
                              ? "No Phone"
                              : c.phone.toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // AMOUNT & TIME / OVERDUE DAYS
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      "${due.toStringAsFixed(0)} ₹",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: due > 0 ? Colors.redAccent : Colors.green,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (isOverdueMode && inactiveDays != null)
                      Text(
                        "${inactiveDays}d ago\n${activity!.hasTxn ? 'Last txn' : 'Created'}",
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                        ),
                      )
                      else
                        Text(
                          _formatDateTime(c.createdAt.toString()),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.black54,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDateTime(String dateStr) {
    final dt = DueReminderService.parseFlexibleDate(dateStr);
    if (dt == null) return dateStr;
    return DateFormat('dd/MM/yyyy\nhh:mm a').format(dt);
  }
}
