import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'models/customer.dart';
import 'models/measurement.dart';

typedef JsonMap = Map<String, dynamic>;
typedef StringMap = Map<String, String>;

class DBHelper {
  static Database? _db;

  static Future<Database> get db async {
    if (_db != null) return _db!;
    _db = await initDB();
    return _db!;
  }

  static Future<Database> initDB() async {
    String path = p.join(await getDatabasesPath(), "customer.db");

    return await openDatabase(
      path,
      version: 7, // was 6
      onCreate: (db, version) async {

        await db.execute('''
        CREATE TABLE customers(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT,
          phone TEXT,
          address TEXT,
          due TEXT,
          images TEXT,
          createdAt TEXT,
          dueHistory TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE transactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          customerId INTEGER,
          amount TEXT,
          date TEXT,
          note TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE tempcustomer(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT,
          phone TEXT,
          address TEXT,
          createdAt TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE measurements(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          customerId INTEGER,
          height TEXT,
          length TEXT,
          note TEXT,
          images TEXT,
          createdAt TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE expenses (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT,
          amount TEXT,
          date TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE config (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          googleScriptUrl TEXT,
          appPassword TEXT,
          status TEXT,
          secretKey TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE orders(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          item TEXT,
          qty TEXT,
          unit TEXT,
          date TEXT,
          status TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE backup (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          date TEXT,
          issue TEXT,
          status TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS messages (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          customerId INTEGER,
          message TEXT,
          date TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS pins (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          customerId INTEGER
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS price_agreements (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          measurementId INTEGER,
          priceListJson TEXT,
          sentMessage TEXT,
          createdAt TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS backup_settings (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          isEnabled INTEGER DEFAULT 0
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS receipt_calculations (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          customerId INTEGER,
          calculationJson TEXT,
          datetime TEXT
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS expense_keywords (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          keyword TEXT UNIQUE
        )
        ''');

        await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          appIcon TEXT DEFAULT '',
          appLogo TEXT DEFAULT '',
          appBanner TEXT DEFAULT '',
          galleryWebLink TEXT DEFAULT '',
          ownerName TEXT DEFAULT '',
          ownerPhoto TEXT DEFAULT '',
          shopName TEXT DEFAULT '',
          shortDescription TEXT DEFAULT '',
          shopPhone TEXT DEFAULT '',
          shopEmail TEXT DEFAULT '',
          shopAddress TEXT DEFAULT '',
          shopDescription TEXT DEFAULT '',
          websiteLink TEXT DEFAULT '',
          externalQrImage TEXT DEFAULT '',
          shopStampImage TEXT DEFAULT '',
          upiId TEXT DEFAULT '',
          gstNumber TEXT DEFAULT '',
          socialLink1 TEXT DEFAULT '',
          socialLink2 TEXT DEFAULT '',
          updatedAt TEXT DEFAULT ''
        )
        ''');
      },

      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE customers ADD COLUMN dueHistory TEXT DEFAULT '{}'");
        }
        if (oldVersion < 3) {
          await db.execute("DROP TABLE IF EXISTS config");
          await db.execute('''
          CREATE TABLE config (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            googleScriptUrl TEXT,
            appPassword TEXT,
            status TEXT
          )
          ''');
        }
        if (oldVersion < 4) {
          await db.execute("ALTER TABLE config ADD COLUMN secretKey TEXT DEFAULT ''");
        }
        if (oldVersion < 5) {
          await db.execute('''
          CREATE TABLE IF NOT EXISTS app_settings (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            appIcon TEXT DEFAULT '',
            appLogo TEXT DEFAULT '',
            appBanner TEXT DEFAULT '',
            galleryWebLink TEXT DEFAULT '',
            ownerName TEXT DEFAULT '',
            ownerPhoto TEXT DEFAULT '',
            shopName TEXT DEFAULT '',
            shortDescription TEXT DEFAULT '',
            shopPhone TEXT DEFAULT '',
            shopEmail TEXT DEFAULT '',
            shopAddress TEXT DEFAULT '',
            shopDescription TEXT DEFAULT '',
            websiteLink TEXT DEFAULT '',
            externalQrImage TEXT DEFAULT '',
            shopStampImage TEXT DEFAULT '',
            upiId TEXT DEFAULT '',
            gstNumber TEXT DEFAULT '',
            socialLink1 TEXT DEFAULT '',
            socialLink2 TEXT DEFAULT '',
            updatedAt TEXT DEFAULT ''
          )
          ''');
        }
        if (oldVersion < 7) {
          final cols = await db.rawQuery("PRAGMA table_info(app_settings)");
          final existingNames = cols.map((c) => c['name'].toString()).toSet();

          Future<void> addColIfMissing(String colName) async {
            if (!existingNames.contains(colName)) {
              await db.execute("ALTER TABLE app_settings ADD COLUMN $colName TEXT DEFAULT ''");
            }
          }

          await addColIfMissing('appIcon');
          await addColIfMissing('appBanner');
          await addColIfMissing('ownerName');
          await addColIfMissing('shortDescription');
          await addColIfMissing('shopEmail');
          await addColIfMissing('shopStampImage');
          await addColIfMissing('upiId');
          await addColIfMissing('gstNumber');
          await addColIfMissing('socialLink1');
          await addColIfMissing('socialLink2');
        }
      },
    );
  }

  // ==========================================
  // CUSTOMER OPERATIONS
  // ==========================================
  static Future<int> insert(Customer c) async {
    final dbClient = await db;
    return await dbClient.insert("customers", c.toMap());
  }

  static Future<List<Customer>> getCustomers() async {
    final dbClient = await db;
    final res = await dbClient.query("customers", orderBy: "id DESC");

    return res.map((e) => Customer(
      id: e['id'] as int,
      name: e['name'].toString(),
      phone: e['phone'].toString(),
      address: e['address'].toString(),
      due: e['due'].toString(),
      images: e['images'].toString(),
      createdAt: e['createdAt']?.toString() ?? "",
    )).toList();
  }

  static Future deleteCustomerCompletely(int customerId) async {
    final dbClient = await db;
    await dbClient.delete("transactions", where: "customerId=?", whereArgs: [customerId]);
    await dbClient.delete("messages", where: "customerId=?", whereArgs: [customerId]);
    await dbClient.delete("pins", where: "customerId=?", whereArgs: [customerId]);
    await dbClient.delete("receipt_calculations", where: "customerId=?", whereArgs: [customerId]);
    await dbClient.delete("customers", where: "id=?", whereArgs: [customerId]);
  }

  static Future<bool> customerExists(String name, String phone, String address) async {
    final dbClient = await db;
    final res = await dbClient.query(
      "customers",
      where: "name=? AND phone=? AND address=?",
      whereArgs: [name, phone, address],
    );
    return res.isNotEmpty;
  }

  static Future updateCustomerDue(int id, double newDue) async {
    final dbClient = await db;
    final res = await dbClient.query("customers", columns: ["dueHistory"], where: "id=?", whereArgs: [id]);
    JsonMap historyMap = {};

    if (res.isNotEmpty && res.first['dueHistory'] != null) {
      try {
        historyMap = jsonDecode(res.first['dueHistory'].toString());
      } catch (e) {
        print("Error parsing history: $e");
      }
    }

    DateTime dt = DateTime.now();
    String now = "${dt.day}-${dt.month}-${dt.year} ${dt.hour}:${dt.minute}:${dt.second}";

    historyMap[now] = newDue.toString();

    await dbClient.update("customers", {
      "due": newDue.toString(),
      "dueHistory": jsonEncode(historyMap)
    }, where: "id=?", whereArgs: [id]);
  }

  static Future<JsonMap> getCustomerDueHistory(int id) async {
    final dbClient = await db;
    final res = await dbClient.query("customers", columns: ["dueHistory"], where: "id=?", whereArgs: [id]);
    if (res.isNotEmpty && res.first['dueHistory'] != null) {
      try {
        return jsonDecode(res.first['dueHistory'].toString());
      } catch (e) {
        return {};
      }
    }
    return {};
  }

  static Future deleteCustomerDueHistory(int id, String timestampKey) async {
    final dbClient = await db;
    final res = await dbClient.query("customers", columns: ["dueHistory"], where: "id=?", whereArgs: [id]);

    if (res.isNotEmpty && res.first['dueHistory'] != null) {
      try {
        JsonMap historyMap = jsonDecode(res.first['dueHistory'].toString());
        if (historyMap.containsKey(timestampKey)) {
          historyMap.remove(timestampKey);
          await dbClient.update("customers", {
            "dueHistory": jsonEncode(historyMap)
          }, where: "id=?", whereArgs: [id]);
        }
      } catch (e) {
        print("Error deleting history: $e");
      }
    }
  }

  static Future updateCustomerImages(int id, String newImagesString) async {
    final dbClient = await db;
    await dbClient.update("customers", {"images": newImagesString}, where: "id=?", whereArgs: [id]);
  }

  static Future updateCustomerDetails(int id, String name, String phone, String address) async {
    final dbClient = await db;
    await dbClient.update("customers", {"name": name, "phone": phone, "address": address}, where: "id=?", whereArgs: [id]);
  }

  // ==========================================
  // TRANSACTION OPERATIONS
  // ==========================================
  static Future insertTransaction(int customerId, String amount, String date, String note) async {
    final dbClient = await db;
    await dbClient.insert("transactions", {"customerId": customerId, "amount": amount, "date": date, "note": note});
  }

  static Future<List<JsonMap>> getTransactions(int customerId) async {
    final dbClient = await db;
    return await dbClient.query("transactions", where: "customerId = ?", whereArgs: [customerId], orderBy: "id DESC");
  }

  static Future deleteTransaction(int id) async {
    final dbClient = await db;
    await dbClient.delete("transactions", where: "id = ?", whereArgs: [id]);
  }

  // ==========================================
  // MEASUREMENT & TEMP CUSTOMER OPERATIONS
  // ==========================================
  static Future<int> insertMeasurement(Measurement m) async {
    final dbClient = await db;
    return await dbClient.insert("tempcustomer", m.toMap());
  }

  static Future<List<Measurement>> getMeasurements() async {
    final dbClient = await db;
    final res = await dbClient.query("tempcustomer", orderBy: "id DESC");
    return res.map((e) => Measurement(
      id: e['id'] as int,
      name: e['name'].toString(),
      phone: e['phone'].toString(),
      address: e['address'].toString(),
      createdAt: e['createdAt']?.toString() ?? "",
    )).toList();
  }

  static Future deleteMeasurement(int id) async {
    final dbClient = await db;
    await dbClient.delete("tempcustomer", where: "id=?", whereArgs: [id]);
  }

  static Future updateMeasurementImages(int id, String newImagesString) async {
    final dbClient = await db;
    await dbClient.update("tempcustomer", {"images": newImagesString}, where: "id=?", whereArgs: [id]);
  }

  static Future<int> insertDetailedMeasurement(JsonMap data) async {
    final dbClient = await db;
    return await dbClient.insert("measurements", data);
  }

  static Future<List<JsonMap>> getDetailedMeasurements(int customerId) async {
    final dbClient = await db;
    return await dbClient.query("measurements", where: "customerId = ?", whereArgs: [customerId], orderBy: "id DESC");
  }

  static Future deleteDetailedMeasurement(int id) async {
    final dbClient = await db;
    await dbClient.delete("measurements", where: "id=?", whereArgs: [id]);
  }

  // ===============================================
  // EXPENSES
  // ===============================================
  static Future<int> insertExpense(JsonMap data) async {
    final dbClient = await db;
    return await dbClient.insert("expenses", data);
  }

  static Future<List<JsonMap>> getExpenses() async {
    final dbClient = await db;
    return await dbClient.query("expenses", orderBy: "id DESC");
  }

  static Future deleteExpense(int id) async {
    final dbClient = await db;
    await dbClient.delete("expenses", where: "id = ?", whereArgs: [id]);
  }

  static Future<int> insertExpenseKeyword(String keyword) async {
    final dbClient = await db;
    return await dbClient.insert(
      "expense_keywords",
      {"keyword": keyword.trim()},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  static Future<List<String>> getExpenseKeywords() async {
    final dbClient = await db;
    final res = await dbClient.query("expense_keywords", orderBy: "keyword ASC");
    return res.map((e) => e['keyword'].toString()).toList();
  }

  static Future deleteExpenseKeyword(String keyword) async {
    final dbClient = await db;
    await dbClient.delete("expense_keywords", where: "keyword = ?", whereArgs: [keyword]);
  }

  // ====================================================
  // CONFIGURATION METHODS
  // ====================================================
  static Future<int> saveConfig(JsonMap data) async {
    final dbClient = await db;
    data['id'] = 1;
    return await dbClient.insert("config", data, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<JsonMap?> getConfig() async {
    final dbClient = await db;
    final res = await dbClient.query("config", where: "id = 1");
    return res.isNotEmpty ? res.first : null;
  }

  static Future<StringMap> getSyncConfig() async {
    final row = await getConfig() ?? <String, dynamic>{};
    String s(String k) => row[k]?.toString().trim() ?? "";
    return {
      "scriptUrl": s("googleScriptUrl"),
      "secretKey": s("secretKey"),
    };
  }

  static JsonMap buildSyncAuth(StringMap cfg) => {
    "apiKey": cfg["secretKey"],
  };

  static Future<String?> getAppPassword() async {
    final dbClient = await db;
    final List<JsonMap> res = await dbClient.query("config", columns: ['appPassword'], where: "id = 1");
    return res.isNotEmpty ? res.first['appPassword'] as String? : null;
  }

  static Future<String?> getStatus() async {
    final dbClient = await db;
    final List<JsonMap> res = await dbClient.query("config", columns: ['status'], where: "id = 1");
    return res.isNotEmpty ? res.first['status'] as String? : null;
  }

  // ==========================================
  // ORDERS
  // ==========================================
  static Future<int> insertOrder(JsonMap data) async {
    final dbClient = await db;
    return await dbClient.insert("orders", data);
  }

  static Future<List<JsonMap>> getPendingOrders() async {
    final dbClient = await db;
    return await dbClient.query("orders", where: "status = ?", whereArgs: ["pending"], orderBy: "id DESC");
  }

  static Future<List<JsonMap>> getHistoryOrders() async {
    final dbClient = await db;
    return await dbClient.query("orders", where: "status = ?", whereArgs: ["sent"], orderBy: "id DESC");
  }

  static Future sendOrders() async {
    final dbClient = await db;
    DateTime now = DateTime.now();
    String formattedDate = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour > 12 ? now.hour - 12 : now.hour}:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}";
    await dbClient.update("orders", {"status": "sent", "date": formattedDate}, where: "status = ?", whereArgs: ["pending"]);
  }

  static Future deleteOrder(int id) async {
    final dbClient = await db;
    await dbClient.delete("orders", where: "id = ?", whereArgs: [id]);
  }

  static Future clearOrderHistory() async {
    final dbClient = await db;
    await dbClient.delete("orders", where: "status = ?", whereArgs: ["sent"]);
  }

  // ==========================================
  // MISC (BACKUP LOGS, MESSAGES, PINS)
  // ==========================================
  static Future<int> saveBackupStatus(String date, String status, String issue) async {
    final dbClient = await db;
    return await dbClient.insert(
      "backup",
      {"id": 1, "date": date, "issue": issue, "status": status},
      conflictAlgorithm: ConflictAlgorithm.replace
    );
  }

  static Future<JsonMap?> getBackupStatus() async {
    final dbClient = await db;
    final res = await dbClient.query("backup", where: "id = 1");
    if (res.isNotEmpty) return res.first;
    return null;
  }

  static Future<List<JsonMap>> getAllTransactionsWithCustomers() async {
    final dbClient = await db;
    return await dbClient.rawQuery('''
    SELECT t.id, t.amount, t.date, t.note, c.name as customerName
    FROM transactions t
    LEFT JOIN customers c ON t.customerId = c.id
    ORDER BY t.date DESC
    ''');
  }

  static Future insertMessage(int customerId, String message, String date) async {
    final dbClient = await db;
    await dbClient.insert("messages", {"customerId": customerId, "message": message, "date": date});
  }

  static Future<List<JsonMap>> getMessages(int customerId) async {
    final dbClient = await db;
    return await dbClient.query("messages", where: "customerId = ?", whereArgs: [customerId], orderBy: "id DESC");
  }

  static Future deleteMessage(int id) async {
    final dbClient = await db;
    await dbClient.delete("messages", where: "id = ?", whereArgs: [id]);
  }

  static Future<int> getPinCount() async {
    final dbClient = await db;
    final res = await dbClient.rawQuery("SELECT COUNT(*) FROM pins");
    return Sqflite.firstIntValue(res) ?? 0;
  }

  static Future<bool> isCustomerPinned(int customerId) async {
    final dbClient = await db;
    final res = await dbClient.query("pins", where: "customerId = ?", whereArgs: [customerId]);
    return res.isNotEmpty;
  }

  static Future<bool> pinCustomer(int customerId) async {
    final dbClient = await db;
    int count = await getPinCount();
    if (count >= 3) return false;
    await dbClient.insert("pins", {"customerId": customerId});
    return true;
  }

  static Future unpinCustomer(int customerId) async {
    final dbClient = await db;
    await dbClient.delete("pins", where: "customerId = ?", whereArgs: [customerId]);
  }

  static Future<void> insertPriceAgreement({required int measurementId, required String priceListJson, required String sentMessage}) async {
    final dbClient = await db;
    String now = DateTime.now().toIso8601String();
    await dbClient.insert('price_agreements', {'measurementId': measurementId, 'priceListJson': priceListJson, 'sentMessage': sentMessage, 'createdAt': now});
  }

  static Future<JsonMap?> getPriceAgreement(int measurementId) async {
    final dbClient = await db;
    final List<JsonMap> maps = await dbClient.query('price_agreements', where: 'measurementId = ?', whereArgs: [measurementId], orderBy: 'id DESC', limit: 1);
    if (maps.isNotEmpty) return maps.first;
    return null;
  }

  static Future<void> deletePriceAgreement(int measurementId) async {
    final dbClient = await db;
    await dbClient.delete('price_agreements', where: 'measurementId = ?', whereArgs: [measurementId]);
  }

  static Future<List<String>> getAllTableNames() async {
    final dbClient = await db;
    final res = await dbClient.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'");
    return res.map((e) => e['name'] as String).toList();
  }

  static Future<List<JsonMap>> getTableStructure(String tableName) async {
    final dbClient = await db;
    return await dbClient.rawQuery("PRAGMA table_info($tableName)");
  }

  static Future<dynamic> executeRawQuery(String query) async {
    final dbClient = await db;
    String lowerQuery = query.trim().toLowerCase();
    try {
      if (lowerQuery.startsWith("select") || lowerQuery.startsWith("pragma")) {
        return await dbClient.rawQuery(query);
      } else if (lowerQuery.startsWith("insert")) {
        int id = await dbClient.rawInsert(query);
        return "Success: Inserted row ID $id";
      } else if (lowerQuery.startsWith("update") || lowerQuery.startsWith("delete")) {
        int rows = await dbClient.rawUpdate(query);
        return "Success: $rows rows affected.";
      } else {
        await dbClient.execute(query);
        return "Success: Command executed.";
      }
    } catch (e) {
      return "Error: ${e.toString()}";
    }
  }

  static Future<int> setBackupEnabled(bool enabled) async {
    final dbClient = await db;
    return await dbClient.insert("backup_settings", {"id": 1, "isEnabled": enabled ? 1 : 0}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<bool> isBackupEnabled() async {
    final dbClient = await db;
    final res = await dbClient.query("backup_settings", where: "id = 1");
    if (res.isNotEmpty) return res.first['isEnabled'] == 1;
    return false;
  }

  static Future<void> saveReceiptCalculation(int customerId, String calculationJson) async {
    final dbClient = await db;
    final List<JsonMap> existing = await dbClient.query(
      'receipt_calculations',
      where: 'customerId = ?',
      whereArgs: [customerId],
    );

    if (existing.isEmpty) {
      await dbClient.insert('receipt_calculations', {
        'customerId': customerId,
        'calculationJson': calculationJson,
      });
    } else {
      await dbClient.update(
        'receipt_calculations',
        {'calculationJson': calculationJson},
        where: 'customerId = ?',
        whereArgs: [customerId],
      );
    }
  }

  static Future<String?> getReceiptCalculation(int customerId) async {
    final dbClient = await db;
    final res = await dbClient.query("receipt_calculations", where: "customerId = ?", whereArgs: [customerId]);
    if (res.isNotEmpty) return res.first['calculationJson'] as String?;
    return null;
  }

  static Future<double> getCustomerDue(int customerId) async {
    final dbClient = await db;
    final res = await dbClient.query("customers", columns: ["due"], where: "id = ?", whereArgs: [customerId]);
    if (res.isNotEmpty && res.first['due'] != null) return double.tryParse(res.first['due'].toString()) ?? 0.0;
    return 0.0;
  }

  static Future<int> insertReceiptCalculation(int customerId, String itemsJson) async {
    final dbClient = await db;
    String currentDatetime = DateTime.now().toIso8601String();

    return await dbClient.insert(
      'receipt_calculations',
      {
        'customerId': customerId,
        'calculationJson': itemsJson,
        'datetime': currentDatetime
      }
    );
  }

  static Future<int> updateReceiptCalculation(int id, String itemsJson) async {
    final dbClient = await db;
    String updatedDatetime = DateTime.now().toIso8601String();

    return await dbClient.update(
      'receipt_calculations',
      {
        'calculationJson': itemsJson,
        'datetime': updatedDatetime
      },
      where: 'id = ?',
      whereArgs: [id]
    );
  }

  static Future<List<JsonMap>> getCustomerCalculations(int customerId) async {
    final dbClient = await db;
    return await dbClient.query(
      'receipt_calculations',
      where: 'customerId = ?',
      whereArgs: [customerId],
      orderBy: 'datetime DESC'
    );
  }

  static Future<String?> getSpecificReceiptCalculation(int customerId, String targetBillId) async {
    final dbClient = await db;

    final List<JsonMap> maps = await dbClient.query(
      'receipt_calculations',
      columns: ['calculationJson'],
      where: 'customerId = ? AND id = ?',
      whereArgs: [customerId, int.tryParse(targetBillId)],
    );

    if (maps.isNotEmpty) {
      return maps.first['calculationJson'] as String?;
    }
    return null;
  }

  static Future<void> deleteReceiptCalculation(int id) async {
    final dbClient = await db;
    await dbClient.delete(
      'receipt_calculations',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ==========================================
  // APP SETTINGS (SHOP CUSTOMIZATION)
  // ==========================================
  static Future<JsonMap> getAppSettings() async {
    final dbClient = await db;
    final res = await dbClient.query("app_settings", where: "id = 1");
    if (res.isNotEmpty) {
      final row = res.first;
      return {
        'id': 1,
        'appIcon': row['appIcon']?.toString() ?? '',
        'appLogo': row['appLogo']?.toString() ?? '',
        'appBanner': row['appBanner']?.toString() ?? '',
        'galleryWebLink': row['galleryWebLink']?.toString() ?? '',
        'ownerName': row['ownerName']?.toString() ?? '',
        'ownerPhoto': row['ownerPhoto']?.toString() ?? '',
        'shopName': row['shopName']?.toString() ?? '',
        'shortDescription': row['shortDescription']?.toString() ?? '',
        'shopPhone': row['shopPhone']?.toString() ?? '',
        'shopEmail': row['shopEmail']?.toString() ?? '',
        'shopAddress': row['shopAddress']?.toString() ?? '',
        'shopDescription': row['shopDescription']?.toString() ?? '',
        'websiteLink': row['websiteLink']?.toString() ?? '',
        'externalQrImage': row['externalQrImage']?.toString() ?? '',
        'shopStampImage': row['shopStampImage']?.toString() ?? '',
        'upiId': row['upiId']?.toString() ?? '',
        'gstNumber': row['gstNumber']?.toString() ?? '',
        'socialLink1': row['socialLink1']?.toString() ?? '',
        'socialLink2': row['socialLink2']?.toString() ?? '',
        'updatedAt': row['updatedAt']?.toString() ?? '',
      };
    }
    return {
      'id': 1,
      'appIcon': '',
      'appLogo': '',
      'appBanner': '',
      'galleryWebLink': '',
      'ownerName': '',
      'ownerPhoto': '',
      'shopName': '',
      'shortDescription': '',
      'shopPhone': '',
      'shopEmail': '',
      'shopAddress': '',
      'shopDescription': '',
      'websiteLink': '',
      'externalQrImage': '',
      'shopStampImage': '',
      'upiId': '',
      'gstNumber': '',
      'socialLink1': '',
      'socialLink2': '',
      'updatedAt': '',
    };
  }

  // Merges partial or full updates so existing fields are never wiped accidentally.
  static Future<int> saveAppSettings(JsonMap data) async {
    final dbClient = await db;
    final existing = await getAppSettings();
    String pick(String key) =>
    (data.containsKey(key) ? data[key] : existing[key])?.toString() ?? '';

    final JsonMap row = {
      'id': 1,
      'appIcon': pick('appIcon'),
      'appLogo': pick('appLogo'),
      'appBanner': pick('appBanner'),
      'galleryWebLink': pick('galleryWebLink'),
      'ownerName': pick('ownerName'),
      'ownerPhoto': pick('ownerPhoto'),
      'shopName': pick('shopName'),
      'shortDescription': pick('shortDescription'),
      'shopPhone': pick('shopPhone'),
      'shopEmail': pick('shopEmail'),
      'shopAddress': pick('shopAddress'),
      'shopDescription': pick('shopDescription'),
      'websiteLink': pick('websiteLink'),
      'externalQrImage': pick('externalQrImage'),
      'shopStampImage': pick('shopStampImage'),
      'upiId': pick('upiId'),
      'gstNumber': pick('gstNumber'),
      'socialLink1': pick('socialLink1'),
      'socialLink2': pick('socialLink2'),
      'updatedAt': DateTime.now().toIso8601String(),
    };

    return await dbClient.insert(
      "app_settings",
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<String> getAppSettingValue(String key, {String fallback = ''}) async {
    final settings = await getAppSettings();
    final value = settings[key]?.toString().trim() ?? '';
    return value.isNotEmpty ? value : fallback;
  }
}
