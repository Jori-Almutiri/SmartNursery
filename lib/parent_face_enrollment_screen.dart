import 'app_language.dart';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'nursery_api.dart';

class ParentFaceEnrollmentScreen extends StatefulWidget {
  const ParentFaceEnrollmentScreen({super.key, this.onEnrollmentComplete});

  final VoidCallback? onEnrollmentComplete;

  @override
  State<ParentFaceEnrollmentScreen> createState() =>
      _ParentFaceEnrollmentScreenState();
}

class _ParentFaceEnrollmentScreenState
    extends State<ParentFaceEnrollmentScreen> {
  static const Color mainColor = Color(0xFF496B86);
  CameraController? _camera;
  bool _busy = false;
  bool _loadingCamera = true;
  bool _consent = false;
  bool _enrolled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCamera();
  }

  Future<void> _startCamera() async {
    CameraController? controller;
    if (mounted) {
      setState(() {
        _loadingCamera = true;
        _error = null;
      });
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw StateError(AppLanguage.text('لا توجد كاميرا متاحة'));
      }

      final selected = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      final oldCamera = _camera;
      setState(() {
        _camera = controller;
        _loadingCamera = false;
      });
      await oldCamera?.dispose();
    } catch (e) {
      await controller?.dispose();
      if (mounted) {
        setState(() {
          _loadingCamera = false;
          _error = 'تعذر تشغيل الكاميرا: $e';
        });
      }
    }
  }

  Future<void> _showEnrollmentSuccess() async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Directionality(
        textDirection: AppLanguage.isEnglish.value ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 30, 24, 12),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppLanguage.text('تم تسجيل صورة الوجه بنجاح'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 20),
              const CircleAvatar(
                radius: 34,
                backgroundColor: Color(0xFF4B806F),
                child: Icon(Icons.check, color: Colors.white, size: 45),
              ),
              SizedBox(height: 20),
              Text(
                AppLanguage.text('تم حفظ بصمة وجهك بنجاح في الحضانة الذكية.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15),
              ),
              SizedBox(height: 12),
              Text(AppLanguage.text('تسجيل الوجه لا يُغني عن التحقق من الهوية '
                'والصلاحية عند استلام الطفل.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: mainColor,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    widget.onEnrollmentComplete?.call();
                  },
                  icon: const Icon(Icons.arrow_back),
                  label: Text(AppLanguage.text('متابعة إلى بوابة ولي الأمر')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _enroll() async {
    final camera = _camera;
    if (_busy ||
        _enrolled ||
        !_consent ||
        camera == null ||
        !camera.value.isInitialized) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _error = AppLanguage.text('يجب تسجيل الدخول أولًا'));
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    XFile? picture;
    try {
      picture = await camera.takePicture();
      final token = await user.getIdToken();
      final baseUrl = InsightFaceConfig.backendUrl.replaceFirst(
        RegExp(r'/$'),
        '',
      );
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/parent/enroll-face'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['consent'] = 'true';
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          picture.path,
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
      );
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        String message = response.body;
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            message = (decoded['detail'] ?? message).toString();
          }
        } catch (_) {}
        throw StateError(message);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['success'] != true ||
          decoded['enrolled'] != true) {
        throw StateError('لم يؤكد السيرفر اكتمال تسجيل الوجه');
      }

      if (!mounted) return;
      setState(() => _enrolled = true);
      await _showEnrollmentSuccess();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تسجيل الوجه: $e');
      }
    } finally {
      if (picture != null) {
        try {
          await File(picture.path).delete();
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _camera?.value.isInitialized == true;

    return Directionality(
      textDirection: AppLanguage.isEnglish.value ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(AppLanguage.text('تسجيل وجه ولي الأمر')),
          automaticallyImplyLeading: false,
          backgroundColor: mainColor,
          foregroundColor: Colors.white,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(AppLanguage.text('سجّل وجهك أولًا لفتح خدمات ولي الأمر. '
                  'لا تُحفظ الصورة الأصلية في Firebase Storage.'),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 14),
                Expanded(
                  child: Center(
                    child: _loadingCamera
                        ? CircularProgressIndicator()
                        : ready
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: AspectRatio(
                              aspectRatio: _camera!.value.aspectRatio,
                              child: CameraPreview(_camera!),
                            ),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.camera_alt_outlined, size: 72),
                              SizedBox(height: 12),
                              FilledButton(
                                onPressed: _startCamera,
                                child: Text(AppLanguage.text('إعادة تشغيل الكاميرا')),
                              ),
                            ],
                          ),
                  ),
                ),
                CheckboxListTile(
                  value: _consent,
                  onChanged: _busy || _enrolled
                      ? null
                      : (value) => setState(() => _consent = value ?? false),
                  title: Text(AppLanguage.text('أوافق على معالجة بصمة وجهي الحيوية '
                    'لغرض التسجيل والتحقق من الهوية.'),
                  ),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: mainColor),
                    onPressed: ready && _consent && !_busy && !_enrolled
                        ? _enroll
                        : null,
                    icon: const Icon(Icons.face),
                    label: Text(
                      _busy ? AppLanguage.text('جارٍ التسجيل...') : AppLanguage.text('تسجيل الوجه وفتح الخدمات'),
                    ),
                  ),
                ),
                if (_enrolled)
                  TextButton(
                    onPressed: _showEnrollmentSuccess,
                    child: Text(AppLanguage.text('عرض تأكيد التسجيل')),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => FirebaseAuth.instance.signOut(),
                  child: Text(AppLanguage.text('تسجيل الخروج')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
