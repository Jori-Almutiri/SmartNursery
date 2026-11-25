import 'app_language.dart';
import 'nursery_notification_center.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'auth_service.dart';
import 'login_screen.dart';
import 'parent_dashboard_screen.dart';
import 'admin_dashboard_screen.dart';
import 'parent_face_enrollment_screen.dart';
import 'nursery_api.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  runApp(const SmartNurseryApp());
}

class SmartNurseryApp extends StatefulWidget {
  const SmartNurseryApp({super.key});

  @override
  State<SmartNurseryApp> createState() => _SmartNurseryAppState();
}

class _SmartNurseryAppState extends State<SmartNurseryApp> {
  Locale _locale = const Locale('ar');

  @override
  void initState() {
    super.initState();
    AppLanguage.isEnglish.addListener(_languageChanged);
    _loadLocale();
  }

  Future<void> _loadLocale() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('nursery_language');
    if (!mounted) return;
    setState(() => _locale = Locale(code == 'en' ? 'en' : 'ar'));
    AppLanguage.isEnglish.value = code == 'en';
  }

  void _languageChanged() {
    final code = AppLanguage.isEnglish.value ? 'en' : 'ar';
    if (mounted && _locale.languageCode != code) {
      setState(() => _locale = Locale(code));
    }
    SharedPreferences.getInstance().then((prefs) => prefs.setString('nursery_language', code));
  }

  @override
  void dispose() {
    AppLanguage.isEnglish.removeListener(_languageChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = _locale.languageCode == 'ar';
    return MaterialApp(
      locale: _locale,
      supportedLocales: [Locale('ar'), Locale('en')],
      localizationsDelegates: [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      builder: (context, child) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      debugShowCheckedModeBanner: false,
      title: isArabic ? AppLanguage.text('الحضانة الذكية') : 'Smart Nursery',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: NurseryBrand.blue),
        scaffoldBackgroundColor: NurseryBrand.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F9FC),
          foregroundColor: Color(0xFF263B4C),
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: NurseryBrand.blue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Future<bool>? _faceStatus;
  String? _faceUid;

  Future<Map<String, dynamic>?>? _userDataFuture;
  String? _userDataUid;

  Future<Map<String, dynamic>?> _userDataFor(String uid) {
    if (_userDataUid != uid || _userDataFuture == null) {
      _userDataUid = uid;
      _userDataFuture = AuthService().getCurrentUserData();
    }

    return _userDataFuture!;
  }

  Future<bool> _statusFor(String uid) {
    if (_faceUid != uid || _faceStatus == null) {
      _faceUid = uid;
      _faceStatus = ParentFaceService.isEnrolled();
    }

    return _faceStatus!;
  }

  void _retryFaceStatus() {
    setState(() {
      _faceStatus = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = authSnapshot.data;

        if (user == null) {
          return LoginScreen(onLoginSuccess: () {});
        }

        return FutureBuilder<Map<String, dynamic>?>(
          key: ValueKey(user.uid),
          future: _userDataFor(user.uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (snapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Text(
                    '${Localizations.localeOf(context).languageCode == 'ar' ? AppLanguage.text('تعذر تحميل الحساب') : 'Unable to load account'}:\n${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final data = snapshot.data;

            if (!AuthService.isAuthorizedUser(data)) {
              WidgetsBinding.instance.addPostFrameCallback((_) async {
                if (FirebaseAuth.instance.currentUser?.uid == user.uid) {
                  await AuthService().logout();
                }
              });

              return Scaffold(
                body: Center(child: Text(Localizations.localeOf(context).languageCode == 'ar' ? AppLanguage.text('الحساب غير مفعل') : 'Account inactive')),
              );
            }

            switch (data!['role']) {
              case 'parent':
                return FutureBuilder<bool>(
                  future: _statusFor(user.uid),
                  builder: (context, faceSnapshot) {
                    if (faceSnapshot.connectionState != ConnectionState.done) {
                      return Scaffold(
                        body: Center(child: CircularProgressIndicator()),
                      );
                    }

                    if (faceSnapshot.hasError) {
                      return Scaffold(
                        body: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${Localizations.localeOf(context).languageCode == 'ar' ? AppLanguage.text('تعذر التحقق من تسجيل الوجه') : 'Unable to check face enrollment'}:\n'
                                  '${faceSnapshot.error}',
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: 16),
                                FilledButton(
                                  onPressed: _retryFaceStatus,
                                  child: Text(Localizations.localeOf(context).languageCode == 'ar' ? AppLanguage.text('إعادة المحاولة') : 'Retry'),
                                ),
                                TextButton(
                                  onPressed: () => AuthService().logout(),
                                  child: Text(Localizations.localeOf(context).languageCode == 'ar' ? AppLanguage.text('تسجيل الخروج') : 'Sign out'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    if (faceSnapshot.data == true) {
                      return const NurseryDeviceRegistration(isAdmin: false, child: ParentDashboardScreen());
                    }

                    return ParentFaceEnrollmentScreen(
                      onEnrollmentComplete: _retryFaceStatus,
                    );
                  },
                );

              case 'admin':
                return const NurseryDeviceRegistration(isAdmin: true, child: AdminDashboardScreen());

              default:
                return Scaffold(
                  body: Center(child: Text(Localizations.localeOf(context).languageCode == 'ar' ? AppLanguage.text('نوع الحساب غير معروف') : 'Unknown account type')),
                );
            }
          },
        );
      },
    );
  }
}
