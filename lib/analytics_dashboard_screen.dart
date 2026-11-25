import 'app_language.dart';

import 'dart:async';

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flutter/material.dart';

import 'package:http/http.dart' as http;

import 'nursery_api.dart';

class AnalyticsDashboardScreen extends StatefulWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  State<AnalyticsDashboardScreen> createState() =>
      _AnalyticsDashboardScreenState();
}

class _AnalyticsDashboardScreenState extends State<AnalyticsDashboardScreen> {
  String _translated(String arabic, String english) =>
      AppLanguage.isEnglish.value ? english : arabic;

  static const Color _teal = Color(0xFF496B86);

  static const Color _background = Color(0xFFF7F9FC);

  final TextEditingController _questionController = TextEditingController();

  Map<String, dynamic>? _summary;

  String? _answer;

  String? _summaryError;

  String? _geminiError;

  bool _loading = true;

  bool _asking = false;

  Timer? _refreshTimer;

  DateTime? _lastUpdated;

  String get _baseUrl =>
      InsightFaceConfig.backendUrl.trim().replaceAll(RegExp(r'/+$'), '');

  @override
  void initState() {
    super.initState();

    _loadSummary();

    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_loading) {
        _loadSummary();
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();

    _questionController.dispose();

    super.dispose();
  }

