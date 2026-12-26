import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_links/app_links.dart';

// Import your pages
import 'pages/home_page.dart';
import 'pages/customers_page.dart';
import 'pages/expenses_page.dart';
import 'pages/measurement_page.dart';
import 'pages/splash_screen.dart';
import 'pages/payment_page.dart';
import 'pages/role_selection_page.dart';
import 'pages/member_home_page.dart';

import 'app_updater.dart';
import 'utils/due_reminder_service.dart';

// 1. Define a Global Navigator Key
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DueReminderService.initialize(navigatorKey: navigatorKey);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Customer App",
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.deepOrange,
        scaffoldBackgroundColor: Colors.grey[100],
      ),
      home: SplashScreen(),
      routes: {
        '/payment': (context) => const PaymentPage(),
      },
    );
  }
}

class MainScreen extends StatefulWidget {
  final bool skipRoleCheck;

  const MainScreen({Key? key, this.skipRoleCheck = false}) : super(key: key);

  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int index = 0;
  late AppLinks _appLinks;
  DateTime? currentBackPressTime;

  bool _isCheckingRole = true;
  String _savedRole = '';

  final List<Widget> pages = [
    const HomePage(),
    CustomersPage(),
    MeasurementPage(),
    ExpensesPage(),
  ];

  @override
  void initState() {
    super.initState();
    _initDeepLinks();
    WidgetsBinding.instance.addObserver(this);
    _checkRoleAndInit();
  }

  Future<void> _checkRoleAndInit() async {
    final String role = widget.skipRoleCheck
    ? RoleAuthHelper.roleOwner
    : await RoleAuthHelper.getSavedRole();

    if (!mounted) return;
    setState(() {
      _savedRole = role;
      _isCheckingRole = false;
    });

    if (role == RoleAuthHelper.roleOwner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppUpdater.checkForUpdate(context);
        DueReminderService.openPendingIfNeeded();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _initDeepLinks() {
    _appLinks = AppLinks();

    _appLinks.uriLinkStream.listen((uri) {
      _handleNavigation(uri);
    });

    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleNavigation(uri);
    });
  }

  void _handleNavigation(Uri uri) {
    if (uri.path == '/admin' || uri.path == '/site/admin') {
      navigatorKey.currentState?.pushNamed('/admin');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingRole) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: Colors.deepOrange),
        ),
      );
    }

    // Reloading in Member mode opens MemberMainScreen directly
    if (_savedRole == RoleAuthHelper.roleMember) {
      return const MemberMainScreen();
    }

    // First launch (no role saved yet) opens RoleSelectionPage
    if (_savedRole != RoleAuthHelper.roleOwner) {
      return const RoleSelectionPage();
    }

    // Owner mode -> Normal 4-tab app
    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) {
        if (didPop) return;

        DateTime now = DateTime.now();
        if (currentBackPressTime == null ||
          now.difference(currentBackPressTime!) >
          const Duration(seconds: 2)) {
          currentBackPressTime = now;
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
        body: pages[index],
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
            currentIndex: index,
            elevation: 0,
            backgroundColor: Colors.white,
            selectedItemColor: Colors.deepOrange,
            unselectedItemColor: Colors.grey,
            selectedFontSize: 18.0,
            unselectedFontSize: 16.0,
            type: BottomNavigationBarType.fixed,
            onTap: (i) => setState(() => index = i),
            items: [
              _buildNavItem('assets/images/home.png', 'হোম'),
              _buildNavItem('assets/images/hisab.png', 'হিসাব'),
              _buildNavItem('assets/images/maf.png', 'মাপ'),
              _buildNavItem('assets/images/khoroch.png', 'খরচ'),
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
