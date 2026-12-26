import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:call_log/call_log.dart';
import 'package:permission_handler/permission_handler.dart';

import '../db_helper.dart';
import '../models/measurement.dart';
import '../models/customer.dart';
import '../backup_service.dart';
import 'import_page.dart';
import 'measurement_detail_page.dart';
//import 'role_selection_page.dart';

class MeasurementPage extends StatefulWidget {
  const MeasurementPage({Key? key}) : super(key: key);

  @override
  _MeasurementPageState createState() => _MeasurementPageState();
}

class _MeasurementPageState extends State<MeasurementPage> {
  static const List<String> _measurementTables = [
    'tempcustomer',
    'measurements',
    'price_agreements',
  ];

  List<Measurement> allMeasurements = [];
  List<Measurement> filteredMeasurements = [];
  bool isLoading = true;
  //bool _isOwner = false;
  bool _isSyncing = false;

  final TextEditingController _searchController = TextEditingController();

  late stt.SpeechToText speech;

  // Tracks exactly which text field is currently using the microphone
  TextEditingController? _listeningController;

  @override
  void initState() {
    super.initState();
    speech = stt.SpeechToText();
    //_checkOwnerRole();
    _loadMeasurements();
  }

  @override
  void dispose() {
    speech.stop();
    _searchController.dispose();
    super.dispose();
  }
/*
  Future<void> _checkOwnerRole() async {
    final bool owner = await RoleAuthHelper.isOwnerVerified();
    if (!mounted) return;
    setState(() => _isOwner = owner);
  }*/

  // 📥 Fetch from Database
  Future<void> _loadMeasurements() async {
    if (mounted) setState(() => isLoading = true);
    List<Measurement> data = await DBHelper.getMeasurements();
    if (!mounted) return;
    final String query = _searchController.text.trim();
    setState(() {
      allMeasurements = data;
      filteredMeasurements = query.isEmpty
      ? data
      : data.where((m) {
        return m.name.toLowerCase().contains(query.toLowerCase()) ||
        m.phone.contains(query);
      }).toList();
      isLoading = false;
    });
  }

  // ☁️ ONE-CLICK SYNC LATEST MEASUREMENT DATA FROM GOOGLE SHEETS (OWNER ONLY)
  Future<void> _syncMeasurementsFromSheet() async {
    if (_isSyncing) return;

    setState(() => _isSyncing = true);
    try {
      final cfg = await DBHelper.getSyncConfig();
      if ((cfg['scriptUrl'] ?? '').trim().isEmpty) {
        throw Exception(
          '[IMP-101] Google Script URL is missing. Open Configuration and enter it.',
        );
      }
      if ((cfg['secretKey'] ?? '').trim().isEmpty) {
        throw Exception(
          '[IMP-111] Secret Key is not set. Open Configuration and enter it.',
        );
      }

      final http.Response scriptResponse = await _fetchDatabaseFromScript(cfg);
      final String? problem = BackupService.explainServerReply(scriptResponse);
      if (problem != null) throw Exception(problem);

      dynamic decoded;
      try {
        decoded = jsonDecode(scriptResponse.body);
      } catch (_) {
        decoded = null;
      }
      if (decoded is! Map) {
        throw Exception(
          'Unexpected response from Google Script. Check your Script URL and deployment.',
        );
      }
      if (decoded['status'] == 'error') {
        throw Exception(
          decoded['message']?.toString() ?? 'Google Script returned an error.',
        );
      }

      final dynamic dbRaw = decoded['database'];
      if (dbRaw is! Map) {
        throw Exception('Google Script did not return database records.');
      }
      final Map<String, dynamic> dbData = Map<String, dynamic>.from(dbRaw);

      final bool hasAnyMeasurementTable =
      _measurementTables.any((t) => dbData.containsKey(t));
      if (!hasAnyMeasurementTable) {
        throw Exception('No measurement tables found in Google Sheet.');
      }

      final int customerCount = await _writeMeasurementTables(dbData);

      await _loadMeasurements();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Live measurements updated ($customerCount customer record${customerCount == 1 ? '' : 's'}).',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    } on SocketException {
      _showSyncError('No internet connection. Please check your network.');
    } on TimeoutException {
      _showSyncError('Sync timed out. Please try again.');
    } catch (e) {
      final String msg = e.toString().replaceFirst('Exception: ', '');
      _showSyncError('Sync failed: $msg');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<http.Response> _fetchDatabaseFromScript(
    Map<String, String> cfg) async {
      final client = http.Client();
      try {
        final request = http.Request('POST', Uri.parse(cfg['scriptUrl']!))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          ...DBHelper.buildSyncAuth(cfg),
          'action': 'fetch_full_database',
        })
        ..followRedirects = false;

        final streamedResponse =
        await client.send(request).timeout(const Duration(seconds: 45));
        http.Response response = await http.Response.fromStream(streamedResponse);

        if (response.statusCode == 302 || response.statusCode == 303) {
          final String? redirectUrl = response.headers['location'];
          if (redirectUrl != null) {
            response = await http
            .get(Uri.parse(redirectUrl))
            .timeout(const Duration(seconds: 45));
          }
        }
        return response;
      } finally {
        client.close();
      }
    }