  Future<String> _token() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception(AppLanguage.text('يجب تسجيل الدخول أولًا.'));
    }

    final token = await user.getIdToken();

    if (token == null || token.isEmpty) {
      throw Exception(AppLanguage.text('تعذر الحصول على رمز تسجيل الدخول.'));
    }

    return token;
  }

  Map<String, String> _headers(String token, {bool json = false}) {
    return {
      'Authorization': 'Bearer $token',

      'ngrok-skip-browser-warning': 'true',

      'Accept': 'application/json',

      if (json) 'Content-Type': 'application/json',
    };
  }

  String _responseError(http.Response response) {
    String? detail;

    try {
      final data = jsonDecode(response.body);

      if (data is Map && data['detail'] != null) {
        detail = data['detail'].toString();
      }
    } catch (_) {}

    switch (response.statusCode) {
      case 401:
        return AppLanguage.text(
          'انتهت صلاحية تسجيل الدخول. سجّلي الدخول مجددًا.',
        );

      case 403:
        return AppLanguage.text('هذه الصفحة مخصصة لحساب المدير النشط فقط.');

      case 404:
        return AppLanguage.text('المسار المطلوب غير موجود على السيرفر المتصل.');

      case 429:
        return AppLanguage.text('تم تجاوز الحد المسموح لطلبات Gemini.');

      case 502:
        return detail ?? AppLanguage.text('تعذر الاتصال بخدمة Gemini.');

      case 503:
        return detail ?? AppLanguage.text('الخدمة غير متاحة حاليًا.');

      default:
        return detail ??
            (AppLanguage.isEnglish.value
                ? 'Request failed (${response.statusCode}).'
                : 'فشل الطلب (${response.statusCode}).');
    }
  }

  void _checkBackend() {
    final uri = Uri.tryParse(_baseUrl);

    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw Exception(AppLanguage.text('رابط Backend غير صحيح.'));
    }
  }

  Future<Map<String, dynamic>> _getData(String endpoint) async {
    _checkBackend();

    final token = await _token();

    final response = await http
        .get(Uri.parse('$_baseUrl$endpoint'), headers: _headers(token))
        .timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception(_responseError(response));
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw Exception(AppLanguage.text('استجابة غير صحيحة من السيرفر.'));
    }

    return decoded;
  }

  Future<void> _loadSummary() async {
    if (_loading && _summary != null) return;

    setState(() {
      _loading = true;

      _summaryError = null;
    });

    try {
      final data = await _getData('/analytics/summary');

      if (!mounted) return;

      debugPrint('Analytics backend: $_baseUrl');

      debugPrint('Analytics fields: ${data.keys.toList()}');

      setState(() {
        _summary = data;

        _lastUpdated = DateTime.now();
      });
    } on TimeoutException {
      if (!mounted) return;

      setState(() {
        _summaryError = _translated(
          'تأخر تحديث الإحصائيات أكثر من ٣٠ ثانية. ما زالت آخر بيانات ناجحة معروضة، ويمكنك المحاولة بزر التحديث.',
          'Updating statistics took longer than 30 seconds. The last successful data is still displayed; you can try refreshing.',
        );
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _summaryError = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _askGemini() async {
    final question = _questionController.text.trim();

    if (_asking) return;

    if (question.isEmpty) {
      setState(() {
        _geminiError = AppLanguage.text('اكتبي سؤالك أولًا.');
      });

      return;
    }

    if (question.length > 500) {
      setState(() {
        _geminiError = AppLanguage.text('السؤال يجب ألا يتجاوز 500 حرف.');
      });

      return;
    }

    setState(() {
      _asking = true;

      _answer = null;

      _geminiError = null;
    });

    try {
      _checkBackend();

      final token = await _token();

      final response = await http
          .post(
            Uri.parse('$_baseUrl/analytics/ask'),

            headers: _headers(token, json: true),

            body: jsonEncode({'question': question}),
          )
          .timeout(const Duration(seconds: 90));

      if (response.statusCode != 200) {
        throw Exception(_responseError(response));
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map ||
          decoded['answer'] is! String ||
          (decoded['answer'] as String).trim().isEmpty) {
        throw Exception(AppLanguage.text('لم تصل إجابة صحيحة من Gemini.'));
      }

      if (!mounted) return;

      setState(() {
        _answer = decoded['answer'] as String;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _geminiError = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _asking = false;
        });
      }
    }
  }

  String _number(dynamic value) {
    if (value == null) return '—';

    if (value is num) {
      if (!value.isFinite) return '—';

      if (value == value.roundToDouble()) {
        return value.toInt().toString();
      }

      return value.toStringAsFixed(2);
    }

    return value.toString();
  }

  Widget _metric({
    required String title,

    required dynamic value,

    required IconData icon,

    Color accent = _teal,

    String? suffix,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: const Color(0xFFE9EFF4)),

        boxShadow: [
          BoxShadow(
            color: Color(0x09263B4C),

            blurRadius: 14,

            offset: Offset(0, 5),
          ),
        ],
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        mainAxisAlignment: MainAxisAlignment.spaceBetween,

        children: [
          Container(
            padding: const EdgeInsets.all(9),

            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.09),

              borderRadius: BorderRadius.circular(12),
            ),

            child: Icon(icon, color: accent, size: 23),
          ),

          FittedBox(
            fit: BoxFit.scaleDown,

            alignment: Alignment.centerRight,

            child: Row(
              children: [
                Text(
                  _number(value),

                  style: const TextStyle(
                    fontSize: 28,

                    fontWeight: FontWeight.w800,

                    color: Color(0xFF19332F),
                  ),
                ),

                if (suffix != null) ...[
                  SizedBox(width: 4),

                  Text(
                    suffix,

                    style: const TextStyle(
                      fontSize: 12,

                      color: Color(0xFF637A75),
                    ),
                  ),
                ],
              ],
            ),
          ),

          Text(
            title,

            maxLines: 2,

            overflow: TextOverflow.ellipsis,

            style: const TextStyle(
              fontSize: 12.5,

              fontWeight: FontWeight.w600,

              color: Color(0xFF64788A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),

      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),

            decoration: BoxDecoration(
              color: const Color(0xFFE9EFF4),

              borderRadius: BorderRadius.circular(13),
            ),

            child: Icon(icon, color: _teal, size: 22),
          ),

          SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  title,

                  style: const TextStyle(
                    fontSize: 18,

                    fontWeight: FontWeight.w800,

                    color: Color(0xFF173D36),
                  ),
                ),

                Text(
                  subtitle,

                  style: const TextStyle(
                    fontSize: 12,

                    color: Color(0xFF64788A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 680 ? 4 : 2;

        return GridView.count(
          crossAxisCount: columns,

          shrinkWrap: true,

          physics: const NeverScrollableScrollPhysics(),

          crossAxisSpacing: 10,

          mainAxisSpacing: 10,

          mainAxisExtent: 152,

          children: cards,
        );
      },
    );
  }

  Widget _errorBox(String message) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(14),

      decoration: BoxDecoration(
        color: const Color(0xFFFFF0EF),

        borderRadius: BorderRadius.circular(12),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB94338)),

          SizedBox(width: 10),

          Expanded(
            child: SelectableText(
              message,

              style: const TextStyle(color: Color(0xFF983B32), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _missingFields(
    Map<String, dynamic> summary,

    List<String> requiredFields,
  ) {
    final missing = requiredFields
        .where((key) => !summary.containsKey(key))
        .toList();

    if (missing.isEmpty) {
      return const SizedBox.shrink();
    }

    return _errorBox(
      (AppLanguage.isEnglish.value
          ? 'Some statistics are missing from the current response.\n\nMissing fields:\n${missing.join(', ')}\n\nBackend URL:\n$_baseUrl\n\nReceived fields:\n${summary.keys.join(', ')}\n\nMake sure the server was restarted after the latest change.'
          : 'بعض الإحصائيات غير موجودة في الاستجابة الحالية.\n\nالحقول المفقودة:\n${missing.join(', ')}\n\nعنوان الاتصال:\n$_baseUrl\n\nالحقول المستلمة:\n${summary.keys.join(', ')}\n\nتأكدي أن السيرفر الحالي أُعيد تشغيله بعد آخر تعديل.'),
    );
  }

  Widget _actualPickups(Map<String, dynamic> summary) {
    const requiredFields = [
      'actual_pickup_requests',

      'pending_pickups',

      'approved_pickups',

      'rejected_pickups',
    ];

    if (requiredFields.any((key) => !summary.containsKey(key))) {
      return _missingFields(summary, requiredFields);
    }

    return _grid([
      _metric(
        title: AppLanguage.text('إجمالي طلبات الاستلام'),

        value: summary['actual_pickup_requests'],

        icon: Icons.inventory_2_outlined,
      ),

      _metric(
        title: AppLanguage.text('بانتظار المراجعة'),

        value: summary['pending_pickups'],

        icon: Icons.hourglass_top_rounded,

        accent: const Color(0xFFA17C4C),
      ),

      _metric(
        title: AppLanguage.text('تمت الموافقة'),

        value: summary['approved_pickups'],

        icon: Icons.task_alt_rounded,

        accent: const Color(0xFF4B806F),
      ),

      _metric(
        title: AppLanguage.text('تم الرفض'),

        value: summary['rejected_pickups'],

        icon: Icons.cancel_outlined,

        accent: const Color(0xFFB36C68),
      ),
    ]);
  }

  Widget _analyticsGrid(Map<String, dynamic> summary) {
    const requiredFields = [
      'actual_face_verifications',

      'actual_face_matches',

      'actual_face_rejections',

      'actual_average_response_ms',
    ];

    if (requiredFields.any((key) => !summary.containsKey(key))) {
      return _missingFields(summary, requiredFields);
    }

    final averageMs = summary['actual_average_response_ms'];

    return _grid([
      _metric(
        title: AppLanguage.text('محاولات التحقق بالوجه'),

        value: summary['actual_face_verifications'],

        icon: Icons.face_outlined,
      ),

      _metric(
        title: AppLanguage.text('مطابقات الوجه'),

        value: summary['actual_face_matches'],

        icon: Icons.verified_user_outlined,

        accent: const Color(0xFF4B806F),
      ),

      _metric(
        title: AppLanguage.text('محاولات غير مطابقة أو فاشلة'),

        value: summary['actual_face_rejections'],

        icon: Icons.gpp_bad_outlined,

        accent: const Color(0xFFB36C68),
      ),

      _metric(
        title: AppLanguage.text('متوسط زمن التحقق'),

        value: averageMs ?? AppLanguage.text('لا توجد قياسات بعد'),

        icon: Icons.timer_outlined,

        suffix: averageMs == null ? null : 'ms',
      ),
    ]);
  }

  Widget _securityOverview(Map<String, dynamic> summary) {
    const requiredFields = ['actual_security_alerts', 'rejected_pickups'];

    if (requiredFields.any((key) => !summary.containsKey(key))) {
      return _missingFields(summary, requiredFields);
    }

    return _grid([
      _metric(
        title: AppLanguage.text('أحداث أمنية فعلية مسجلة'),

        value: summary['actual_security_alerts'],

        icon: Icons.shield_outlined,

        accent: const Color(0xFFA17C4C),
      ),

      _metric(
        title: AppLanguage.text('طلبات استلام مرفوضة'),

        value: summary['rejected_pickups'],

        icon: Icons.cancel_outlined,

        accent: const Color(0xFFB36C68),
      ),
    ]);
  }

  void _openGeminiAssistant() {
    showModalBottomSheet<void>(
      context: context,

      isScrollControlled: true,

      backgroundColor: Colors.transparent,

      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,

        child: StatefulBuilder(
          builder: (context, refreshSheet) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),

            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),

              padding: const EdgeInsets.all(22),

              decoration: const BoxDecoration(
                color: Colors.white,

                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),

              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,

                  mainAxisSize: MainAxisSize.min,

                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome, color: _teal),

                        SizedBox(width: 10),

                        Expanded(
                          child: Text(
                            AppLanguage.text('مساعد Gemini الذكي'),

                            style: TextStyle(
                              fontSize: 19,

                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),

                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),

                    Text(
                      AppLanguage.text('اسألي عن إحصاءات الحضانة المسجلة.'),

                      style: TextStyle(color: Color(0xFF64788A)),
                    ),

                    SizedBox(height: 16),

                    Wrap(
                      spacing: 8,

                      runSpacing: 8,

                      children:
                          [
                                AppLanguage.text('لخص حالة طلبات الاستلام'),

                                AppLanguage.text('ما مؤشرات الأمان الحالية؟'),

                                AppLanguage.text(
                                  'كم عدد محاولات التحقق الفاشلة؟',
                                ),
                              ]
                              .map(
                                (q) => ActionChip(
                                  label: Text(q),

                                  onPressed: () {
                                    _questionController.text = q;

                                    refreshSheet(() {});
                                  },
                                ),
                              )
                              .toList(),
                    ),

                    SizedBox(height: 14),

                    TextField(
                      controller: _questionController,

                      maxLines: 3,

                      minLines: 2,

                      maxLength: 500,

                      decoration: InputDecoration(
                        hintText: AppLanguage.text('اكتبي سؤالك هنا...'),

                        border: OutlineInputBorder(),
                      ),
                    ),

                    FilledButton.icon(
                      onPressed: _asking
                          ? null
                          : () async {
                              refreshSheet(() {});

                              await _askGemini();

                              if (context.mounted) refreshSheet(() {});
                            },

                      icon: const Icon(Icons.send_rounded),

                      label: Text(
                        _asking
                            ? AppLanguage.text('جارٍ التحليل...')
                            : AppLanguage.text('إرسال السؤال'),
                      ),
                    ),

                    if (_geminiError != null) ...[
                      SizedBox(height: 12),

                      _errorBox(_geminiError!),
                    ],

                    if (_answer != null) ...[
                      SizedBox(height: 16),

                      Text(
                        AppLanguage.text('إجابة Gemini'),

                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),

                      SizedBox(height: 8),

                      SelectableText(
                        _answer!,

                        style: const TextStyle(height: 1.7),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _liveOperations() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('handover_logs')
          .where('requestSource', isEqualTo: 'parent')
          .snapshots(),

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _errorBox(AppLanguage.text('تعذر تحميل مؤشرات حركة الاستلام'));
        }

        if (!snapshot.hasData) return LinearProgressIndicator();

        final records = snapshot.data!.docs.map((d) => d.data()).toList();

        final now = DateTime.now();
        final dayStart = DateTime(now.year, now.month, now.day);
        final dayEnd = DateTime(now.year, now.month, now.day + 1);
        bool isToday(dynamic value) {
          if (value is! Timestamp) return false;
          final date = value.toDate();
          return !date.isBefore(dayStart) && date.isBefore(dayEnd);
        }
        final todayRecords = records.where((row) =>
            isToday(row['createdAt']) || isToday(row['reviewedAt']) ||
            isToday(row['parentOnWayAt']) || isToday(row['staffDeliveryConfirmedAt']));

        int count(bool Function(Map<String, dynamic>) test) =>
            todayRecords.where(test).length;

        final pending = count((d) => d['status'] == 'pending_review');

        final approved = count((d) => d['status'] == 'approved');

        final active =
            pending +
            approved +
            count((d) => d['status'] == 'awaiting_parent_confirmation');

        final hours = List<int>.filled(24, 0);

        for (final row in records) {
          final t = row['createdAt'];

          if (t is Timestamp) hours[t.toDate().hour]++;
        }

        final peakValue = hours.reduce((a, b) => a > b ? a : b);

        final peak = peakValue == 0
            ? AppLanguage.text('لا توجد بيانات')
            : '${hours.indexOf(peakValue).toString().padLeft(2, '0')}:00';

        return Column(
          children: [
            _grid([

              _metric(
                title: AppLanguage.text('أولياء الأمور في الطريق'),

                value: count(
                  (d) => d['status'] == 'approved' && d['parentOnWay'] == true && isToday(d['parentOnWayAt']),
                ),

                icon: Icons.directions_car_outlined,
              ),

              _metric(
                title: AppLanguage.text('الطلبات النشطة'),

                value: active,

                icon: Icons.pending_actions_outlined,
              ),

              _metric(
                title: AppLanguage.text('حالة الحركة'),

                value: active >= 8
                    ? AppLanguage.text('مزدحم')
                    : active >= 4
                    ? AppLanguage.text('متوسط')
                    : AppLanguage.text('هادئ'),

                icon: Icons.groups_outlined,
              ),
            ]),

            SizedBox(height: 12),

            Card(
              color: Colors.white.withValues(alpha: 0.94),

              child: ListTile(
                leading: const Icon(Icons.access_time_rounded, color: _teal),

                title: Text(AppLanguage.text('ساعة الذروة المسجلة')),

                subtitle: Text(
                  AppLanguage.text('أكثر ساعة سُجلت فيها طلبات تاريخيًا'),
                ),

                trailing: Text(
                  peak,

                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _securityMonitor() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('verification_logs')
          .where('verificationType', isEqualTo: 'parent_pickup')
          .snapshots(),

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _errorBox(AppLanguage.text('تعذر تحميل سجلات مراقبة الأمان'));
        }

        if (!snapshot.hasData) return LinearProgressIndicator();

        final now = DateTime.now();
        final schoolStart = DateTime(now.year, now.month, now.day, 7);
        final schoolEnd = DateTime(now.year, now.month, now.day, 16);

        final counts = <String, int>{};

        var unmatched = 0;

        for (final doc in snapshot.data!.docs) {
          final d = doc.data();

          final t = d['createdAt'];

          final parent = d['parentId'];

          if (d['result'] == 'no_match' &&
              t is Timestamp &&
              parent is String &&
              parent.isNotEmpty &&
              !t.toDate().isBefore(schoolStart) &&
              t.toDate().isBefore(schoolEnd)) {
            counts[parent] = (counts[parent] ?? 0) + 1;

            unmatched++;
          }
        }

        final flagged = counts.entries.where((e) => e.value >= 3).toList();

        return Card(
          color: Colors.white.withValues(alpha: 0.94),

          child: Padding(
            padding: const EdgeInsets.all(16),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Row(
                  children: [
                    const Icon(Icons.shield_outlined, color: _teal),

                    SizedBox(width: 8),

                    Expanded(
                      child: Text(
                        AppLanguage.text(
                          'مراقبة الأمان · اليوم الدراسي (٧ ص – ٤ م)',
                        ),

                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 12),

                Text(
                  (AppLanguage.isEnglish.value
                      ? 'Unmatched attempts: $unmatched'
                      : 'محاولات غير مطابقة: $unmatched'),
                ),

                Text(
                  (AppLanguage.isEnglish.value
                      ? 'Accounts requiring review (3 or more attempts): ${flagged.length}'
                      : 'حسابات تحتاج مراجعة (٣ محاولات أو أكثر): ${flagged.length}'),
                ),

                for (final item in flagged)
                  ListTile(
                    dense: true,

                    leading: const Icon(Icons.warning_amber_rounded),

                    title: Text(
                      (AppLanguage.isEnglish.value
                          ? 'Parent ID: ${item.key}'
                          : 'معرّف ولي الأمر: ${item.key}'),
                    ),

                    subtitle: Text(
                      (AppLanguage.isEnglish.value
                          ? '${item.value} unmatched attempts'
                          : '${item.value} محاولات غير مطابقة'),
                    ),
                  ),

                SizedBox(height: 8),

                Text(
                  _translated(
                    'هذه مؤشرات للمراجعة اليدوية فقط؛ عدم المطابقة لا يثبت انتحال الهوية ولا يمنح تصريح استلام.',
                    'These indicators are for manual review only. A mismatch does not prove impersonation or authorize a pickup.',
                  ),

                  style: TextStyle(fontSize: 12, color: Color(0xFF64788A)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,

      child: Scaffold(
        backgroundColor: _background,

        appBar: AppBar(
          title: Text(AppLanguage.text('مركز المتابعة الذكي')),

          centerTitle: true,

          backgroundColor: _background,

          elevation: 0,

          actions: [
            IconButton(
              onPressed: _loading ? null : _loadSummary,

              tooltip: AppLanguage.text('تحديث الإحصاءات'),

              icon: const Icon(Icons.refresh),
            ),
          ],
        ),

        body: Stack(
          fit: StackFit.expand,

          children: [
            Opacity(
              opacity: 0.15,

              child: Image.asset(
                'assets/images/nursery_background.png',

                fit: BoxFit.cover,

                alignment: Alignment.bottomCenter,
              ),
            ),

            RefreshIndicator(
              onRefresh: _loadSummary,

              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),

                padding: const EdgeInsets.fromLTRB(16, 20, 16, 160),

                children: [
                  Card(
                    color: const Color(0xFFE4E6FF).withValues(alpha: 0.96),

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),

                    child: Padding(
                      padding: const EdgeInsets.all(16),

                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          Row(
                            children: [
                              Icon(Icons.auto_awesome, color: _teal),

                              SizedBox(width: 8),

                              Text(
                                AppLanguage.text('مساعد Gemini الذكي'),

                                style: TextStyle(
                                  fontSize: 18,

                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: 6),

                          Text(
                            AppLanguage.text(
                              'تحليل بيانات الحضانة والإجابة عن استفساراتك',
                            ),
                          ),

                          SizedBox(height: 12),

                          FilledButton.icon(
                            onPressed: _openGeminiAssistant,

                            icon: const Icon(Icons.chat_bubble_outline),

                            label: Text(AppLanguage.text('ابدئي المحادثة')),
                          ),
                        ],
                      ),
                    ),
                  ),

                  SizedBox(height: 14),

                  Container(
                    padding: const EdgeInsets.all(18),

                    decoration: BoxDecoration(
                      color: const Color(0xFF496B86),

                      borderRadius: BorderRadius.circular(22),
                    ),

                    child: Row(
                      children: [
                        const Icon(
                          Icons.insights_rounded,

                          color: Colors.white,

                          size: 36,
                        ),

                        SizedBox(width: 14),

                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,

                            children: [
                              Text(
                                AppLanguage.text('نظرة عامة على الحضانة'),

                                style: TextStyle(
                                  color: Colors.white,

                                  fontSize: 18,

                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              Text(
                                _lastUpdated == null
                                    ? AppLanguage.text(
                                        'جارٍ تحميل أحدث البيانات...',
                                      )
                                    : '${AppLanguage.isEnglish.value ? 'Last updated: ' : 'آخر تحديث: '}'
                                          '${_lastUpdated!.hour.toString().padLeft(2, '0')}:'
                                          '${_lastUpdated!.minute.toString().padLeft(2, '0')}',

                                style: const TextStyle(
                                  color: Color(0xFFEDF2F6),

                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (_loading)
                          SizedBox(
                            width: 18,

                            height: 18,

                            child: CircularProgressIndicator(
                              strokeWidth: 2,

                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ),

                  SizedBox(height: 22),

                  if (_loading && _summary == null)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),

                      child: Center(
                        child: CircularProgressIndicator(color: _teal),
                      ),
                    ),

                  if (_summaryError != null) ...[
                    _errorBox(_summaryError!),

                    SizedBox(height: 12),
                  ],

                  if (_summary != null) ...[
                    _sectionTitle(
                      AppLanguage.text('طلبات الاستلام'),

                      AppLanguage.text('الطلبات المسجلة في Firebase'),

                      Icons.directions_car_outlined,
                    ),

                    _actualPickups(_summary!),

                    SizedBox(height: 24),

                    _sectionTitle(
                      AppLanguage.text('التحقق بالوجه'),

                      AppLanguage.text('محاولات ولي الأمر المسجلة فعليًا'),

                      Icons.analytics_outlined,
                    ),

                    _analyticsGrid(_summary!),

                    SizedBox(height: 24),

                    _sectionTitle(
                      AppLanguage.text('مؤشرات الأمان'),

                      AppLanguage.text('الأحداث المسجلة وقرارات الطلبات'),

                      Icons.security_outlined,
                    ),

                    _securityOverview(_summary!),

                    SizedBox(height: 16),

                    _sectionTitle(
                      AppLanguage.text('حركة الاستلام المباشرة'),

                      AppLanguage.text('حركة الاستلام وأوقات الذروة'),

                      Icons.insights_outlined,
                    ),

                    _liveOperations(),

                    SizedBox(height: 24),

                    _sectionTitle(
                      AppLanguage.text('حارس الاستلام الذكي'),

                      AppLanguage.text('متابعة محاولات التحقق المتكررة'),

                      Icons.shield_outlined,
                    ),

                    _securityMonitor(),

                    SizedBox(height: 16),

                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
