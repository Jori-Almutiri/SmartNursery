import 'app_language.dart';
import 'package:flutter/material.dart';

import 'auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onLoginSuccess});

  final VoidCallback onLoginSuccess;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _auth = AuthService();

  final _email = TextEditingController();
  final _password = TextEditingController();

  String _role = 'parent';
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await _auth.login(
        email: _email.text,
        password: _password.text,
        selectedRole: _role,
      );

      if (mounted) {
        widget.onLoginSuccess();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppLanguage.isEnglish,
      builder: (context, english, _) => Directionality(
      textDirection: english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: NurseryBrand.background,
        appBar: AppBar(
          title: Text(AppLanguage.text('الحضانة الذكية'),
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: NurseryBrand.blue,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      NurseryBrand.logo(size: 126),

                      SizedBox(height: 16),

                      Text(AppLanguage.text('تسجيل الدخول'),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF263B4C),
                        ),
                      ),

                      SizedBox(height: 8),

                      Text(AppLanguage.text('مرحبًا بك في الحضانة الذكية'),
                        style: TextStyle(color: Colors.black54, fontSize: 14),
                      ),

                      SizedBox(height: 20),
                      Text(AppLanguage.text('اللغة'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(value: false, label: Text('العربية')),
                          ButtonSegment<bool>(value: true, label: Text('English')),
                        ],
                        selected: {english},
                        onSelectionChanged: (selection) {
                          AppLanguage.isEnglish.value = selection.first;
                        },
                      ),

                      SizedBox(height: 25),

                      SegmentedButton<String>(
                        segments: [
                          ButtonSegment(
                            value: 'parent',
                            label: Text(AppLanguage.text('ولي الأمر')),
                            icon: Icon(Icons.person_outline),
                          ),
                          ButtonSegment(
                            value: 'admin',
                            label: Text(AppLanguage.text('الإدارة')),
                            icon: Icon(Icons.admin_panel_settings_outlined),
                          ),
                        ],
                        selected: {_role},
                        onSelectionChanged: _busy
                            ? null
                            : (selection) {
                                setState(() {
                                  _role = selection.first;
                                });
                              },
                      ),

                      SizedBox(height: 24),

                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: AppLanguage.text('البريد الإلكتروني'),
                          prefixIcon: const Icon(Icons.email_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),

                      SizedBox(height: 15),

                      TextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: _hidden,
                        onSubmitted: (_) {
                          if (!_busy) _login();
                        },
                        decoration: InputDecoration(
                          labelText: AppLanguage.text('كلمة المرور'),
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _hidden ? Icons.visibility : Icons.visibility_off,
                            ),
                            onPressed: () {
                              setState(() {
                                _hidden = !_hidden;
                              });
                            },
                          ),
                        ),
                      ),

                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 15),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 13,
                            ),
                          ),
                        ),

                      SizedBox(height: 24),

                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: _busy ? null : _login,
                          style: FilledButton.styleFrom(
                            backgroundColor: NurseryBrand.blue,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _busy
                              ? SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(AppLanguage.text('دخول'),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.lock_outline,
                            size: 17,
                            color: Colors.black54,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              english
                                  ? 'To ensure children’s safety and data privacy, please contact the nursery administration to create a new account.'
                                  : 'للحفاظ على أمان أطفالنا وخصوصية بياناتهم، يُرجى التواصل مع إدارة الحضانة لإنشاء حساب جديد.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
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
