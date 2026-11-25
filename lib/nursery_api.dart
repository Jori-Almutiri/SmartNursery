import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;



class NurseryApi {
  static Future<void> post(String path, {Map<String, String>? fields, bool asForm = false}) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('يجب تسجيل الدخول');
    }

    final token = await user.getIdToken();

    final baseUrl = InsightFaceConfig.backendUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );

    final url = Uri.parse('$baseUrl$path');

    final response = await http.post(
      url,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': asForm ? 'application/x-www-form-urlencoded' : 'application/json',
        'Accept': 'application/json',
        'ngrok-skip-browser-warning': 'true',
      },
      body: asForm ? (fields ?? <String, String>{}) : jsonEncode(fields ?? <String, String>{}),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = response.body;

      try {
        final decoded = jsonDecode(response.body);

        if (decoded is Map && decoded['detail'] != null) {
          detail = decoded['detail'].toString();
        }
      } catch (_) {}

      throw StateError('تعذر إكمال العملية (${response.statusCode}): $detail');
    }
  }
}

class InsightFaceConfig {
  InsightFaceConfig._();

  static const String backendUrl = String.fromEnvironment(
    'INSIGHTFACE_BACKEND_URL',
    defaultValue: 'http://10.0.2.2:8001',
  );

  static bool get isConfigured {
    final uri = Uri.tryParse(backendUrl);

    return uri != null &&
        uri.host.isNotEmpty &&
        (uri.scheme == 'https' ||
            (uri.scheme == 'http' && uri.host == '10.0.2.2'));
  }
}

class ParentFaceService {
  static Future<bool> isEnrolled() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('يجب تسجيل الدخول');
    }

    final token = await user.getIdToken();

    final response = await http
        .get(
          Uri.parse('${InsightFaceConfig.backendUrl}/parent/face-status'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw StateError('تعذر التحقق من تسجيل الوجه (${response.statusCode})');
    }

    final data = jsonDecode(response.body);

    return data['enrolled'] == true;
  }
}