    Future<int> _writeMeasurementTables(Map<String, dynamic> data) async {
      final db = await DBHelper.db;
      final String customersDir = await _getTargetDirectoryPath('customers');
      final String measurementsDir =
      await _getTargetDirectoryPath('measurements');

      final Map<String, dynamic> columnsByTable = {};
      for (final String table in _measurementTables) {
        if (!data.containsKey(table)) continue;
        final info = await db.rawQuery('PRAGMA table_info($table)');
        if (info.isEmpty) continue;
        columnsByTable[table] = info.map((c) => c['name'].toString()).toSet();
      }

      final Map<String, dynamic> prepared = {};
      for (final String table in _measurementTables) {
        final Set<String>? columns = columnsByTable[table] as Set<String>?;
        if (columns == null) continue;

        final dynamic rawRows = data[table];
        final List rows = rawRows is List ? rawRows : [];
        final List cleaned = [];

        for (final dynamic r in rows) {
          if (r is! Map) continue;
          final Map<String, Object?> row = _cleanRow(r, columns);
          if (row.isEmpty) continue;

          final Object? images = row['images'];
          if (images != null && images.toString().trim().isNotEmpty) {
            final ImageRemapResult res = ImportImageRefs.remap(
              images.toString(),
              customersDir,
              measurementsDir,
              null,
            );
            row['images'] = res.value;
          }
          cleaned.add(row);
        }

        prepared[table] = cleaned;
      }

      // Atomic transaction: updates only measurement tables, leaves Owner's other tables untouched
      await db.transaction((txn) async {
        for (final String table in _measurementTables) {
          final List? rows = prepared[table] as List?;
          if (rows == null) continue;

          await txn.delete(table);
          final Batch batch = txn.batch();
          for (final dynamic item in rows) {
            final Map<String, Object?> row = item as Map<String, Object?>;
            batch.insert(
              table,
              row,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await batch.commit(noResult: true);
        }
      });

      final List? tempList = prepared['tempcustomer'] as List?;
      return tempList?.length ?? 0;
    }

    Map<String, Object?> _cleanRow(Map raw, Set<String> columns) {
      final Map<String, Object?> out = {};
      raw.forEach((k, v) {
        final String key = k.toString();
        if (!columns.contains(key)) return;
        if (v == null || v is num || v is String) {
          out[key] = v;
        } else if (v is bool) {
          out[key] = v ? 1 : 0;
        } else {
          out[key] = jsonEncode(v);
        }
      });

      final bool allBlank =
      out.values.every((v) => v == null || (v is String && v.trim().isEmpty));
      if (allBlank) return {};

      if (out.containsKey('id')) {
        final Object? id = out['id'];
        if (id is String) {
          final int? n =
          int.tryParse(id.trim()) ?? double.tryParse(id.trim())?.toInt();
          if (n == null) {
            out.remove('id');
          } else {
            out['id'] = n;
          }
        }
      }
      return out;
    }

    Future<String> _getTargetDirectoryPath(String subFolder) async {
      String? sdCardRootPath;
      const String internalRootPath = '/storage/emulated/0';

      try {
        final List<Directory>? extDirs = await getExternalStorageDirectories();
        if (extDirs != null && extDirs.length > 1) {
          final String appSpecificSdPath = extDirs[1].path;
          final int androidIndex = appSpecificSdPath.indexOf('/Android/');
          if (androidIndex != -1) {
            sdCardRootPath = appSpecificSdPath.substring(0, androidIndex);
          }
        }
      } catch (_) {}

      if (sdCardRootPath != null) {
        final Directory sdDir =
        Directory('$sdCardRootPath/Pictures/.AshaGrillHouse/$subFolder');
        try {
          if (await sdDir.exists()) return sdDir.path;
          await sdDir.create(recursive: true);
          return sdDir.path;
        } catch (_) {}
      }

      final Directory internalDir =
      Directory('$internalRootPath/Pictures/.AshaGrillHouse/$subFolder');
      try {
        if (!await internalDir.exists()) {
          await internalDir.create(recursive: true);
        }
      } catch (_) {}
      return internalDir.path;
    }

    void _showSyncError(String message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
    }

    // 🔍 Filter List
    void _filterMeasurements(String query) {
      if (query.isEmpty) {
        setState(() => filteredMeasurements = allMeasurements);
      } else {
        setState(() {
          filteredMeasurements = allMeasurements.where((m) {
            return m.name.toLowerCase().contains(query.toLowerCase()) ||
            m.phone.contains(query);
          }).toList();
        });
      }
    }

    // 🎤 UNIFIED VOICE LOGIC
    void _toggleMic(TextEditingController targetController,
                    {StateSetter? modalState}) async {
                      if (_listeningController == targetController) {
                        await speech.stop();
                        _updateMicState(null, modalState);
                        return;
                      }

                      bool available = await speech.initialize(
                        onStatus: (status) {
                          if (status == 'done' || status == 'notListening') {
                            _updateMicState(null, modalState);
                          }
                        },
                        onError: (error) => _updateMicState(null, modalState),
                      );

                      if (available) {
                        _updateMicState(targetController, modalState);

                        speech.listen(
                          localeId: "bn_IN",
                          onResult: (result) {
                            targetController.text = result.recognizedWords;
                            targetController.selection = TextSelection.collapsed(
                              offset: targetController.text.length,
                            );

                            if (targetController == _searchController) {
                              _filterMeasurements(result.recognizedWords);
                            }

                            _updateMicState(targetController, modalState);
                          },
                        );
                      } else {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Microphone permission denied.")),
                        );
                      }
                    }

                    // 📞 FETCH RECENT CALLS (For Bottom Sheet)
                    Future<void> _showRecentCalls(
                      BuildContext sheetContext, TextEditingController phoneController) async {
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
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                                              child: const Icon(Icons.phone,
                                                                color: Colors.deepOrange),
                                            ),
                                            title: Text(entry.name ?? "Unknown"),
                                            subtitle: Text(entry.number ?? ""),
                                            onTap: () {
                                              if (entry.number != null) {
                                                String cleanNumber =
                                                entry.number!.replaceAll(RegExp(r'\D'), '');
                                                if (cleanNumber.length > 10) {
                                                  cleanNumber = cleanNumber
                                                  .substring(cleanNumber.length - 10);
                                                }
                                                phoneController.text = "+91$cleanNumber";
                                              }
                                              Navigator.pop(context);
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
                              content: Text(
                                "Call log permission denied",
                                style: TextStyle(color: Colors.white),
                              ),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      }

                      // Safely updates UI in both Main Page and Bottom Sheet
                      void _updateMicState(
                        TextEditingController? controller, StateSetter? modalState) {
                        _listeningController = controller;
                        if (modalState != null) modalState(() {});
                        if (mounted) setState(() {});
                        }

                        // 🗑️ Delete from Database
                        Future<void> _deleteMeasurement(Measurement m) async {
                          bool confirm = await showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              shape:
                              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              title: const Text("Delete Record?"),
                              content:
                              Text("Are you sure you want to delete ${m.name}'s measurement?"),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context, false),
                                  child:
                                  const Text("CANCEL", style: TextStyle(color: Colors.grey)),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child:
                                  const Text("DELETE", style: TextStyle(color: Colors.red)),
                                ),
                              ],
                            ),
                          ) ??
                          false;

                          if (confirm) {
                            await DBHelper.deletePriceAgreement(m.id!);
                            await DBHelper.executeRawQuery(
                              "DELETE FROM measurements WHERE customerId = ${m.id}");
                            await DBHelper.deleteMeasurement(m.id!);
                            BackupService.autoBackupOnAppOpen();

                            _loadMeasurements();

                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Measurement record completely deleted."),
                                ),
                              );
                            }
                          }
                        }

                        // ➕ Add New Bottom Sheet
                        void _showAddNewBottomSheet() {
                          final _formKey = GlobalKey<FormState>();
                          final TextEditingController _nameController = TextEditingController();
                          final TextEditingController _addressController = TextEditingController();
                          final TextEditingController _phoneController =
                          TextEditingController(text: "+91");

                          List<Customer>? _allDbCustomers;
                          List<Customer> _matchedCustomers = [];
                          bool _isExistingCustomer = false;

                          speech.stop();
                          _updateMicState(null, null);

                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (BuildContext sheetContext) {
                              return StatefulBuilder(
                                builder: (BuildContext statefulContext, StateSetter setModalState) {
                                  if (_allDbCustomers == null) {
                                    DBHelper.getCustomers().then((list) {
                                      setModalState(() {
                                        _allDbCustomers = list;
                                      });
                                    });
                                  }

                                  void _updateSuggestions() {
                                    if (_isExistingCustomer) {
                                      _matchedCustomers = [];
                                      return;
                                    }

                                    final nameQuery = _nameController.text.trim().toLowerCase();
                                    String typedPhone = _phoneController.text.trim();
                                    String cleanPhoneQuery = typedPhone
                                    .replaceAll("+91", "")
                                    .replaceAll(RegExp(r'\D'), "");

                                    if (nameQuery.isEmpty && cleanPhoneQuery.isEmpty) {
                                      _matchedCustomers = [];
                                    } else {
                                      _matchedCustomers = (_allDbCustomers ?? []).where((c) {
                                        bool matchesName = nameQuery.isNotEmpty &&
                                        c.name.toLowerCase().contains(nameQuery);

                                        bool matchesPhone = false;
                                        if (cleanPhoneQuery.isNotEmpty) {
                                          String cleanDbPhone =
                                          c.phone.replaceAll(RegExp(r'\D'), '');
                                          String dbLast10 = cleanDbPhone.length >= 10
                                          ? cleanDbPhone.substring(cleanDbPhone.length - 10)
                                          : cleanDbPhone;
                                          String queryLast10 = cleanPhoneQuery.length >= 10
                                          ? cleanPhoneQuery.substring(cleanPhoneQuery.length - 10)
                                          : cleanPhoneQuery;

                                          matchesPhone = dbLast10.contains(queryLast10) ||
                                          cleanDbPhone.contains(cleanPhoneQuery) ||
                                          c.phone.contains(cleanPhoneQuery);
                                        }

                                        return matchesName || matchesPhone;
                                      }).toList();
                                    }
                                  }

                                  _updateSuggestions();

                                  return Padding(
                                    padding: EdgeInsets.only(
                                      bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.only(
                                        left: 24, right: 24, top: 16, bottom: 24),
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                                        ),
                                        child: SingleChildScrollView(
                                          physics: const BouncingScrollPhysics(),
                                          child: Form(
                                            key: _formKey,
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Center(
                                                  child: Container(
                                                    width: 50,
                                                    height: 5,
                                                    decoration: BoxDecoration(
                                                      color: Colors.grey.shade300,
                                                      borderRadius: BorderRadius.circular(10),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 24),

                                                const Text(
                                                  "নতুন খদ্দেরের মাপ",
                                                  style: TextStyle(
                                                    fontSize: 22,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                                const SizedBox(height: 24),

                                                // CUSTOMER NAME FIELD
                                                TextFormField(
                                                  controller: _nameController,
                                                  style: const TextStyle(
                                                    fontSize: 18, fontWeight: FontWeight.w600),
                                                    decoration: InputDecoration(
                                                      labelText: "Customer Name *",
                                                      contentPadding: const EdgeInsets.symmetric(
                                                        vertical: 18, horizontal: 16),
                                                        prefixIcon: const Icon(Icons.person_outline,
                                                                               color: Colors.deepOrange),
                                                                                suffixIcon: _isExistingCustomer
                                                                                ? IconButton(
                                                                                  icon: const Icon(Icons.lock_open_rounded,
                                                                                                   color: Colors.blue, size: 24),
                                                                                             tooltip: "Unlock profile fields",
                                                                                             onPressed: () {
                                                                                               setModalState(() {
                                                                                                 _nameController.clear();
                                                                                                 _phoneController.text = "+91";
                                                                                                 _addressController.clear();
                                                                                                 _isExistingCustomer = false;
                                                                                               });
                                                                                             },
                                                                                )
                                                                                : IconButton(
                                                                                  icon: Icon(
                                                                                    _listeningController == _nameController
                                                                                    ? Icons.mic
                                                                                    : Icons.mic_none,
                                                                                    color: _listeningController ==
                                                                                    _nameController
                                                                                    ? Colors.red
                                                                                    : Colors.deepOrange,
                                                                                    size: 26,
                                                                                  ),
                                                                                  onPressed: () => _toggleMic(_nameController,
                                                                                  modalState: setModalState),
                                                                                ),
                                                                                filled: true,
                                                                                fillColor: Colors.grey.shade50,
                                                                                border: OutlineInputBorder(
                                                                                  borderRadius: BorderRadius.circular(12),
                                                                                  borderSide: BorderSide.none,
                                                                                ),
                                                    ),
                                                    onChanged: (val) {
                                                      setModalState(() {
                                                        if (_isExistingCustomer) {
                                                          _isExistingCustomer = false;
                                                        }
                                                      });
                                                    },
                                                    validator: (value) =>
                                                    (value == null || value.trim().isEmpty)
                                                    ? "Required"
                                                    : null,
                                                ),

                                                const SizedBox(height: 16),

                                                // 📞 PHONE NUMBER FIELD
                                                TextFormField(
                                                  controller: _phoneController,
                                                  keyboardType: TextInputType.phone,
                                                  readOnly: _isExistingCustomer,
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w600,
                                                    color: _isExistingCustomer
                                                    ? Colors.grey.shade600
                                                    : Colors.black87,
                                                  ),
                                                  decoration: InputDecoration(
                                                    labelText: _isExistingCustomer
                                                    ? "Phone Number (Linked Profile)"
                                                    : "Phone Number",
                                                    contentPadding: const EdgeInsets.symmetric(
                                                      vertical: 18, horizontal: 16),
                                                      prefixIcon: Icon(
                                                        _isExistingCustomer
                                                        ? Icons.lock_outline
                                                        : Icons.phone_outlined,
                                                        color: _isExistingCustomer
                                                        ? Colors.grey
                                                        : Colors.blue,
                                                      ),
                                                      suffixIcon: _isExistingCustomer
                                                      ? null
                                                      : IconButton(
                                                        icon: const Icon(Icons.history_rounded,
                                                                         color: Colors.deepOrange),
                                                                   tooltip: "Fetch from call log",
                                                                   onPressed: () => _showRecentCalls(
                                                                     statefulContext, _phoneController),
                                                      ),
                                                      filled: true,
                                                      fillColor: _isExistingCustomer
                                                      ? Colors.grey.shade200
                                                      : Colors.grey.shade50,
                                                      border: OutlineInputBorder(
                                                        borderRadius: BorderRadius.circular(12),
                                                        borderSide: BorderSide.none,
                                                      ),
                                                  ),
                                                  onChanged: (val) {
                                                    String rawVal = val;

                                                    if (rawVal.startsWith('+91')) {
                                                      rawVal = rawVal.substring(3);
                                                    } else if (rawVal.startsWith('+')) {
                                                      rawVal = rawVal.substring(1);
                                                    }

                                                    String pureNumber =
                                                    rawVal.replaceAll(RegExp(r'\D'), '');

                                                    while (pureNumber.startsWith('91') &&
                                                      pureNumber.length > 10) {
                                                      pureNumber = pureNumber.substring(2);
                                                      }

                                                      if (pureNumber.length > 10) {
                                                        pureNumber = pureNumber.substring(0, 10);
                                                      }

                                                      String formattedText = "+91$pureNumber";

                                                    if (val != formattedText) {
                                                      _phoneController.value = TextEditingValue(
                                                        text: formattedText,
                                                        selection: TextSelection.collapsed(
                                                          offset: formattedText.length),
                                                      );
                                                    }

                                                    setModalState(() {
                                                      if (_isExistingCustomer) {
                                                        _isExistingCustomer = false;
                                                      }
                                                    });
                                                  },
                                                ),

                                                // 🌟 DETECTED EXISTING CUSTOMERS SCROLLABLE COMPONENT
                                                if (_matchedCustomers.isNotEmpty) ...[
                                                  const SizedBox(height: 14),
                                                  const Row(
                                                    children: [
                                                      Icon(Icons.people_outline_rounded,
                                                           size: 16, color: Colors.blueGrey),
                                                            SizedBox(width: 6),
                                                            Text(
                                                              "Existing Profiles Found (Tap to Autofill):",
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                fontWeight: FontWeight.bold,
                                                                color: Colors.blueGrey,
                                                              ),
                                                            ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Container(
                                                    constraints: const BoxConstraints(maxHeight: 180),
                                                    decoration: BoxDecoration(
                                                      color: Colors.grey.shade50,
                                                      borderRadius: BorderRadius.circular(14),
                                                      border: Border.all(
                                                        color: Colors.grey.shade200, width: 1.5),
                                                    ),
                                                    child: ListView.separated(
                                                      shrinkWrap: true,
                                                      physics: const BouncingScrollPhysics(),
                                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                                      itemCount: _matchedCustomers.length,
                                                      separatorBuilder: (context, index) => Divider(
                                                        color: Colors.grey.shade200, height: 1),
                                                        itemBuilder: (context, idx) {
                                                          final customer = _matchedCustomers[idx];
                                                          return ListTile(
                                                            dense: true,
                                                            leading: CircleAvatar(
                                                              backgroundColor: Colors.blue.shade50,
                                                              radius: 15,
                                                              child: const Icon(Icons.person,
                                                                                size: 15, color: Colors.blue),
                                                            ),
                                                            title: Text(
                                                              customer.name,
                                                              style: const TextStyle(
                                                                fontWeight: FontWeight.bold,
                                                                fontSize: 14,
                                                                color: Colors.black87,
                                                              ),
                                                            ),
                                                            subtitle: Text(
                                                              "${customer.phone}${customer.address.isNotEmpty ? ' • ${customer.address}' : ''}",
                                                              style: TextStyle(
                                                                color: Colors.grey.shade600,
                                                                fontSize: 12,
                                                              ),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                            onTap: () {
                                                              setModalState(() {
                                                                _nameController.text = customer.name;
                                                                String safePhone = customer.phone;
                                                                if (!safePhone.startsWith('+91')) {
                                                                  safePhone =
                                                                  "+91${safePhone.replaceAll(RegExp(r'\D'), '')}";
                                                                }
                                                                _phoneController.text = safePhone;
                                                                _addressController.text =
                                                                customer.address;
                                                                _isExistingCustomer = true;
                                                                _matchedCustomers = [];
                                                              });
                                                            },
                                                          );
                                                        },
                                                    ),
                                                  ),
                                                ],

                                                const SizedBox(height: 16),

                                                // 📍 ADDRESS FIELD
                                                TextFormField(
                                                  controller: _addressController,
                                                  readOnly: _isExistingCustomer,
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w600,
                                                    color: _isExistingCustomer
                                                    ? Colors.grey.shade600
                                                    : Colors.black87,
                                                  ),
                                                  decoration: InputDecoration(
                                                    labelText: _isExistingCustomer
                                                    ? "Address (Linked Profile)"
                                                    : "Address",
                                                    contentPadding: const EdgeInsets.symmetric(
                                                      vertical: 18, horizontal: 16),
                                                      prefixIcon: Icon(
                                                        _isExistingCustomer
                                                        ? Icons.lock_outline
                                                        : Icons.location_on_outlined,
                                                        color: _isExistingCustomer
                                                        ? Colors.grey
                                                        : Colors.green,
                                                      ),
                                                      suffixIcon: _isExistingCustomer
                                                      ? null
                                                      : IconButton(
                                                        icon: Icon(
                                                          _listeningController == _addressController
                                                          ? Icons.mic
                                                          : Icons.mic_none,
                                                          color: _listeningController ==
                                                          _addressController
                                                          ? Colors.red
                                                          : Colors.green,
                                                          size: 26,
                                                        ),
                                                        onPressed: () => _toggleMic(
                                                          _addressController,
                                                          modalState: setModalState),
                                                      ),
                                                      filled: true,
                                                      fillColor: _isExistingCustomer
                                                      ? Colors.grey.shade200
                                                      : Colors.grey.shade50,
                                                      border: OutlineInputBorder(
                                                        borderRadius: BorderRadius.circular(12),
                                                        borderSide: BorderSide.none,
                                                      ),
                                                  ),
                                                ),
                                                const SizedBox(height: 32),

                                                // ➡️ SAVE BUTTON
                                                Align(
                                                  alignment: Alignment.centerRight,
                                                  child: ElevatedButton(
                                                    onPressed: () async {
                                                      if (_formKey.currentState!.validate()) {
                                                        Measurement newRecord = Measurement(
                                                          name: _nameController.text.trim(),
                                                          phone: _phoneController.text.trim() == "+91"
                                                          ? ""
                                                          : _phoneController.text.trim(),
                                                          address: _addressController.text.trim(),
                                                          createdAt: DateTime.now().toIso8601String(),
                                                        );

                                                        await DBHelper.insertMeasurement(newRecord);
                                                        BackupService.autoBackupOnAppOpen();

                                                        List<Measurement> updatedList =
                                                        await DBHelper.getMeasurements();
                                                        Measurement createdRecord =
                                                        updatedList.lastWhere(
                                                          (m) =>
                                                          m.name == newRecord.name &&
                                                          m.phone == newRecord.phone,
                                                          orElse: () => newRecord,
                                                        );

                                                        speech.stop();
                                                        _updateMicState(null, null);
                                                        _loadMeasurements();

                                                        if (!mounted) return;

                                                        Navigator.pop(statefulContext);
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          const SnackBar(
                                                            content: Text("Measurement record added!"),
                                                            backgroundColor: Colors.green,
                                                            behavior: SnackBarBehavior.floating,
                                                            duration: Duration(milliseconds: 1000),
                                                          ),
                                                        );

                                                        await Future.delayed(
                                                          const Duration(milliseconds: 400));

                                                        if (!mounted) return;
                                                        Navigator.push(
                                                          context,
                                                          MaterialPageRoute(
                                                            builder: (context) => MeasurementDetailPage(
                                                              measurement: createdRecord),
                                                          ),
                                                        );
                                                      }
                                                    },
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.deepOrange,
                                                      foregroundColor: Colors.white,
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 32, vertical: 16),
                                                          shape: RoundedRectangleBorder(
                                                            borderRadius: BorderRadius.circular(16),
                                                          ),
                                                          elevation: 2,
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Text(
                                                          "SAVE",
                                                          style: TextStyle(
                                                            fontSize: 16,
                                                            fontWeight: FontWeight.bold,
                                                            letterSpacing: 1.2,
                                                          ),
                                                        ),
                                                        SizedBox(width: 8),
                                                        Icon(Icons.check_circle_outline, size: 22),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ),
                                  );
                                },
                              );
                            },
                          ).then((_) {
                            speech.stop();
                            _updateMicState(null, null);
                          });
                        }

                        @override
                        Widget build(BuildContext context) {
                          return Scaffold(
                            backgroundColor: const Color(0xfff4f6fb),
                            appBar: AppBar(
                              title: const Text(
                                "খদ্দেরের মাপ",
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              backgroundColor: Colors.deepOrange,
                              elevation: 0,
                              iconTheme: const IconThemeData(color: Colors.white),
                              actions: [
                                // ☁️ ONE-CLICK SYNC BUTTON (VISIBLE FOR BOTH OWNER & MEMBER)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                                  child: Tooltip(
                                    message: "Sync latest measurements",
                                    child: Material(
                                      color: Colors.white.withOpacity(0.2),
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: _isSyncing ? null : _syncMeasurementsFromSheet,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10),
                                          alignment: Alignment.center,
                                          child: _isSyncing
                                          ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: Colors.white,
                                            ),
                                          )
                                          : const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.cloud_download_rounded,
                                                color: Colors.white,
                                                size: 19,
                                              ),
                                              SizedBox(width: 4),
                                              Text(
                                                "Sync",
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),

                                // ➕ ADD BUTTON
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
                                  child: ElevatedButton.icon(
                                    onPressed: _showAddNewBottomSheet,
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
                                const SizedBox(width: 8),
                              ],
                            ),




                            body: Column(
                              children: [
                                // 🔍 MAIN LOOKUP SEARCH BAR
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.03),
                                        blurRadius: 8,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: TextField(
                                    controller: _searchController,
                                    onChanged: _filterMeasurements,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      color: Colors.black87,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: "Search customer name or phone...",
                                      hintStyle:
                                      TextStyle(fontSize: 16, color: Colors.grey.shade500),
                                      prefixIcon: const Icon(Icons.search,
                                                             color: Colors.deepOrange, size: 24),
                                                             suffixIcon: _searchController.text.isNotEmpty
                                                             ? IconButton(
                                                               icon: const Icon(Icons.clear_rounded,
                                                                                color: Colors.deepOrange, size: 24),
                                                                          tooltip: "Clear search",
                                                                          onPressed: () {
                                                                            _searchController.clear();
                                                                            _filterMeasurements('');
                                                                            if (_listeningController == _searchController) {
                                                                              speech.stop();
                                                                              _updateMicState(null, null);
                                                                            }
                                                                            setState(() {});
                                                                          },
                                                             )
                                                             : IconButton(
                                                               icon: Icon(
                                                                 _listeningController == _searchController
                                                                 ? Icons.mic
                                                                 : Icons.mic_none,
                                                                 color: _listeningController == _searchController
                                                                 ? Colors.red
                                                                 : Colors.grey,
                                                                 size: 24,
                                                               ),
                                                               onPressed: () => _toggleMic(_searchController),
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

                                // 📄 LIST SECTION
                                Expanded(
                                  child: isLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(color: Colors.deepOrange),
                                  )
                                  : filteredMeasurements.isEmpty
                                  ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.straighten,
                                             size: 60, color: Colors.grey.shade300),
                                             const SizedBox(height: 16),
                                             Text(
                                               "No records found.",
                                               style: TextStyle(
                                                 color: Colors.grey.shade500,
                                                 fontSize: 16,
                                               ),
                                             ),
                                      ],
                                    ),
                                  )
                                  : ListView.builder(
                                    padding: const EdgeInsets.all(16),
                                    itemCount: filteredMeasurements.length,
                                    itemBuilder: (context, index) {
                                      final Measurement m = filteredMeasurements[index];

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
                                            ),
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
                                            onTap: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                  MeasurementDetailPage(measurement: m),
                                                ),
                                              ).then((_) => _loadMeasurements());
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.all(14),
                                                    decoration: BoxDecoration(
                                                      color: Colors.deepOrange
                                                      .withOpacity(0.08),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(
                                                      Icons.straighten_rounded,
                                                      color: Colors.deepOrange,
                                                      size: 24,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 16),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                      children: [
                                                        Text(
                                                          m.name,
                                                          style: const TextStyle(
                                                            fontSize: 15,
                                                            fontWeight: FontWeight.bold,
                                                            color: Colors.black87,
                                                          ),
                                                        ),
                                                        const SizedBox(height: 6),
                                                        if (m.phone.isNotEmpty)
                                                          Row(
                                                            children: [
                                                              const Icon(
                                                                Icons.phone_rounded,
                                                                size: 14,
                                                                color: Colors.grey,
                                                              ),
                                                              const SizedBox(width: 4),
                                                              Text(
                                                                m.phone,
                                                                style: const TextStyle(
                                                                  color: Colors.grey,
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                  FontWeight.w500,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(height: 2),
                                                          if (m.address.isNotEmpty)
                                                            Row(
                                                              children: [
                                                                const Icon(
                                                                  Icons.location_on_rounded,
                                                                  size: 14,
                                                                  color: Colors.grey,
                                                                ),
                                                                const SizedBox(width: 4),
                                                                Expanded(
                                                                  child: Text(
                                                                    m.address,
                                                                    maxLines: 1,
                                                                    overflow:
                                                                    TextOverflow.ellipsis,
                                                                    style: const TextStyle(
                                                                      color: Colors.grey,
                                                                      fontSize: 13,
                                                                      fontWeight:
                                                                      FontWeight.w500,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                      ],
                                                    ),
                                                  ),
                                                  IconButton(
                                                    icon: const Icon(
                                                      Icons.delete_outline_rounded,
                                                      color: Colors.redAccent,
                                                    ),
                                                    tooltip: "Delete",
                                                    onPressed: () => _deleteMeasurement(m),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
}
