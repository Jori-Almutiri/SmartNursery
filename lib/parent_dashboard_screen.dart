import 'app_language.dart';
import 'nursery_api.dart';
import 'nursery_notification_center.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'parent_pickup_camera_screen.dart';

// =====================================================

// =====================================================

// Translate display text only; Firestore values and API routes stay unchanged.
String _parentTr(String arabic, String english) =>
    AppLanguage.isEnglish.value ? english : arabic;

class ParentColors {
  static const primary = Color(0xFF496B86);
  static const background = Color(0xFFF7F9FC);
  static const dark = Color(0xFF263B4C);
  static const muted = Color(0xFF64788A);
  static const border = Color(0xFFE5EBF0);
  static const soft = Color(0xFFEDF2F6);
  static const success = Color(0xFF37775B);
  static const warning = Color(0xFF9A762F);
  static const danger = Color(0xFFA34D4D);
}

// =====================================================

// =====================================================

class ParentDashboardScreen extends StatefulWidget {
  const ParentDashboardScreen({super.key});

  @override
  State<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends State<ParentDashboardScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  late Future<_ParentData> _parentFuture;

  bool _checkingPickup = false;
  String? _updatingRequestId;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _parentFuture = _loadParent();
  }

  Future<void> _refreshPage() async {
    setState(_refresh);

    try {
      await _parentFuture;
    } catch (_) {
      // FutureBuilder displays errors.
    }
  }

  Future<_ParentData> _loadParent() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      throw StateError(
        _parentTr('يجب تسجيل الدخول أولًا', 'You must log in first'),
      );
    }

    final userDoc = await db.collection('users').doc(uid).get();

    final user = userDoc.data();

    if (user == null ||
        user['role'] != 'parent' ||
        user['status'] != 'active') {
      throw StateError(
        _parentTr('حساب ولي الأمر غير مفعل', 'Parent account is not active'),
      );
    }

    final parentId = user['parentId']?.toString();

    if (parentId == null || parentId.isEmpty) {
      throw StateError(
        _parentTr('لا يوجد ربط مع سجل ولي الأمر', 'No linked parent record'),
      );
    }

    final parentDoc = await db.collection('parents').doc(parentId).get();

    if (!parentDoc.exists || parentDoc.data()?['status'] != 'active') {
      throw StateError(
        _parentTr('سجل ولي الأمر غير نشط', 'Parent record is inactive'),
      );
    }

    final childrenSnapshot = await db
        .collection('children')
        .where('parentId', isEqualTo: parentId)
        .get();

    final children = childrenSnapshot.docs
        .where((doc) => doc.data()['status'] == 'active')
        .toList();

    final info = parentDoc.data() ?? {};

    final name =
        (info['fullName'] ??
                info['name'] ??
                user['fullName'] ??
                user['name'] ??
                _parentTr('ولي الأمر', 'Parent'))
            .toString();

    return _ParentData(parentId: parentId, name: name, children: children);
  }

  // =====================================================
  
  // =====================================================

  DateTime? _toDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  String _date(dynamic value) {
    final date = _toDate(value);

    if (date == null) return _parentTr('غير محدد', 'Not specified');

    String two(int n) => n.toString().padLeft(2, '0');

    return '${date.year}/${two(date.month)}/${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }

  String _age(Map<String, dynamic> child) {
    final birth = _toDate(child['dateOfBirth'] ?? child['birthDate']);

    if (birth == null) {
      return child['age']?.toString() ?? _parentTr('غير محدد', 'Not specified');
    }

    final now = DateTime.now();

    if (birth.isAfter(now)) return _parentTr('غير محدد', 'Not specified');

    int months = (now.year - birth.year) * 12 + now.month - birth.month;

    if (now.day < birth.day) months--;

    if (months < 1) {
      return _parentTr(
        '${now.difference(birth).inDays} يوم',
        '${now.difference(birth).inDays} days',
      );
    }

    if (months < 12) return _parentTr('$months شهر', '$months months');

    final years = months ~/ 12;
    final rest = months % 12;

    return rest == 0
        ? _parentTr('$years سنة', '$years years')
        : _parentTr('$years سنة و$rest شهر', '$years years and $rest months');
  }

  String _childName(QueryDocumentSnapshot<Map<String, dynamic>> child) {
    return (child.data()['fullName'] ?? child.data()['name'] ?? child.id)
        .toString();
  }

  bool _isPending(dynamic status) {
    return status == 'pending' || status == 'pending_review';
  }

  bool _isActiveRequest(dynamic status) {
    return _isPending(status) ||
        status == 'approved' ||
        status == 'awaiting_parent_confirmation';
  }

  String _status(dynamic value) {
    switch (value?.toString()) {
      case 'pending':
      case 'pending_review':
        return _parentTr(
          'بانتظار مراجعة الإدارة',
          'Awaiting administration review',
        );
      case 'approved':
        return _parentTr('تم قبول الطلب', 'Request approved');
      case 'rejected':
        return _parentTr('تم رفض الطلب', 'Request rejected');
      case 'awaiting_parent_confirmation':
        return _parentTr(
          'بانتظار تأكيد الاستلام',
          'Awaiting pickup confirmation',
        );
      case 'completed':
        return _parentTr('تم التسليم', 'Handover completed');
      case 'cancelled':
        return _parentTr('تم إلغاء الطلب', 'Request cancelled');
      default:
        return _parentTr('غير محدد', 'Not specified');
    }
  }

  Color _statusColor(dynamic value) {
    switch (value?.toString()) {
      case 'pending':
      case 'pending_review':
        return ParentColors.warning;
      case 'approved':
      case 'awaiting_parent_confirmation':
        return ParentColors.primary;
      case 'completed':
        return ParentColors.success;
      case 'rejected':
      case 'cancelled':
        return ParentColors.danger;
      default:
        return ParentColors.muted;
    }
  }

  IconData _statusIcon(dynamic value) {
    switch (value?.toString()) {
      case 'pending':
      case 'pending_review':
        return Icons.hourglass_top_rounded;
      case 'approved':
        return Icons.task_alt_rounded;
      case 'awaiting_parent_confirmation':
        return Icons.pending_actions_outlined;
      case 'completed':
        return Icons.check_circle_outline_rounded;
      case 'rejected':
        return Icons.cancel_outlined;
      case 'cancelled':
        return Icons.block_outlined;
      default:
        return Icons.info_outline_rounded;
    }
  }

  String _value(dynamic value) {
    if (value == null) return _parentTr('غير محدد', 'Not specified');

    final text = value.toString().trim();
    return text.isEmpty ? _parentTr('غير محدد', 'Not specified') : text;
  }

  String _parentArrival(Map<String, dynamic> data) {
    return data['parentOnWay'] == true
        ? _parentTr('ولي الأمر في الطريق', 'Parent is on the way')
        : _parentTr('لم يتم تأكيد الانطلاق', 'Departure not confirmed');
  }

  String _verificationStatus(Map<String, dynamic> data) {
    final value = (data['faceVerificationStatus'] ?? data['verificationStatus'])
        ?.toString();

    switch (value) {
      case 'matched':
      case 'match':
      case 'verified':
      case 'success':
        return _parentTr('تم تسجيل مطابقة الوجه', 'Face match recorded');
      case 'no_match':
      case 'not_matched':
      case 'failed':
        return _parentTr('لم تتطابق صورة الوجه', 'Face did not match');
      case 'pending':
        return _parentTr('التحقق قيد الانتظار', 'Verification pending');
      default:
        return _parentTr(
          'لا توجد نتيجة تحقق مسجلة',
          'No verification result recorded',
        );
    }
  }

  String? _similarity(Map<String, dynamic> data) {
    final value =
        data['similarityPercentage'] ??
        data['similarityPercent'] ??
        data['similarity'];

    if (value == null) return null;

    if (value is num) {
      return '${value.toStringAsFixed(1)}%';
    }

    final text = value.toString().trim();

    if (text.isEmpty) return null;

    return text.endsWith('%') ? text : '$text%';
  }

  void _message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // =====================================================
  
  // =====================================================

  Widget _panel({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ParentColors.border),
      ),
      child: child,
    );
  }

  Widget _iconBox(IconData icon, {double size = 48}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ParentColors.soft,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: ParentColors.primary, size: size * 0.52),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: ParentColors.dark,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _infoLine(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(color: ParentColors.muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              _value(value),
              style: const TextStyle(
                color: ParentColors.dark,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(String text) {
    return _panel(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: ParentColors.muted, fontSize: 13),
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(dynamic status) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), color: color, size: 16),
          SizedBox(width: 6),
          Flexible(
            child: Text(
              _status(status),
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  
  // =====================================================

  Future<void> _setOnWay(
    QueryDocumentSnapshot<Map<String, dynamic>> request,
    String parentId,
  ) async {
    if (_updatingRequestId != null) return;

    int selectedMinutes = 0;
    final chosenMinutes = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(_parentTr('وقت الوصول المتوقع', 'Expected arrival time')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _parentTr('متى ستصل لاستلام الطفل؟', 'When will you arrive?'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: selectedMinutes,
                isExpanded: true,
                items: [
                  DropdownMenuItem(
                    value: 0,
                    child: Text(_parentTr('الآن', 'Now')),
                  ),
                  DropdownMenuItem(
                    value: 15,
                    child: Text(_parentTr('بعد ١٥ دقيقة', 'In 15 minutes')),
                  ),
                  DropdownMenuItem(
                    value: 30,
                    child: Text(_parentTr('بعد ٣٠ دقيقة', 'In 30 minutes')),
                  ),
                  DropdownMenuItem(
                    value: 60,
                    child: Text(_parentTr('بعد ساعة', 'In one hour')),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) update(() => selectedMinutes = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_parentTr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, selectedMinutes),
              child: Text(_parentTr('تأكيد', 'Confirm')),
            ),
          ],
        ),
      ),
    );

    if (chosenMinutes == null || !mounted) return;

    setState(() {
      _updatingRequestId = request.id;
    });

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;

      if (uid == null) {
        throw StateError(_parentTr('يجب تسجيل الدخول', 'You must log in'));
      }

      final userDoc = await db.collection('users').doc(uid).get();

      final user = userDoc.data();

      if (user == null ||
          user['role'] != 'parent' ||
          user['status'] != 'active' ||
          user['parentId']?.toString() != parentId) {
        throw StateError(
          _parentTr(
            'غير مصرح بتحديث الطلب',
            'Not authorized to update this request',
          ),
        );
      }

      await NurseryApi.post(
        '/parent/handover/${request.id}/on-way',
        fields: {'minutes': chosenMinutes.toString()},
      );

      _message(
        _parentTr('تم تسجيل أنك في الطريق', 'Your departure has been recorded'),
      );
      await _refreshPage();
    } catch (e) {
      _message(
        _parentTr(
          'تعذر تحديث حالة الوصول: $e',
          'Could not update arrival status: $e',
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _updatingRequestId = null;
        });
      }
    }
  }

  // =====================================================
  
  // =====================================================

  Future<Set<String>> _getActiveChildIds(_ParentData parent) async {
    final childIds = parent.children.map((child) => child.id).toSet();

    final snapshot = await db
        .collection('handover_logs')
        .where('parentId', isEqualTo: parent.parentId)
        .get(const GetOptions(source: Source.server));

    return snapshot.docs
        .where(
          (doc) =>
              childIds.contains(doc.data()['childId']) &&
              _isActiveRequest(doc.data()['status']),
        )
        .map((doc) => doc.data()['childId'].toString())
        .toSet();
  }

  Future<void> _requestPickup(_ParentData parent) async {
    if (_checkingPickup) return;

    if (parent.children.isEmpty) {
      _message(
        _parentTr(
          'لا يوجد طفل مرتبط بحسابك',
          'No child linked to your account',
        ),
      );
      return;
    }

    setState(() => _checkingPickup = true);

    try {
      final activeIds = await _getActiveChildIds(parent);

      if (!mounted) return;

      final availableChildren = parent.children
          .where((child) => !activeIds.contains(child.id))
          .toList();

      if (availableChildren.isEmpty) {
        _message(
          _parentTr(
            'يوجد طلب استلام نشط. انتظري إتمام الطلب الحالي.',
            'An active pickup request exists. Please wait until it is completed.',
          ),
        );
        return;
      }

      String selectedChildId = availableChildren.first.id;

      final selected = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
              backgroundColor: Colors.white,
              title: Text(
                _parentTr('طلب استلام الطفل', 'Child pickup request'),
                style: TextStyle(
                  color: ParentColors.dark,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _parentTr(
                      'اختاري الطفل المطلوب استلامه',
                      'Select the child to pick up',
                    ),
                  ),
                  SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedChildId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _parentTr('اسم الطفل', 'Child\'s name'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: [
                      for (final child in availableChildren)
                        DropdownMenuItem<String>(
                          value: child.id,
                          child: Text(_childName(child)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        update(() {
                          selectedChildId = value;
                        });
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(_parentTr('إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: ParentColors.primary,
                  ),
                  onPressed: () => Navigator.pop(ctx, selectedChildId),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: Text(
                    _parentTr('متابعة إلى الكاميرا', 'Continue to camera'),
                  ),
                ),
              ],
            ),
          );
        },
      );

      if (selected == null || !mounted) return;

      final latestActive = await _getActiveChildIds(parent);

      if (!mounted) return;

      if (latestActive.contains(selected)) {
        _message(
          _parentTr(
            'يوجد طلب استلام نشط لهذا الطفل.',
            'There is an active pickup request for this child.',
          ),
        );
        return;
      }

      final child = parent.children.firstWhere((c) => c.id == selected);

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ParentPickupCameraScreen(
            childId: child.id,
            childName: _childName(child),
          ),
        ),
      );
    } catch (e) {
      _message(
        _parentTr(
          'تعذر فتح طلب الاستلام: $e',
          'Could not open pickup request: $e',
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _checkingPickup = false);
      }
    }
  }

  // =====================================================
  
  // =====================================================

  Future<void> _confirmReceipt(String requestId, String parentId) async {
    if (_updatingRequestId != null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          _parentTr('تأكيد استلام الطفل', 'Confirm child pickup'),
          style: TextStyle(
            color: ParentColors.dark,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          _parentTr(
            'هل استلمت طفلك بالفعل من الحضانة؟ لا تؤكد الاستلام قبل استلام الطفل فعليًا.',
            'Have you actually picked up your child from the nursery? Do not confirm before receiving your child.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_parentTr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ParentColors.primary,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              _parentTr('نعم، استلمت طفلي', 'Yes, I received my child'),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _updatingRequestId = requestId;
    });

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;

      if (uid == null) {
        throw StateError(_parentTr('يجب تسجيل الدخول', 'You must log in'));
      }

      final userDoc = await db.collection('users').doc(uid).get();

      final user = userDoc.data();

      if (user == null ||
          user['role'] != 'parent' ||
          user['status'] != 'active' ||
          user['parentId']?.toString() != parentId) {
        throw StateError(
          _parentTr(
            'غير مصرح بتأكيد هذا الطلب',
            'Not authorized to confirm this request',
          ),
        );
      }

      await NurseryApi.post('/parent/handover/$requestId/confirm-receipt');

      _message(
        _parentTr(
          'تم تسجيل تأكيد استلام الطفل بنجاح',
          'Child pickup confirmed successfully',
        ),
      );
      await _refreshPage();
    } catch (e) {
      _message(
        _parentTr('تعذر تأكيد الاستلام: $e', 'Could not confirm pickup: $e'),
      );
    } finally {
      if (mounted) {
        setState(() {
          _updatingRequestId = null;
        });
      }
    }
  }

  // =====================================================
  
  // =====================================================

  Widget _welcomeCard(_ParentData parent) {
    return NurseryBrand.header(
      title: _parentTr('أهلًا، ${parent.name} ', 'Welcome, ${parent.name} '),
      subtitle: _parentTr(
        'كل لحظة مع طفلك تستحق الاهتمام',
        'Every moment with your child matters',
      ),
      background: NurseryBrand.sky,
      logoSize: 94,
    );
  }

  // =====================================================
  
  // =====================================================

  void _showChildDetails(QueryDocumentSnapshot<Map<String, dynamic>> child) {
    final data = child.data();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: AppLanguage.isEnglish.value
            ? TextDirection.ltr
            : TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          title: Text(_childName(child)),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _infoLine(
                    _parentTr('تاريخ الميلاد', 'Date of birth'),
                    _date(data['dateOfBirth'] ?? data['birthDate']),
                  ),
                  _infoLine(_parentTr('العمر', 'Age'), _age(data)),
                  _infoLine(
                    _parentTr('الجنس', 'Gender'),
                    data['gender'] == 'male'
                        ? _parentTr('ذكر', 'Male')
                        : data['gender'] == 'female'
                        ? _parentTr('أنثى', 'Female')
                        : _parentTr('غير محدد', 'Not specified'),
                  ),
                  _infoLine(
                    _parentTr('الملاحظات الصحية', 'Medical notes'),
                    data['medicalNotes'],
                  ),
                  _infoLine(
                    _parentTr('اتصال الطوارئ', 'Emergency contact'),
                    data['emergencyContactName'],
                  ),
                  _infoLine(
                    _parentTr('رقم الطوارئ', 'Emergency phone'),
                    data['emergencyContactPhone'],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_parentTr('إغلاق', 'Close')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _childCards(_ParentData parent) {
    if (parent.children.isEmpty) {
      return _empty(
        _parentTr(
          'لا يوجد طفل مرتبط بهذا الحساب',
          'No child linked to this account',
        ),
      );
    }

    return Column(
      children: [
        for (final child in parent.children) ...[
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _showChildDetails(child),
            child: _panel(
              child: Row(
                children: [
                  _iconBox(Icons.child_care_rounded, size: 50),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _childName(child),
                          style: const TextStyle(
                            color: ParentColors.dark,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          _parentTr(
                            'العمر: ${_age(child.data())}',
                            'Age: ${_age(child.data())}',
                          ),
                          style: const TextStyle(
                            color: ParentColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: ParentColors.primary,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 10),
        ],
      ],
    );
  }

  // =====================================================
  
  // =====================================================

  Widget _pickupSection(
    _ParentData parent,
    bool loading,
    bool hasError,
    bool hasPending,
    String? activeStatus,
  ) {
    final singleChildActive = hasPending && parent.children.length == 1;
    final activeMessage = activeStatus == 'approved'
        ? _parentTr(
            'تم قبول طلب الاستلام من الإدارة',
            'Pickup request approved by administration',
          )
        : activeStatus == 'awaiting_parent_confirmation'
        ? _parentTr(
            'بانتظار تأكيد استلام الطفل',
            'Awaiting confirmation of child pickup',
          )
        : _parentTr(
            'الطلب قيد مراجعة الإدارة',
            'Request under administration review',
          );
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconBox(Icons.verified_user_outlined),
              SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _parentTr('طلب استلام الطفل', 'Child pickup request'),
                      style: TextStyle(
                        color: ParentColors.dark,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      _parentTr(
                        'التحقق من الوجه وإرسال الطلب للإدارة',
                        'Verify your face and send the request to the administration',
                      ),
                      style: TextStyle(color: ParentColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  loading || hasError || _checkingPickup || singleChildActive
                  ? null
                  : () => _requestPickup(parent),
              icon: const Icon(Icons.camera_alt_outlined),
              label: Text(
                loading
                    ? _parentTr('جاري تحميل الطلبات...', 'Loading requests...')
                    : hasError
                    ? _parentTr(
                        'تعذر التحقق من الطلبات',
                        'Could not check requests',
                      )
                    : _checkingPickup
                    ? _parentTr('جاري التحقق...', 'Checking...')
                    : singleChildActive
                    ? activeMessage
                    : _parentTr('بدء طلب الاستلام', 'Start pickup request'),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: ParentColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: ParentColors.border,
                disabledForegroundColor: ParentColors.muted,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (hasPending) ...[
            SizedBox(height: 12),
            Text(
              _parentTr(
                'يوجد طلب استلام نشط لهذا الطفل. تابعي حالته أدناه؛ لا يلزم إنشاء طلب آخر.',
                'An active pickup request exists for this child. Track it below; no need to create another.',
              ),
            ),
          ],
        ],
      ),
    );
  }

  // =====================================================
  
  // =====================================================

  Widget _latestRequestCard(
    _ParentData parent,
    QueryDocumentSnapshot<Map<String, dynamic>>? latest,
    bool loading,
    bool hasError,
  ) {
    if (loading || hasError || latest == null) {
      return _panel(
        child: Row(
          children: [
            _iconBox(Icons.history_rounded),
            SizedBox(width: 13),
            Expanded(
              child: Text(
                hasError
                    ? _parentTr(
                        'تعذر تحميل حالة الطلب',
                        'Could not load request status',
                      )
                    : loading
                    ? _parentTr(
                        'جاري تحميل حالة الطلب...',
                        'Loading request status...',
                      )
                    : _parentTr(
                        'لا يوجد طلب استلام حتى الآن',
                        'No pickup requests yet',
                      ),
                style: const TextStyle(color: ParentColors.muted, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    final data = latest.data();
    final status = data['status'];
    final childId = data['childId']?.toString();

    String childName =
        data['childName']?.toString() ?? _parentTr('الطفل', 'Child');

    for (final child in parent.children) {
      if (child.id == childId) {
        childName = _childName(child);
        break;
      }
    }

    final similarity = _similarity(data);

    final canSetOnWay = status == 'approved' && data['parentOnWay'] != true;

    final canConfirmReceipt =
        status == 'awaiting_parent_confirmation' &&
        data['parentReceiptConfirmed'] != true;

    final receiptConfirmed = data['parentReceiptConfirmed'] == true;

    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconBox(Icons.receipt_long_outlined),
              SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _parentTr('متابعة طلب الاستلام', 'Track pickup request'),
                      style: TextStyle(
                        color: ParentColors.dark,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      childName,
                      style: const TextStyle(
                        color: ParentColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Divider(height: 28),
          _statusBadge(status),
          SizedBox(height: 12),
          _infoLine(
            _parentTr('وقت الطلب', 'Request time'),
            _date(data['createdAt']),
          ),
          if (data['pickupTimeLabel'] != null)
            _infoLine(
              _parentTr('موعد الحضور المتوقع', 'Expected arrival time'),
              data['pickupTimeLabel'],
            ),
          if (data['pickupExpectedAt'] != null)
            _infoLine(
              _parentTr('الوقت المتوقع', 'Expected time'),
              _date(data['pickupExpectedAt']),
            ),
          if (data['reviewedAt'] != null)
            _infoLine(
              _parentTr('قرار الإدارة', 'Administration decision'),
              _date(data['reviewedAt']),
            ),
          Divider(height: 26),
          Text(
            _parentTr('حالة الوصول', 'Arrival status'),
            style: TextStyle(
              color: ParentColors.dark,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          _infoLine(
            _parentTr('حالة الوصول', 'Arrival status'),
            _parentArrival(data),
          ),
          if (data['parentOnWay'] == true && data['pickupExpectedAt'] != null)
            _infoLine(
              _parentTr('موعد الوصول المحدد', 'Selected arrival time'),
              _date(data['pickupExpectedAt']),
            ),
          Divider(height: 26),
          Text(
            _parentTr('التحقق بالوجه', 'Face verification'),
            style: TextStyle(
              color: ParentColors.dark,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          _infoLine(
            _parentTr('نتيجة التحقق', 'Verification result'),
            _verificationStatus(data),
          ),
          if (similarity != null)
            _infoLine(
              _parentTr('نسبة التشابه', 'Similarity percentage'),
              similarity,
            ),

          
          if (canSetOnWay) ...[
            SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _updatingRequestId != null
                    ? null
                    : () => _setOnWay(latest, parent.parentId),
                icon: const Icon(Icons.directions_car_outlined),
                label: Text(
                  _updatingRequestId == latest.id
                      ? _parentTr('جاري التحديث...', 'Updating...')
                      : _parentTr('أنا في الطريق', 'I am on my way'),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: ParentColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],

          if (data['parentOnWay'] == true) ...[
            SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: ParentColors.success,
                  size: 19,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _parentTr(
                      'تم تسجيل أنك في الطريق للاستلام',
                      'You are on your way to pick up your child',
                    ),
                    style: TextStyle(
                      color: ParentColors.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],

          
          if (canConfirmReceipt) ...[
            Divider(height: 30),
            Text(
              _parentTr('تأكيد استلام الطفل', 'Confirm child pickup'),
              style: TextStyle(
                color: ParentColors.dark,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              _parentTr(
                'سجلت الإدارة إتمام التسليم. يرجى تأكيد استلام طفلك بعد استلامه فعليًا.',
                'The administration marked the handover complete. Please confirm after receiving your child.',
              ),
              style: TextStyle(
                color: ParentColors.muted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
            SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _updatingRequestId != null
                    ? null
                    : () => _confirmReceipt(latest.id, parent.parentId),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  _updatingRequestId == latest.id
                      ? _parentTr(
                          'جاري تأكيد الاستلام...',
                          'Confirming pickup...',
                        )
                      : _parentTr(
                          'أؤكد استلام طفلي',
                          'I confirm receiving my child',
                        ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: ParentColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],

          if (receiptConfirmed) ...[
            Divider(height: 30),
            Row(
              children: [
                Icon(Icons.verified_rounded, color: ParentColors.success),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    _parentTr(
                      'تم تأكيد استلام الطفل من ولي الأمر',
                      'Child pickup confirmed by parent',
                    ),
                    style: TextStyle(
                      color: ParentColors.success,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            if (data['parentReceiptConfirmedAt'] != null)
              _infoLine(
                _parentTr('وقت التأكيد', 'Confirmation time'),
                _date(data['parentReceiptConfirmedAt']),
              ),
          ],
        ],
      ),
    );
  }

  // =====================================================
  
  // =====================================================

  Widget _requestsArea(_ParentData parent) {
    final childIds = parent.children.map((child) => child.id).toSet();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('handover_logs')
          .where('parentId', isEqualTo: parent.parentId)
          .snapshots(),
      builder: (context, snapshot) {
        final loading = !snapshot.hasData && !snapshot.hasError;

        final hasError = snapshot.hasError;

        final requests = snapshot.hasData
            ? snapshot.data!.docs
                  .where(
                    (doc) =>
                        childIds.contains(doc.data()['childId']) &&
                        doc.data()['requestSource'] == 'parent',
                  )
                  .toList()
            : <QueryDocumentSnapshot<Map<String, dynamic>>>[];

        requests.sort((a, b) {
          final aDate = _toDate(a.data()['createdAt']);
          final bDate = _toDate(b.data()['createdAt']);

          return (bDate ?? DateTime(1970)).compareTo(aDate ?? DateTime(1970));
        });

        // Show the active request first, even if a newer request was rejected.
        final activeRequests = requests
            .where((doc) => _isActiveRequest(doc.data()['status']))
            .toList();
        final latest = activeRequests.isNotEmpty
            ? activeRequests.first
            : (requests.isEmpty ? null : requests.first);
        final hasPending = activeRequests.isNotEmpty;

        return Column(
          children: [
            _pickupSection(
              parent,
              loading,
              hasError,
              hasPending,
              activeRequests.isEmpty
                  ? null
                  : activeRequests.first.data()['status']?.toString(),
            ),
            if (latest != null) ...[
              SizedBox(height: 12),
              Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: ParentColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  key: const PageStorageKey('parent_delivery_followup'),
                  initiallyExpanded: false,
                  leading: const Icon(
                    Icons.receipt_long_outlined,
                    color: ParentColors.primary,
                  ),
                  title: Text(
                    _parentTr('متابعة التسليم', 'Track handover'),
                    style: TextStyle(
                      color: ParentColors.dark,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    _parentTr(
                      'اضغطي لعرض حالة الاستلام وتفاصيله',
                      'Tap to view pickup status and details',
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    _latestRequestCard(parent, latest, loading, hasError),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  // =====================================================
  
  // =====================================================

  Widget _serviceCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ParentColors.border),
            ),
            child: Row(
              children: [
                _iconBox(icon),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: ParentColors.dark,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: ParentColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: ParentColors.primary,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =====================================================
  
  // =====================================================

  Future<List<Widget>> _loadService(_ParentData parent, String service) async {
    final childIds = parent.children.map((child) => child.id).toSet();

    final childNames = {
      for (final child in parent.children) child.id: _childName(child),
    };

    if (service == _parentTr('بيانات طفلي', 'My child\'s information')) {
      if (parent.children.isEmpty) {
        return [
          _empty(
            _parentTr(
              'لا يوجد طفل مرتبط بهذا الحساب',
              'No child linked to this account',
            ),
          ),
        ];
      }

      return [
        for (final child in parent.children)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _childName(child),
                    style: const TextStyle(
                      color: ParentColors.dark,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Divider(height: 24),
                  _infoLine(
                    _parentTr('تاريخ الميلاد', 'Date of birth'),
                    _date(
                      child.data()['dateOfBirth'] ?? child.data()['birthDate'],
                    ),
                  ),
                  _infoLine(_parentTr('العمر', 'Age'), _age(child.data())),
                  _infoLine(
                    _parentTr('الجنس', 'Gender'),
                    child.data()['gender'] == 'male'
                        ? _parentTr('ذكر', 'Male')
                        : child.data()['gender'] == 'female'
                        ? _parentTr('أنثى', 'Female')
                        : _parentTr('غير محدد', 'Not specified'),
                  ),
                  _infoLine(
                    _parentTr('الملاحظات الصحية', 'Medical notes'),
                    child.data()['medicalNotes'],
                  ),
                  _infoLine(
                    _parentTr('اتصال الطوارئ', 'Emergency contact'),
                    child.data()['emergencyContactName'],
                  ),
                  _infoLine(
                    _parentTr('رقم الطوارئ', 'Emergency phone'),
                    child.data()['emergencyContactPhone'],
                  ),
                ],
              ),
            ),
          ),
      ];
    }

    if (service != _parentTr('سجل التسليم', 'Handover history')) {
      return [_empty(_parentTr('الخدمة غير معروفة', 'Unknown service'))];
    }

    if (childIds.isEmpty) {
      return [
        _empty(
          _parentTr(
            'لا يوجد طفل مرتبط بهذا الحساب',
            'No child linked to this account',
          ),
        ),
      ];
    }

    final snapshot = await db
        .collection('handover_logs')
        .where('parentId', isEqualTo: parent.parentId)
        .get();

    final records = snapshot.docs
        .where((doc) => childIds.contains(doc.data()['childId']))
        .toList();

    records.sort((a, b) {
      final aDate = _toDate(a.data()['createdAt']);
      final bDate = _toDate(b.data()['createdAt']);

      return (bDate ?? DateTime(1970)).compareTo(aDate ?? DateTime(1970));
    });

    if (records.isEmpty) {
      return [_empty(_parentTr('لا توجد سجلات حتى الآن', 'No records yet'))];
    }

    return [
      for (final record in records)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      color: ParentColors.primary,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        childNames[record.data()['childId']] ??
                            _parentTr('الطفل', 'Child'),
                        style: const TextStyle(
                          color: ParentColors.dark,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(height: 24),
                _statusBadge(record.data()['status']),
                SizedBox(height: 10),
                _infoLine(_parentTr('رقم الطلب', 'Request number'), record.id),
                _infoLine(
                  _parentTr('تاريخ الطلب', 'Request date'),
                  _date(record.data()['createdAt']),
                ),
                if (record.data()['pickupTimeLabel'] != null)
                  _infoLine(
                    _parentTr('موعد الحضور المتوقع', 'Expected arrival time'),
                    record.data()['pickupTimeLabel'],
                  ),
                if (record.data()['reviewedAt'] != null)
                  _infoLine(
                    _parentTr('تاريخ القرار', 'Decision date'),
                    _date(record.data()['reviewedAt']),
                  ),
                _infoLine(
                  _parentTr('حالة الوصول', 'Arrival status'),
                  _parentArrival(record.data()),
                ),
                _infoLine(
                  _parentTr('التحقق بالوجه', 'Face verification'),
                  _verificationStatus(record.data()),
                ),
                if (_similarity(record.data()) != null)
                  _infoLine(
                    _parentTr('نسبة التشابه', 'Similarity percentage'),
                    _similarity(record.data()),
                  ),
                _infoLine(
                  _parentTr('تأكيد ولي الأمر', 'Parent confirmation'),
                  record.data()['parentReceiptConfirmed'] == true
                      ? _parentTr('تم تأكيد الاستلام', 'Pickup confirmed')
                      : _parentTr('لم يتم التأكيد', 'Not confirmed'),
                ),
                if (record.data()['parentReceiptConfirmedAt'] != null)
                  _infoLine(
                    _parentTr('وقت تأكيد الاستلام', 'Pickup confirmation time'),
                    _date(record.data()['parentReceiptConfirmedAt']),
                  ),
                if (record.data()['isTestData'] == true)
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      _parentTr('سجل تجريبي', 'Test record'),
                      style: TextStyle(color: ParentColors.muted, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
    ];
  }

  void _openService(_ParentData parent, String service) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ParentServiceScreen(
          title: service,
          load: () => _loadService(parent, service),
        ),
      ),
    );
  }

  void _openContact(_ParentData parent) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ParentContactScreen(parentId: parent.parentId),
      ),
    );
  }

  // =====================================================
  
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: NurseryBrand.background,
        appBar: AppBar(
          title: Text(
            _parentTr('بوابة ولي الأمر', 'Parent portal'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: ParentColors.dark,
          surfaceTintColor: Colors.white,
          elevation: 0,
          actions: [
            const NurseryNotificationBell(isAdmin: false),
            IconButton(
              tooltip: _parentTr('تحديث', 'Refresh'),
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _refreshPage,
            ),
            IconButton(
              tooltip: _parentTr('تسجيل الخروج', 'Log out'),
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
                await AuthService().logout();
              },
            ),
          ],
        ),
        body: Container(
          decoration: const BoxDecoration(
            image: DecorationImage(
              image: AssetImage('assets/images/nursery_background.png'),
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              colorFilter: ColorFilter.mode(
                Color(0xD9FFFFFF),
                BlendMode.srcOver,
              ),
            ),
          ),
          child: FutureBuilder<_ParentData>(
            future: _parentFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return Center(
                  child: CircularProgressIndicator(color: ParentColors.primary),
                );
              }

              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: ParentColors.primary,
                          size: 42,
                        ),
                        SizedBox(height: 14),
                        Text(
                          _parentTr(
                            'تعذر تحميل البيانات',
                            'Could not load data',
                          ),
                          style: TextStyle(
                            color: ParentColors.dark,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 14),
                        FilledButton(
                          onPressed: _refreshPage,
                          child: Text(_parentTr('إعادة المحاولة', 'Try again')),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final parent = snapshot.data!;

              return RefreshIndicator(
                onRefresh: _refreshPage,
                color: ParentColors.primary,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
                  children: [
                    _welcomeCard(parent),

                    SizedBox(height: 22),

                    _sectionTitle(_parentTr('الاستلام', 'Pickup')),

                    _requestsArea(parent),

                    SizedBox(height: 24),

                    _sectionTitle(_parentTr('أطفالي', 'My children')),

                    _childCards(parent),

                    SizedBox(height: 20),

                    _sectionTitle(
                      _parentTr('خدمات ولي الأمر', 'Parent services'),
                    ),

                    _serviceCard(
                      icon: Icons.receipt_long_outlined,
                      title: _parentTr('سجل التسليم', 'Handover history'),
                      subtitle: _parentTr(
                        'متابعة طلبات الاستلام السابقة',
                        'View previous pickup requests',
                      ),
                      onTap: () => _openService(
                        parent,
                        _parentTr('سجل التسليم', 'Handover history'),
                      ),
                    ),

                    
                    _serviceCard(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: _parentTr(
                        'التواصل مع الإدارة',
                        'Contact administration',
                      ),
                      subtitle: _parentTr(
                        'إرسال رسالة ومتابعة رد الإدارة',
                        'Send a message and follow up on the administration\'s reply',
                      ),
                      onTap: () => _openContact(parent),
                    ),

                    SizedBox(height: 22),

                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        _parentTr(
                          'سلامة الطفل أولويتنا. مطابقة الوجه لا تغني عن مراجعة الهوية وصلاحية الاستلام. قرار التسليم النهائي للإدارة.',
                          'Your child\'s safety is our priority. Face matching does not replace checking identity and pickup authorization. The administration makes the final handover decision.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: ParentColors.muted,
                          fontSize: 12,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// =====================================================

// =====================================================

class ParentContactScreen extends StatefulWidget {
  const ParentContactScreen({super.key, required this.parentId});

  final String parentId;

  @override
  State<ParentContactScreen> createState() => _ParentContactScreenState();
}

class _ParentContactScreenState extends State<ParentContactScreen> {
  final TextEditingController controller = TextEditingController();

  final FirebaseFirestore db = FirebaseFirestore.instance;

  bool sending = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Widget _suggestedReplies() {
    final suggestions = <String>[
      _parentTr(
        'تم استلام طفلي، شكرًا لكم.',
        'I have picked up my child. Thank you.',
      ),
      _parentTr(
        'متى يكون طفلي جاهزًا للاستلام؟',
        'When will my child be ready for pickup?',
      ),
      _parentTr('أنا في الطريق إلى الحضانة.', 'I am on my way to the nursery.'),
      _parentTr(
        'سأتأخر قليلًا عن موعد الاستلام.',
        'I will be a little late for pickup.',
      ),
      _parentTr('شكرًا لتعاونكم.', 'Thank you for your help.'),
    ];

    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => ActionChip(
          label: Text(suggestions[index]),
          backgroundColor: ParentColors.soft,
          side: const BorderSide(color: ParentColors.border),
          onPressed: sending
              ? null
              : () {
                  controller.value = TextEditingValue(
                    text: suggestions[index],
                    selection: TextSelection.collapsed(
                      offset: suggestions[index].length,
                    ),
                  );
                },
        ),
      ),
    );
  }

  Future<void> _sendMessage() async {
    final message = controller.text.trim();

    if (message.isEmpty || sending) return;

    if (message.length > 1000) {
      _showMessage(_parentTr('الرسالة طويلة جدًا', 'Message is too long'));
      return;
    }

    setState(() => sending = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;

      if (uid == null) {
        throw StateError(_parentTr('يجب تسجيل الدخول', 'You must log in'));
      }

      final userDoc = await db.collection('users').doc(uid).get();

      final user = userDoc.data();

      if (user == null ||
          user['role'] != 'parent' ||
          user['status'] != 'active' ||
          user['parentId']?.toString() != widget.parentId) {
        throw StateError(
          _parentTr(
            'غير مصرح بإرسال الرسالة',
            'Not authorized to send this message',
          ),
        );
      }

      await NurseryApi.post(
        '/parent/messages/send',
        fields: {'message': message},
        asForm: true,
      );

      controller.clear();

      _showMessage(
        _parentTr('تم إرسال الرسالة للإدارة', 'Message sent to administration'),
      );
    } catch (e) {
      _showMessage(
        _parentTr('تعذر إرسال الرسالة: $e', 'Could not send message: $e'),
      );
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _time(dynamic value) {
    if (value is! Timestamp) return '';

    final date = value.toDate();

    String two(int n) => n.toString().padLeft(2, '0');

    return '${date.year}/${two(date.month)}/${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
  }

  Widget _messageBubble(Map<String, dynamic> data) {
    final fromParent = data['senderRole'] == 'parent';

    return Align(
      alignment: fromParent ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 310),
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fromParent ? ParentColors.soft : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ParentColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fromParent
                  ? _parentTr('أنت', 'You')
                  : _parentTr('الإدارة', 'Administration'),
              style: const TextStyle(
                color: ParentColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 7),
            Text(
              data['message']?.toString() ?? '',
              style: const TextStyle(
                color: ParentColors.dark,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            SizedBox(height: 7),
            Text(
              _time(data['createdAt']),
              style: const TextStyle(color: ParentColors.muted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: NurseryBrand.background,
        appBar: AppBar(
          title: Text(
            _parentTr('التواصل مع الإدارة', 'Contact administration'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: ParentColors.dark,
          surfaceTintColor: Colors.white,
          elevation: 0,
        ),
        body: Column(
          children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: db
                    .collection('admin_messages')
                    .where('parentId', isEqualTo: widget.parentId)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        _parentTr(
                          'تعذر تحميل المحادثة. تحققي من الاتصال والصلاحيات.',
                          'Could not load the conversation. Check your connection and permissions.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return Center(
                      child: CircularProgressIndicator(
                        color: ParentColors.primary,
                      ),
                    );
                  }

                  final messages = snapshot.data!.docs.toList();

                  messages.sort((a, b) {
                    final aTime = a.data()['createdAt'];
                    final bTime = b.data()['createdAt'];

                    final aDate = aTime is Timestamp
                        ? aTime.toDate()
                        : DateTime(1970);

                    final bDate = bTime is Timestamp
                        ? bTime.toDate()
                        : DateTime(1970);

                    return aDate.compareTo(bDate);
                  });

                  if (messages.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.forum_outlined,
                              color: ParentColors.primary,
                              size: 43,
                            ),
                            SizedBox(height: 12),
                            Text(
                              _parentTr(
                                'لا توجد رسائل حتى الآن',
                                'No messages yet',
                              ),
                              style: TextStyle(
                                color: ParentColors.dark,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 7),
                            Text(
                              _parentTr(
                                'اكتبي رسالتك للإدارة وستظهر هنا بعد الإرسال.',
                                'Write your message to the administration; it will appear here after sending.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: ParentColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      return _messageBubble(messages[index].data());
                    },
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: ParentColors.border)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _suggestedReplies(),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            maxLines: 4,
                            minLines: 1,
                            maxLength: 1000,
                            decoration: InputDecoration(
                              hintText: _parentTr(
                                'اكتب رسالتك للإدارة...',
                                'Write your message to the administration...',
                              ),
                              counterText: '',
                              filled: true,
                              fillColor: ParentColors.background,
                              contentPadding: const EdgeInsets.all(13),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                                borderSide: const BorderSide(
                                  color: ParentColors.border,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 10),
                        IconButton.filled(
                          onPressed: sending ? null : _sendMessage,
                          style: IconButton.styleFrom(
                            backgroundColor: ParentColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.all(14),
                          ),
                          icon: Icon(
                            sending
                                ? Icons.hourglass_top_rounded
                                : Icons.send_rounded,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================

// =====================================================

class _ParentServiceScreen extends StatefulWidget {
  const _ParentServiceScreen({required this.title, required this.load});

  final String title;
  final Future<List<Widget>> Function() load;

  @override
  State<_ParentServiceScreen> createState() => _ParentServiceScreenState();
}

class _ParentServiceScreenState extends State<_ParentServiceScreen> {
  late Future<List<Widget>> _future;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _future = widget.load();
  }

  Future<void> _refreshPage() async {
    setState(_refresh);

    try {
      await _future;
    } catch (_) {
      // FutureBuilder displays errors.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: NurseryBrand.background,
        appBar: AppBar(
          title: Text(
            widget.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: ParentColors.dark,
          surfaceTintColor: Colors.white,
          elevation: 0,
        ),
        body: FutureBuilder<List<Widget>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Center(
                child: CircularProgressIndicator(color: ParentColors.primary),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _parentTr('تعذر تحميل البيانات', 'Could not load data'),
                    ),
                    SizedBox(height: 12),
                    FilledButton(
                      onPressed: _refreshPage,
                      child: Text(_parentTr('إعادة المحاولة', 'Try again')),
                    ),
                  ],
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: _refreshPage,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(18),
                children:
                    snapshot.data ??
                    [Text(_parentTr('لا توجد بيانات', 'No data available'))],
              ),
            );
          },
        ),
      ),
    );
  }
}

// =====================================================

// =====================================================

class _ParentData {
  const _ParentData({
    required this.parentId,
    required this.name,
    required this.children,
  });

  final String parentId;
  final String name;

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> children;
}
