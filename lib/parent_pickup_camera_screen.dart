import 'app_language.dart';

import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'nursery_api.dart';

class ParentPickupCameraScreen extends StatefulWidget {
  const ParentPickupCameraScreen({
    super.key,
    required this.childId,
    required this.childName,
  });

  final String childId;
  final String childName;

  @override
  State<ParentPickupCameraScreen> createState() =>
      _ParentPickupCameraScreenState();
}

class _ParentPickupCameraScreenState extends State<ParentPickupCameraScreen>
    with WidgetsBindingObserver {
  String _tr(String arabic, String english) =>
      AppLanguage.isEnglish.value ? english : arabic;

  static const Color mainColor = Color(0xFF496B86);

  CameraController? _camera;

  bool _loading = true;
  bool _sending = false;
  bool _completed = false;

  String? _error;
  double? _score;
  double? _threshold;

  int _cameraGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cameraGeneration++;

      final oldCamera = _camera;
      _camera = null;

      if (oldCamera != null) {
        oldCamera.dispose();
      }

      if (mounted && !_sending && !_completed) {
        setState(() {
          _loading = true;
        });
      }
    } else if (state == AppLifecycleState.resumed &&
        !_sending &&
        !_completed &&
        _camera == null) {
      _startCamera();
    }
  }

  Future<void> _startCamera() async {
    final generation = ++_cameraGeneration;
    CameraController? controller;

    if (mounted) {
      setState(() {
        _loading = true;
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
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();

      if (!mounted || generation != _cameraGeneration) {
        await controller.dispose();
        return;
      }

      final oldCamera = _camera;

      setState(() {
        _camera = controller;
        _loading = false;
        _error = null;
      });

      if (oldCamera != null) {
        await oldCamera.dispose();
      }
    } catch (e) {
      if (controller != null) {
        await controller.dispose();
      }

      if (mounted && generation == _cameraGeneration) {
        setState(() {
          _loading = false;
          _error = _tr('تعذر تشغيل الكاميرا: $e', 'Unable to start the camera: $e');
        });
      }
    }
  }

  String _serverError(
    int statusCode,
    String responseBody,
    Map<String, dynamic> decoded,
  ) {
    final detail = decoded['detail'];

    String message;

    if (detail is String && detail.trim().isNotEmpty) {
      message = detail;
    } else if (detail != null) {
      message = detail.toString();
    } else if (responseBody.trim().isNotEmpty) {
      message = responseBody.trim();
    } else {
      message = _tr('لم يرسل السيرفر تفاصيل الخطأ', 'The server did not provide error details');
    }

    if (statusCode == 404) {
      return _tr('خطأ 404: لم يتم العثور على المسار المطلوب في السيرفر، أو لم يتم العثور على سجل الطفل.\nتفاصيل السيرفر: $message', 'Error 404: Server endpoint or child record not found.\nServer details: $message');
    }

    if (statusCode == 401) {
      return _tr('انتهت صلاحية تسجيل الدخول أو رمز التحقق. سجلي الدخول مرة أخرى.\n$message', 'Your session or verification token has expired. Please sign in again.\n$message');
    }

    if (statusCode == 403) {
      return _tr('ليس لديك صلاحية تنفيذ الطلب، أو أن حساب ولي الأمر أو الطفل غير مفعل.\n$message', 'You are not authorized, or the parent or child account is inactive.\n$message');
    }

    if (statusCode == 409) {
      return _tr('يوجد طلب استلام سابق لم تتم تسويته، أو أن العملية مكررة.\n$message', 'A previous pickup request is unresolved, or this is a duplicate request.\n$message');
    }

    if (statusCode == 413) {
      return _tr('حجم الصورة أكبر من الحد المسموح.\n$message', 'The image exceeds the allowed size.\n$message');
    }

    if (statusCode == 415) {
      return _tr('صيغة الصورة غير مدعومة.\n$message', 'Unsupported image format.\n$message');
    }

    if (statusCode == 422) {
      return _tr('تعذر التحقق من الوجه. تأكدي من وضوح الصورة ووجود وجه واحد فقط، وأن الوجه مسجل مسبقًا.\n$message', 'Face verification failed. Ensure the image is clear, contains one face, and the face is enrolled.\n$message');
    }

    if (statusCode >= 500) {
      return _tr('حدث خطأ في خادم التحقق (رمز $statusCode).\n$message', 'Verification server error (code $statusCode).\n$message');
    }

    return _tr('خطأ $statusCode: $message', 'Error $statusCode: $message');
  }

  Future<void> _verifyAndSend() async {
    final camera = _camera;

    if (_sending ||
        _completed ||
        camera == null ||
        !camera.value.isInitialized ||
        camera.value.isTakingPicture) {
      return;
    }

    if (!InsightFaceConfig.isConfigured) {
      setState(() {
        _error =
            _tr('خادم التحقق غير مهيأ. راجعي إعدادات nursery_api.dart', 'Verification server is not configured. Check nursery_api.dart settings.');
      });
      return;
    }

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      setState(() {
        _error = AppLanguage.text('يجب تسجيل الدخول أولًا');
      });
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
      _score = null;
      _threshold = null;
    });

    XFile? picture;

    try {
      
      picture = await camera.takePicture();

      final token = await user.getIdToken();

      if (token == null || token.isEmpty) {
        throw StateError(_tr('تعذر الحصول على رمز تسجيل الدخول', 'Unable to obtain sign-in token'));
      }

      final baseUrl = InsightFaceConfig.backendUrl.trim().replaceAll(
        RegExp(r'/+$'),
        '',
      );

      final uri = Uri.parse('$baseUrl/parent/request-pickup');

      final request = http.MultipartRequest('POST', uri);

      request.headers['Authorization'] = 'Bearer $token';
      request.headers['Accept'] = 'application/json';

      request.fields['child_id'] = widget.childId;
      request.fields['pickup_delay_minutes'] =
          '0'; // Arrival is selected from the dashboard.

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          picture.path,
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 90),
      );

      final response = await http.Response.fromStream(streamedResponse)
          .timeout(const Duration(seconds: 30));

      Map<String, dynamic> decoded = {};

      try {
        final body = jsonDecode(response.body);

        if (body is Map<String, dynamic>) {
          decoded = body;
        }
      } catch (_) {
        
      }

      if (response.statusCode != 200) {
        throw StateError(
          _serverError(response.statusCode, response.body, decoded),
        );
      }

      if (decoded.isEmpty) {
        throw StateError(_tr('استجابة السيرفر غير صحيحة أو ليست بصيغة JSON.', 'Invalid server response or non-JSON response.'));
      }

      final score = (decoded['best_score'] as num?)?.toDouble();
      final threshold = (decoded['threshold'] as num?)?.toDouble();

      final success = decoded['success'] == true;
      final verified = decoded['verified'] == true;
      final requestId = decoded['request_id'];
      final requestCreated =
          requestId is String &&
          requestId.trim().isNotEmpty &&
          decoded['status'] == 'pending_review';

      if (success && verified && !requestCreated) {
        throw StateError(_tr('لم يؤكد السيرفر إنشاء طلب الاستلام.', 'The server did not confirm pickup request creation.'));
      }

      if (!mounted) return;

      setState(() {
        _score = score;
        _threshold = threshold;
        _completed = success && verified && requestCreated;

        if (!_completed) {
          _error =
              _tr('الوجه لا يطابق الوجه المسجل لولي الأمر. يرجى إعادة التصوير بإضاءة واضحة.', 'The face does not match the enrolled parent. Please retake the photo in good lighting.');
        } else {
          _error = null;
        }
      });
    } on SocketException {
      if (mounted) {
        setState(() {
          _error =
              _tr('تعذر الاتصال بخادم التحقق. تأكدي من تشغيل السيرفر وصحة عنوانه واتصال الجهاز بالشبكة.', 'Unable to connect to the verification server. Check the server, its address, and your network connection.');
        });
      }
    } on http.ClientException catch (e) {
      if (mounted) {
        setState(() {
          _error = _tr('مشكلة في الاتصال بالسيرفر: ${e.message}', 'Server connection problem: ${e.message}');
        });
      }
    } catch (e) {
      if (mounted) {
        var message = e.toString();

        if (message.startsWith('Bad state: ')) {
          message = message.substring('Bad state: '.length);
        }

        setState(() {
          _error = _tr('تعذر التحقق: $message', 'Verification failed: $message');
        });
      }
    } finally {
      
      if (picture != null) {
        try {
          final file = File(picture.path);

          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {
          
        }
      }

      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _cameraGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          title: Text(AppLanguage.text('التحقق وطلب الاستلام')),
          backgroundColor: mainColor,
          foregroundColor: Colors.white,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                _tr('الطفل: ${widget.childName}', 'Child: ${widget.childName}'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),

              SizedBox(height: 12),

              Text(
                AppLanguage.text('وجَه وجهك نحو الكاميرا الأمامية'),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: 20),

              SizedBox(height: 20),

              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  height: 340,
                  color: Colors.black,
                  child: _loading
                      ? Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : _camera != null && _camera!.value.isInitialized
                      ? CameraPreview(_camera!)
                      : Center(
                          child: Icon(
                            Icons.camera_alt_outlined,
                            color: Colors.white,
                            size: 60,
                          ),
                        ),
                ),
              ),

              SizedBox(height: 20),

              if (_score != null) ...[
                Text(
                  _tr('درجة التشابه: ${(_score! * 100).toStringAsFixed(1)} من 100', 'Similarity score: ${(_score! * 100).toStringAsFixed(1)} out of 100'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                SizedBox(height: 8),
              ],

              if (_threshold != null) ...[
                Text(
                  _tr('حد المطابقة المطلوب: ${(_threshold! * 100).toStringAsFixed(1)}', 'Required match threshold: ${(_threshold! * 100).toStringAsFixed(1)}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),

                SizedBox(height: 12),
              ],

              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontSize: 14),
                  ),
                ),

              if (_completed) ...[
                const Icon(Icons.check_circle, color: Colors.green, size: 60),

                SizedBox(height: 12),

                Text(
                  _tr('تم التحقق من الوجه وإرسال طلب الاستلام إلى الإدارة بنجاح', 'Face verified and pickup request sent to administration successfully'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.green,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                SizedBox(height: 16),

                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: mainColor,
                    padding: const EdgeInsets.all(15),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: Text(_tr('العودة لبوابة ولي الأمر', 'Return to parent portal')),
                ),
              ] else ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: mainColor,
                    padding: const EdgeInsets.all(15),
                  ),
                  onPressed: _loading || _sending || _camera == null
                      ? null
                      : _verifyAndSend,
                  icon: _sending
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.camera_alt),

                  label: Text(
                    _sending
                        ? _tr('جارٍ التحقق وإرسال الطلب...', 'Verifying and sending request...')
                        : _tr('تصوير الوجه وإرسال طلب الاستلام', 'Capture face and send pickup request'),
                  ),
                ),
              ],

              SizedBox(height: 16),

              Text(
                _tr('يتم تصوير الوجه والتحقق منه مع كل طلب جديد. المطابقة لا تعني الموافقة على تسليم الطفل. يجب انتظار مراجعة الإدارة والتحقق من الهوية والصلاحية.', 'Your face is captured and verified for every new request. A match does not authorize child handover. Wait for administration review and identity and authorization checks.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
