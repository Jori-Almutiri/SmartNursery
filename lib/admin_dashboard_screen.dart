import 'app_language.dart';

import 'nursery_api.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:flutter/material.dart';

import 'nursery_notification_center.dart';

import 'analytics_dashboard_screen.dart';

// Translations for this screen only; no other project files are changed.
String _adminTranslate(String arabic) {
  if (!AppLanguage.isEnglish.value) return arabic;
  final direct = _adminEnglish[arabic];
  if (direct != null) return direct;
  var result = arabic;
  final entries = _adminEnglish.entries.toList()
    ..sort((a, b) => b.key.length.compareTo(a.key.length));
  for (final entry in entries) {
    if (result.contains(entry.key)) {
      result = result.replaceAll(entry.key, entry.value);
    }
  }
  if (result.startsWith('Parent: ') && result.contains('\nالطفل: ')) {
    result = result
        .replaceAll('\nالطفل: ', '\nChild: ')
        .replaceAll('\nرقم الطلب: ', '\nRequest ID: ')
        .replaceAll(
          '\nعدد محاولات عدم المطابقة: ',
          '\nFailed verification attempts: ',
        );
  }
  return result;
}

final Map<String, String> _adminEnglish = {
  'غير محدد': 'Not specified',
  'مرحبًا يا إدارة الحضانة ': 'Welcome, Nursery Administration',
  'معًا نجعل يوم أطفالنا أكثر أمانًا وسعادة':
      'Together we make every child\'s day safer and happier',
  'لوحة الإدارة': 'Admin Dashboard',
  'تسجيل الخروج': 'Log out',
  'تعذر التحقق من صلاحية الإدارة': 'Unable to verify admin permissions',
  'غير مصرح لك بعرض لوحة الإدارة':
      'You are not authorized to view the admin dashboard',
  'خدمات الإدارة': 'Admin Services',
  'اختاري الخدمة التي تريدين إدارتها': 'Choose a service to manage',
  'طلبات استلام الأطفال': 'Child Pickup Requests',
  'مراجعة الطلبات وقبولها أو رفضها وتأكيد التسليم':
      'Review, approve or reject requests and confirm handover',
  'رسائل أولياء الأمور': 'Parent Messages',
  'استقبال الرسائل والرد على أولياء الأمور':
      'Receive and reply to parent messages',
  'مركز المتابعة الذكي': 'Smart Monitoring Center',
  'التحليلات وحركة الاستلام والأمان ومساعد Gemini':
      'Analytics, pickup activity, security and Gemini assistant',
  'بانتظار المراجعة': 'Pending Review',
  'تمت الموافقة': 'Approved',
  'تم الرفض': 'Rejected',
  'بانتظار تأكيد ولي الأمر': 'Awaiting Parent Confirmation',
  'تم التسليم': 'Handed Over',
  'ملغي': 'Cancelled',
  'الموافقة على طلب الاستلام': 'Approve Pickup Request',
  'رفض طلب الاستلام': 'Reject Pickup Request',
  'هل تريدين الموافقة على الطلب؟ الموافقة لا تعني تسليم الطفل.': 'Do you want to approve this request? Approval does not mean the child has been handed over.',
  'هل تريدين رفض طلب الاستلام؟': 'Do you want to reject this pickup request?',
  'إلغاء': 'Cancel',
  'تأكيد الموافقة': 'Confirm Approval',
  'تأكيد الرفض': 'Confirm Rejection',
  'هذه العملية متاحة للإدارة فقط':
      'This action is available to administrators only',
  'انتهت جلسة تسجيل الدخول': 'Your login session has expired',
  'تمت الموافقة على طلب الاستلام': 'Pickup request approved',
  'تم رفض طلب الاستلام': 'Pickup request rejected',
  'غير مصرح': 'Not authorized',
  'يجب تسجيل الدخول': 'Please log in',
  'تأكيد تسليم الطفل': 'Confirm Child Handover',
  'هل تم تسليم الطفل فعليًا إلى ولي الأمر بعد التحقق من هويته وصلاحيته للاستلام؟ لا تضغطي تأكيد قبل التسليم الفعلي.': 'Has the child actually been handed over to the parent after verifying their identity and authorization? Do not confirm before the actual handover.',
  'نعم، تم التسليم': 'Yes, Handed Over',
  'هذه العملية للإدارة فقط': 'This action is for administrators only',
  'تم تسجيل التسليم. بانتظار تأكيد ولي الأمر.':
      'Handover recorded. Awaiting parent confirmation.',
  'طفل غير محدد': 'Unspecified child',
  'وقت الطلب': 'Request Time',
  'موعد حضور ولي الأمر': 'Expected Parent Arrival',
  'الوقت المتوقع': 'Expected Time',
  'رقم الطلب': 'Request ID',
  'وقت القرار': 'Decision Time',
  'متابعة الاستلام': 'Pickup Tracking',
  'حالة ولي الأمر': 'Parent Status',
  'ولي الأمر في الطريق': 'Parent is on the way',
  'لم يؤكد الانطلاق': 'Departure not confirmed',
  'نتيجة التحقق بالوجه': 'Face Verification Result',
  'أكد ولي الأمر استلام الطفل': 'Parent confirmed receipt of child',
  'وقت التسليم': 'Handover Time',
  'وقت تأكيد ولي الأمر': 'Parent Confirmation Time',
  'موافقة': 'Approve',
  'رفض': 'Reject',
  'يستخدم زر تم التسليم بعد التحقق من الهوية وتسليم الطفل فعليًا.': 'Use the Handed Over button only after identity verification and actual child handover.',
  'الحارس الذكي للاستلام': 'Smart Pickup Guard',
  'تنبيهات مرتبطة بطلبات أولياء الأمور':
      'Alerts related to parent pickup requests',
  'تعذر قراءة سجلات التحقق؛ حالة الأمان غير معروفة':
      'Unable to read verification logs; security status unknown',
  'حسابات تحتاج مراجعة': 'Accounts Needing Review',
  'طلبات مرتبطة بتنبيه': 'Requests With Alerts',
  'لا توجد محاولات عدم مطابقة متكررة في السجلات المتاحة خلال اليوم الدراسي (٧ ص – ٤ م).': 'No repeated mismatches in available records during school hours (7 AM–4 PM).',
  'تنبيهات للمراجعة اليدوية': 'Alerts for Manual Review',
  'توجد حسابات تحتاج مراجعة، دون طلبات معلقة مرتبطة بها.':
      'Some accounts need review, but have no related pending requests.',
  'مؤشرات الحارس للمساعدة فقط؛ لا تثبت انتحال الهوية ولا تسمح بالموافقة أو التسليم تلقائيًا.': 'Guard indicators are advisory only; they do not prove impersonation or authorize automatic approval or handover.',
  'جاري تحميل اسم ولي الأمر...': 'Loading parent name...',
  'تعذر قراءة اسم ولي الأمر': 'Unable to load parent name',
  'اسم ولي الأمر غير مسجل': 'Parent name not registered',
  'تفاصيل التنبيه': 'Alert Details',
  'عرض تفاصيل التنبيه': 'View Alert Details',
  'إغلاق': 'Close',
  'راجعي هوية المستلم وصلاحيته يدويًا قبل التسليم.': 'Manually verify the recipient\'s identity and authorization before handover.',
  'الإجمالي': 'Total',
  'قيد المراجعة': 'Under Review',
  'موافق عليها': 'Approved',
  'مرفوضة': 'Rejected',
  'الكل': 'All',
  'الموافق عليها': 'Approved',
  'المرفوضة': 'Rejected',
  'طلبات تم تسليمها': 'Completed Handovers',
  'قائمة الطلبات': 'Request List',
  'لا توجد طلبات في هذا القسم': 'No requests in this section',
  'متابعة طلبات الاستلام': 'Pickup Request Tracking',
  'عرض الطلبات ومراجعتها مباشرة': 'View and review requests in real time',
  'غير مصرح لك بعرض الطلبات': 'You are not authorized to view requests',
  'تعذر تحميل طلبات الاستلام': 'Unable to load pickup requests',
  'ولي الأمر': 'Parent',
  'محادثات أولياء الأمور': 'Parent Conversations',
  'الرسائل والردود تظهر مباشرة': 'Messages and replies appear in real time',
  'المحادثات': 'Conversations',
  'غير المقروءة': 'Unread',
  'لا توجد رسائل حتى الآن': 'No messages yet',
  'ستظهر هنا رسائل أولياء الأمور': 'Parent messages will appear here',
  'غير مصرح لك بعرض الرسائل': 'You are not authorized to view messages',
  'تعذر تحميل الرسائل. تحققي من صلاحيات Firebase.':
      'Unable to load messages. Check Firebase permissions.',
  'محادثة ولي الأمر': 'Parent Conversation',
  'غير مصرح بعرض المحادثة': 'Not authorized to view this conversation',
  'غير مصرح بإرسال الرد': 'Not authorized to send a reply',
  'تعذر تحميل المحادثة': 'Unable to load conversation',
  'لا توجد رسائل في هذه المحادثة': 'No messages in this conversation',
  'اكتبي ردك لولي الأمر...': 'Write your reply to the parent...',
  'تم إرسال الرد': 'Reply sent',
  'الرسالة طويلة جدًا': 'Message is too long',
  'الإدارة': 'Administration',
};

// =====================================================



// =====================================================

const Color adminColor = NurseryBrand.blue;

const Color adminBackground = NurseryBrand.background;

const Color adminDark = NurseryBrand.navy;

const Color adminSecondary = Color(0xFF64788A);

const Color adminBorder = Color(0xFFE5EBF0);

const Color adminSoft = Color(0xFFEDF2F6);

const Color adminSuccess = Color(0xFF37775B);

const Color adminDanger = Color(0xFFA34D4D);

const Color adminWarning = Color(0xFF9A762F);

final FirebaseFirestore adminDb = FirebaseFirestore.instance;

// =====================================================



// =====================================================

Future<bool> isActiveAdmin() async {
  final uid = FirebaseAuth.instance.currentUser?.uid;

  if (uid == null) return false;

  final doc = await adminDb
      .collection('users')
      .doc(uid)
      .get(const GetOptions(source: Source.server));

  final data = doc.data();

  return data?['role'] == 'admin' && data?['status'] == 'active';
}

DateTime adminToDate(dynamic value) {
  if (value is Timestamp) return value.toDate();

  if (value is DateTime) return value;

  if (value is String) {
    return DateTime.tryParse(value) ?? DateTime(1970);
  }

  return DateTime(1970);
}

String adminFormatDate(dynamic value) {
  if (value == null) return _adminTranslate('غير محدد');

  final date = adminToDate(value);

  if (date.year == 1970) return _adminTranslate('غير محدد');

  String two(int n) => n.toString().padLeft(2, '0');

  return '${date.year}/${two(date.month)}/${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}

void adminSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Widget adminPanel({
  required Widget child,

  EdgeInsetsGeometry padding = const EdgeInsets.all(17),
}) {
  return Container(
    width: double.infinity,

    padding: padding,

    decoration: BoxDecoration(
      color: Colors.white,

      borderRadius: BorderRadius.circular(18),

      border: Border.all(color: adminBorder),
    ),

    child: child,
  );
}

Widget adminInfoRow(IconData icon, String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),

    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Icon(icon, size: 18, color: adminSecondary),

        const SizedBox(width: 10),

        Expanded(
          child: Text(
            '$label: $value',

            style: const TextStyle(
              color: adminSecondary,

              fontSize: 12.5,

              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

// =====================================================



// =====================================================

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  Widget _serviceCard({
    required BuildContext context,

    required IconData icon,

    required String title,

    required String subtitle,

    required Widget screen,

    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),

      child: Material(
        color: Colors.white,

        borderRadius: BorderRadius.circular(18),

        child: InkWell(
          borderRadius: BorderRadius.circular(18),

          onTap: () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
          },

          child: Container(
            padding: const EdgeInsets.all(16),

            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),

              border: Border.all(color: adminBorder),
            ),

            child: Row(
              children: [
                Container(
                  width: 50,

                  height: 50,

                  decoration: BoxDecoration(
                    color: adminSoft,

                    borderRadius: BorderRadius.circular(14),
                  ),

                  child: Icon(icon, color: adminColor, size: 26),
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        title,

                        style: const TextStyle(
                          color: adminDark,

                          fontSize: 16,

                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        subtitle,

                        style: const TextStyle(
                          color: adminSecondary,

                          fontSize: 12,

                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),

                if (trailing != null) ...[trailing, const SizedBox(width: 8)],

                const Icon(
                  Icons.arrow_back_ios_new_rounded,

                  color: adminColor,

                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcomeCard(String email) {
    return NurseryBrand.header(
      title: _adminTranslate('مرحبًا يا إدارة الحضانة '),

      subtitle: _adminTranslate('معًا نجعل يوم أطفالنا أكثر أمانًا وسعادة'),

      background: NurseryBrand.sky,

      logoSize: 92,
    );
  }

  Widget _unreadBadge() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: adminDb
          .collection('admin_messages')
          .where('senderRole', isEqualTo: 'parent')
          .snapshots(),

      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.hasError) {
          return const SizedBox.shrink();
        }

        final unread = snapshot.data!.docs.where((doc) {
          return doc.data()['readByAdmin'] != true;
        }).length;

        if (unread == 0) {
          return const SizedBox.shrink();
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),

          decoration: BoxDecoration(
            color: adminDanger,

            borderRadius: BorderRadius.circular(20),
          ),

          child: Text(
            unread > 99 ? '99+' : '$unread',

            style: const TextStyle(
              color: Colors.white,

              fontSize: 11,

              fontWeight: FontWeight.bold,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email ?? '';

    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,

      child: Scaffold(
        backgroundColor: adminBackground,

        appBar: AppBar(
          title: Text(
            _adminTranslate('لوحة الإدارة'),

            style: TextStyle(
              color: adminDark,

              fontSize: 18,

              fontWeight: FontWeight.bold,
            ),
          ),

          centerTitle: true,

          backgroundColor: Colors.white,

          foregroundColor: adminDark,

          surfaceTintColor: Colors.white,

          elevation: 0,

          actions: [
            const NurseryNotificationBell(isAdmin: true),

            IconButton(
              tooltip: _adminTranslate('تسجيل الخروج'),

              icon: const Icon(Icons.logout_rounded, color: adminColor),

              onPressed: () async {
                await FirebaseAuth.instance.signOut();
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

          child: FutureBuilder<bool>(
            future: isActiveAdmin(),

            builder: (context, permission) {
              if (permission.hasError) {
                return Center(
                  child: Text(_adminTranslate('تعذر التحقق من صلاحية الإدارة')),
                );
              }

              if (!permission.hasData) {
                return Center(
                  child: CircularProgressIndicator(color: adminColor),
                );
              }

              if (permission.data != true) {
                return Center(
                  child: Text(_adminTranslate('غير مصرح لك بعرض لوحة الإدارة')),
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 160),

                children: [
                  _welcomeCard(email),

                  const SizedBox(height: 16),

                  Text(
                    _adminTranslate('خدمات الإدارة'),

                    style: TextStyle(
                      color: adminDark,

                      fontSize: 19,

                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    _adminTranslate('اختاري الخدمة التي تريدين إدارتها'),

                    style: TextStyle(color: adminSecondary, fontSize: 12),
                  ),

                  const SizedBox(height: 16),

                  _serviceCard(
                    context: context,

                    icon: Icons.child_care_rounded,

                    title: _adminTranslate('طلبات استلام الأطفال'),

                    subtitle: _adminTranslate(
                      'مراجعة الطلبات وقبولها أو رفضها وتأكيد التسليم',
                    ),

                    screen: const AdminPickupRequestsScreen(),
                  ),

                  
                  _serviceCard(
                    context: context,

                    icon: Icons.forum_outlined,

                    title: _adminTranslate('رسائل أولياء الأمور'),

                    subtitle: _adminTranslate(
                      'استقبال الرسائل والرد على أولياء الأمور',
                    ),

                    screen: const AdminMessagesScreen(),

                    trailing: _unreadBadge(),
                  ),

                  _serviceCard(
                    context: context,

                    icon: Icons.insights_rounded,

                    title: _adminTranslate('مركز المتابعة الذكي'),

                    subtitle: _adminTranslate(
                      'التحليلات وحركة الاستلام والأمان ومساعد Gemini',
                    ),

                    screen: const AnalyticsDashboardScreen(),
                  ),
                ],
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

class AdminPickupRequestsScreen extends StatefulWidget {
  const AdminPickupRequestsScreen({super.key});

  @override
  State<AdminPickupRequestsScreen> createState() =>
      _AdminPickupRequestsScreenState();
}

class _AdminPickupRequestsScreenState extends State<AdminPickupRequestsScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  late final Future<bool> adminCheck = isActiveAdmin();

  String? busy;

  String selectedFilter = 'all';

  String _status(String? status) {
    switch (status) {
      case 'pending':
      case 'pending_review':
        return _adminTranslate('بانتظار المراجعة');

      case 'approved':
        return _adminTranslate('تمت الموافقة');

      case 'rejected':
        return _adminTranslate('تم الرفض');

      case 'awaiting_parent_confirmation':
        return _adminTranslate('بانتظار تأكيد ولي الأمر');

      case 'completed':
        return _adminTranslate('تم التسليم');

      case 'cancelled':
        return _adminTranslate('ملغي');

      default:
        return status ?? _adminTranslate('غير محدد');
    }
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'pending':
      case 'pending_review':
        return adminWarning;

      case 'approved':
        return adminColor;

      case 'completed':
        return adminSuccess;

      case 'rejected':
      case 'cancelled':
        return adminDanger;

      default:
        return adminSecondary;
    }
  }

  IconData _statusIcon(String? status) {
    switch (status) {
      case 'pending':
      case 'pending_review':
        return Icons.hourglass_top_rounded;

      case 'approved':
        return Icons.task_alt_rounded;

      case 'rejected':
        return Icons.cancel_outlined;

      case 'completed':
        return Icons.check_circle_rounded;

      case 'cancelled':
        return Icons.block_outlined;

      default:
        return Icons.info_outline;
    }
  }

  Future<void> _decide(
    QueryDocumentSnapshot<Map<String, dynamic>> request,

    bool accept,
  ) async {
    if (busy != null) return;

    final confirmed = await showDialog<bool>(
      context: context,

      builder: (dialogContext) => AlertDialog(
        title: Text(
          accept
              ? _adminTranslate('الموافقة على طلب الاستلام')
              : _adminTranslate('رفض طلب الاستلام'),
        ),

        content: Text(
          accept
              ? _adminTranslate(
                  'هل تريدين الموافقة على الطلب؟ '
                  'الموافقة لا تعني تسليم الطفل.',
                )
              : _adminTranslate('هل تريدين رفض طلب الاستلام؟'),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),

            child: Text(_adminTranslate('إلغاء')),
          ),

          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: accept ? adminColor : adminDanger,
            ),

            onPressed: () => Navigator.pop(dialogContext, true),

            child: Text(
              accept
                  ? _adminTranslate('تأكيد الموافقة')
                  : _adminTranslate('تأكيد الرفض'),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => busy = request.id);

    try {
      if (!await isActiveAdmin()) {
        throw StateError(_adminTranslate('هذه العملية متاحة للإدارة فقط'));
      }

      final adminId = FirebaseAuth.instance.currentUser?.uid;

      if (adminId == null) {
        throw StateError(_adminTranslate('انتهت جلسة تسجيل الدخول'));
      }

      await NurseryApi.post(
        '/admin/handover/${request.id}/decision',

        fields: {'decision': accept ? 'approved' : 'rejected'},
        asForm: true,
      );

      if (!mounted) return;

      adminSnack(
        context,

        accept
            ? _adminTranslate('تمت الموافقة على طلب الاستلام')
            : _adminTranslate('تم رفض طلب الاستلام'),
      );
    } catch (e) {
      if (mounted) {
        adminSnack(context, _adminTranslate('تعذر معالجة الطلب: $e'));
      }
    } finally {
      if (mounted) {
        setState(() => busy = null);
      }
    }
  }

  // ===================================================

  

  // ===================================================

  Future<void> _completeHandover(
    QueryDocumentSnapshot<Map<String, dynamic>> request,
  ) async {
    if (busy != null) return;

    setState(() => busy = request.id);

    try {
      if (!await isActiveAdmin()) {
        throw StateError(
          _adminTranslate(
            '\u0647\u0630\u0647 \u0627\u0644\u0639\u0645\u0644\u064a\u0629 \u0644\u0644\u0625\u062f\u0627\u0631\u0629 \u0641\u0642\u0637',
          ),
        );
      }

      final adminId = FirebaseAuth.instance.currentUser?.uid;

      if (adminId == null) {
        throw StateError(
          _adminTranslate(
            '\u064a\u062c\u0628 \u062a\u0633\u062c\u064a\u0644 \u0627\u0644\u062f\u062e\u0648\u0644',
          ),
        );
      }

      await NurseryApi.post(
        '/admin/handover/${request.id}/confirm-delivery',
        asForm: true,
      );

      if (mounted) {
        adminSnack(
          context,
          _adminTranslate(
            '\u062a\u0645 \u0625\u0631\u0633\u0627\u0644 \u062a\u0623\u0643\u064a\u062f \u0627\u0644\u062a\u0633\u0644\u064a\u0645 \u0644\u0648\u0644\u064a \u0627\u0644\u0623\u0645\u0631',
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        adminSnack(
          context,
          _adminTranslate(
            '\u062a\u0639\u0630\u0631 \u062a\u0633\u062c\u064a\u0644 \u0627\u0644\u062a\u0633\u0644\u064a\u0645: $e',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = null);
      }
    }
  }

  Widget _statusBadge(String? status) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),

      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),

        borderRadius: BorderRadius.circular(12),
      ),

      child: Row(
        mainAxisSize: MainAxisSize.min,

        children: [
          Icon(_statusIcon(status), color: color, size: 16),

          const SizedBox(width: 6),

          Text(
            _status(status),

            style: TextStyle(
              color: color,

              fontSize: 12,

              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _requestCard(QueryDocumentSnapshot<Map<String, dynamic>> request) {
    final data = request.data();

    final status = data['status']?.toString();

    final isPending = status == 'pending_review';

    final isApproved = status == 'approved';

    final isCompleted =
        status == 'completed' || status == 'awaiting_parent_confirmation';

    final childName =
        data['childName']?.toString() ?? _adminTranslate('طفل غير محدد');

    final parentOnWay = data['parentOnWay'] == true;


    final receiptConfirmed = data['parentReceiptConfirmed'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),

      padding: const EdgeInsets.all(17),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(18),

        border: Border.all(color: adminBorder),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Container(
                width: 48,

                height: 48,

                decoration: BoxDecoration(
                  color: adminSoft,

                  borderRadius: BorderRadius.circular(13),
                ),

                child: const Icon(
                  Icons.child_care_rounded,

                  color: adminColor,

                  size: 26,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Text(
                  childName,

                  style: const TextStyle(
                    color: adminDark,

                    fontSize: 16,

                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          _statusBadge(status),

          const Divider(height: 28),

          adminInfoRow(
            Icons.schedule_outlined,

            _adminTranslate('وقت الطلب'),

            adminFormatDate(data['createdAt']),
          ),

          if (data['pickupTimeLabel'] != null)
            adminInfoRow(
              Icons.schedule_outlined,

              _adminTranslate('موعد حضور ولي الأمر'),

              data['pickupTimeLabel'],
            ),

          if (data['pickupExpectedAt'] != null)
            adminInfoRow(
              Icons.access_time_rounded,

              _adminTranslate('الوقت المتوقع'),

              adminFormatDate(data['pickupExpectedAt']),
            ),

          adminInfoRow(
            Icons.tag_rounded,
            _adminTranslate('رقم الطلب'),
            request.id,
          ),

          if (data['reviewedAt'] != null)
            adminInfoRow(
              Icons.event_available_outlined,

              _adminTranslate('وقت القرار'),

              adminFormatDate(data['reviewedAt']),
            ),

          if (isApproved || isCompleted) ...[
            const Divider(height: 25),

            Text(
              _adminTranslate('متابعة الاستلام'),

              style: TextStyle(
                color: adminDark,

                fontSize: 14,

                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),


            adminInfoRow(
              Icons.directions_car_outlined,

              _adminTranslate('حالة ولي الأمر'),

              parentOnWay
                  ? _adminTranslate('ولي الأمر في الطريق')
                  : _adminTranslate('لم يؤكد الانطلاق'),
            ),

            if (data['faceVerificationStatus'] != null)
              adminInfoRow(
                Icons.face_outlined,

                _adminTranslate('نتيجة التحقق بالوجه'),

                data['faceVerificationStatus'].toString(),
              ),
          ],

          if (isCompleted) ...[
            const Divider(height: 25),

            Row(
              children: [
                Icon(
                  receiptConfirmed
                      ? Icons.verified_rounded
                      : Icons.pending_actions_rounded,

                  color: receiptConfirmed ? adminSuccess : adminWarning,
                ),

                const SizedBox(width: 9),

                Expanded(
                  child: Text(
                    receiptConfirmed
                        ? _adminTranslate('أكد ولي الأمر استلام الطفل')
                        : _adminTranslate('بانتظار تأكيد ولي الأمر'),

                    style: TextStyle(
                      color: receiptConfirmed ? adminSuccess : adminWarning,

                      fontWeight: FontWeight.bold,

                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),

            if (data['completedAt'] != null)
              adminInfoRow(
                Icons.access_time_rounded,

                _adminTranslate('وقت التسليم'),

                adminFormatDate(data['completedAt']),
              ),

            if (receiptConfirmed && data['parentReceiptConfirmedAt'] != null)
              adminInfoRow(
                Icons.verified_outlined,

                _adminTranslate('وقت تأكيد ولي الأمر'),

                adminFormatDate(data['parentReceiptConfirmedAt']),
              ),
          ],

          if (busy == request.id) ...[
            const SizedBox(height: 12),

            const LinearProgressIndicator(color: adminColor),
          ],

          if (isPending) ...[
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy != null
                        ? null
                        : () => _decide(request, true),

                    icon: const Icon(Icons.check_circle_outline, size: 19),

                    label: Text(_adminTranslate('موافقة')),

                    style: FilledButton.styleFrom(
                      backgroundColor: adminColor,

                      foregroundColor: Colors.white,

                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy != null
                        ? null
                        : () => _decide(request, false),

                    icon: const Icon(Icons.cancel_outlined, size: 19),

                    label: Text(_adminTranslate('رفض')),

                    style: OutlinedButton.styleFrom(
                      foregroundColor: adminDanger,

                      side: const BorderSide(color: adminDanger),

                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (isApproved) ...[
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,

              child: FilledButton.icon(
                onPressed: busy != null
                    ? null
                    : () => _completeHandover(request),

                icon: const Icon(Icons.how_to_reg_rounded),

                label: Text(_adminTranslate('تم التسليم')),

                style: FilledButton.styleFrom(
                  backgroundColor: adminSuccess,

                  foregroundColor: Colors.white,

                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),

            const SizedBox(height: 8),

            Text(
              _adminTranslate(
                'يستخدم زر تم التسليم بعد التحقق '
                'من الهوية وتسليم الطفل فعليًا.',
              ),

              style: TextStyle(
                color: adminSecondary,

                fontSize: 11,

                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  
  Widget _smartGuardPanel(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> requests,
  ) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('verification_logs')
          .where('verificationType', isEqualTo: 'parent_pickup')
          .snapshots(),
      builder: (context, snapshot) {
        final failures = <String, int>{};
        if (snapshot.hasData) {
          final now = DateTime.now();
          final schoolStart = DateTime(now.year, now.month, now.day, 7);
          final schoolEnd = DateTime(now.year, now.month, now.day, 16);
          for (final log in snapshot.data!.docs) {
            final data = log.data();
            final parentId = data['parentId']?.toString();
            final when = data['createdAt'];
            if (parentId == null ||
                parentId.isEmpty ||
                when is! Timestamp ||
                data['result'] != 'no_match' ||
                (when.toDate().isBefore(schoolStart) ||
                    !when.toDate().isBefore(schoolEnd))) {
              continue;
            }
            failures[parentId] = (failures[parentId] ?? 0) + 1;
          }
        }
        final flagged = failures.values.where((failureCount) => failureCount >= 3).length;
        final affected = requests.where((request) {
          final data = request.data();
          return data['status'] == 'pending_review' &&
              (failures[data['parentId']?.toString()] ?? 0) >= 3;
        }).toList();
        return adminPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, color: adminColor, size: 28),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _adminTranslate('الحارس الذكي للاستلام'),
                          style: TextStyle(
                            color: adminDark,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          _adminTranslate(
                            'تنبيهات مرتبطة بطلبات أولياء الأمور',
                          ),
                          style: TextStyle(color: adminSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (snapshot.hasError)
                Text(
                  _adminTranslate(
                    'تعذر قراءة سجلات التحقق؛ حالة الأمان غير معروفة',
                  ),
                  style: TextStyle(color: adminDanger),
                )
              else if (!snapshot.hasData)
                const LinearProgressIndicator()
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: _guardCount(
                        _adminTranslate('حسابات تحتاج مراجعة'),
                        flagged,
                        Icons.warning_amber_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _guardCount(
                        _adminTranslate('طلبات مرتبطة بتنبيه'),
                        affected.length,
                        Icons.assignment_late_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (flagged == 0)
                  Text(
                    _adminTranslate(
                      'لا توجد محاولات عدم مطابقة متكررة في السجلات المتاحة خلال اليوم الدراسي (٧ ص – ٤ م).',
                    ),
                    style: TextStyle(color: adminSuccess, fontSize: 12),
                  )
                else ...[
                  Text(
                    _adminTranslate('تنبيهات للمراجعة اليدوية'),
                    style: TextStyle(
                      color: adminWarning,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  for (final request in affected)
                    _guardParentAlert(
                      parentId: request.data()['parentId']?.toString() ?? '',
                      childName:
                          request.data()['childName']?.toString() ??
                          _adminTranslate('طفل غير محدد'),
                      requestId: request.id,
                      failedCount:
                          failures[request.data()['parentId']?.toString()] ?? 0,
                    ),
                  if (affected.isEmpty)
                    Text(
                      _adminTranslate(
                        'توجد حسابات تحتاج مراجعة، دون طلبات معلقة مرتبطة بها.',
                      ),
                      style: TextStyle(fontSize: 12),
                    ),
                ],
              ],
              const SizedBox(height: 12),
              Text(
                _adminTranslate(
                  'مؤشرات الحارس للمساعدة فقط؛ لا تثبت انتحال الهوية '
                  'ولا تسمح بالموافقة أو التسليم تلقائيًا.',
                ),
                style: TextStyle(color: adminSecondary, fontSize: 11),
              ),
            ],
          ),
        );
      },
    );
  }

  
  Widget _guardParentAlert({
    required String parentId,
    required String childName,
    required String requestId,
    required int failedCount,
  }) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: db.collection('parents').doc(parentId).get(),
      builder: (context, parentSnapshot) {
        String parentName = _adminTranslate('جاري تحميل اسم ولي الأمر...');
        if (parentSnapshot.hasError) {
          parentName = _adminTranslate('تعذر قراءة اسم ولي الأمر');
        } else if (parentSnapshot.hasData) {
          final parent = parentSnapshot.data!.data();
          final rawName = parent?['fullName'] ?? parent?['name'];
          parentName = rawName is String && rawName.trim().isNotEmpty
              ? rawName.trim()
              : _adminTranslate('اسم ولي الأمر غير مسجل');
        }
        return Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8EE),
            border: Border.all(color: const Color(0xFFE9D4B5)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.person_search_outlined, color: adminWarning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _adminTranslate('ولي الأمر: $parentName'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: adminDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                _adminTranslate('الطفل: $childName'),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 5),
              Text(
                _adminTranslate(
                  'محاولات تحقق غير متطابقة خلال اليوم الدراسي (٧ ص – ٤ م): $failedCount',
                ),
                style: const TextStyle(fontSize: 12, color: adminWarning),
              ),
              const SizedBox(height: 9),
              TextButton.icon(
                onPressed: () {
                  
                  showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: Text(_adminTranslate('تفاصيل التنبيه')),
                      content: Text(
                        _adminTranslate(
                          'ولي الأمر: $parentName\nالطفل: $childName\n'
                          'رقم الطلب: $requestId\n'
                          'عدد محاولات عدم المطابقة: $failedCount\n\n'
                          'راجعي هوية المستلم وصلاحيته يدويًا قبل التسليم.',
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(_adminTranslate('إغلاق')),
                        ),
                      ],
                    ),
                  );
                },
                icon: const Icon(Icons.info_outline, size: 18),
                label: Text(_adminTranslate('عرض تفاصيل التنبيه')),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _guardCount(String label, int count, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: adminSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: adminWarning, size: 22),
          const SizedBox(height: 5),
          Text(
            '$count',
            style: const TextStyle(
              fontSize: 22,
              color: adminDark,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: adminSecondary),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard({
    required String label,

    required int value,

    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),

        decoration: BoxDecoration(
          color: Colors.white,

          borderRadius: BorderRadius.circular(15),

          border: Border.all(color: adminBorder),
        ),

        child: Column(
          children: [
            Icon(icon, color: adminColor, size: 22),

            const SizedBox(height: 8),

            Text(
              '$value',

              style: const TextStyle(
                color: adminDark,

                fontSize: 23,

                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              label,

              textAlign: TextAlign.center,

              style: const TextStyle(color: adminSecondary, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final selected = selectedFilter == value;

    return ChoiceChip(
      label: Text(label),

      selected: selected,

      showCheckmark: false,

      selectedColor: adminSoft,

      backgroundColor: Colors.white,

      side: BorderSide(color: selected ? adminColor : adminBorder),

      labelStyle: TextStyle(
        color: selected ? adminColor : adminSecondary,

        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
      ),

      onSelected: (_) {
        setState(() => selectedFilter = value);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,

      child: Scaffold(
        backgroundColor: adminBackground,

        appBar: AppBar(
          title: Text(
            _adminTranslate('طلبات استلام الأطفال'),

            style: TextStyle(
              color: adminDark,

              fontSize: 18,

              fontWeight: FontWeight.bold,
            ),
          ),

          centerTitle: true,

          backgroundColor: Colors.white,

          foregroundColor: adminDark,

          elevation: 0,

          surfaceTintColor: Colors.white,
        ),

        body: FutureBuilder<bool>(
          future: adminCheck,

          builder: (context, permission) {
            if (permission.hasError) {
              return Center(
                child: Text(_adminTranslate('تعذر التحقق من صلاحية الإدارة')),
              );
            }

            if (!permission.hasData) {
              return Center(
                child: CircularProgressIndicator(color: adminColor),
              );
            }

            if (permission.data != true) {
              return Center(
                child: Text(_adminTranslate('غير مصرح لك بعرض الطلبات')),
              );
            }

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db
                  .collection('handover_logs')
                  .where('requestSource', isEqualTo: 'parent')
                  .snapshots(),

              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(_adminTranslate('تعذر تحميل طلبات الاستلام')),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: adminColor),
                  );
                }

                final requests =
                    List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
                      snapshot.data!.docs,
                    );

                requests.sort((a, b) {
                  final aStatus = a.data()['status']?.toString();

                  final bStatus = b.data()['status']?.toString();

                  if (aStatus == 'pending_review' &&
                      bStatus != 'pending_review') {
                    return -1;
                  }

                  if (bStatus == 'pending_review' &&
                      aStatus != 'pending_review') {
                    return 1;
                  }

                  return adminToDate(b.data()['createdAt'])
                      .compareTo(adminToDate(a.data()['createdAt']));
                });

                final pending = requests.where((r) {
                  return r.data()['status'] == 'pending_review';
                }).length;

                final approved = requests.where((r) {
                  final status = r.data()['status'];
                  return status == 'approved' ||
                      status == 'completed' ||
                      status == 'awaiting_parent_confirmation';
                }).length;

                final rejected = requests.where((r) {
                  return r.data()['status'] == 'rejected';
                }).length;

                final completed = requests.where((r) {
                  final status = r.data()['status'];
                  return status == 'completed' ||
                      status == 'awaiting_parent_confirmation';
                }).length;

                final filtered = requests.where((r) {
                  if (selectedFilter == 'all') return true;

                  final status = r.data()['status'];
                  if (selectedFilter == 'approved') {
                    return status == 'approved' ||
                        status == 'completed' ||
                        status == 'awaiting_parent_confirmation';
                  }
                  if (selectedFilter == 'completed') {
                    return status == 'completed' ||
                        status == 'awaiting_parent_confirmation';
                  }

                  return status == selectedFilter;
                }).toList();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),

                  children: [
                    _smartGuardPanel(requests),
                    const SizedBox(height: 18),
                    adminPanel(
                      padding: const EdgeInsets.all(20),

                      child: Row(
                        children: [
                          Icon(
                            Icons.assignment_turned_in_outlined,

                            color: adminColor,

                            size: 30,
                          ),

                          SizedBox(width: 14),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,

                              children: [
                                Text(
                                  _adminTranslate('متابعة طلبات الاستلام'),

                                  style: TextStyle(
                                    color: adminDark,

                                    fontSize: 17,

                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                SizedBox(height: 6),

                                Text(
                                  _adminTranslate(
                                    'عرض الطلبات ومراجعتها مباشرة',
                                  ),

                                  style: TextStyle(
                                    color: adminSecondary,

                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    Row(
                      children: [
                        _summaryCard(
                          label: _adminTranslate('الإجمالي'),

                          value: requests.length,

                          icon: Icons.inventory_2_outlined,
                        ),

                        const SizedBox(width: 8),

                        _summaryCard(
                          label: _adminTranslate('قيد المراجعة'),

                          value: pending,

                          icon: Icons.hourglass_top_rounded,
                        ),

                        const SizedBox(width: 8),

                        _summaryCard(
                          label: _adminTranslate('موافق عليها'),

                          value: approved,

                          icon: Icons.task_alt_rounded,
                        ),

                        const SizedBox(width: 8),

                        _summaryCard(
                          label: _adminTranslate('مرفوضة'),

                          value: rejected,

                          icon: Icons.cancel_outlined,
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    adminPanel(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline,

                            color: adminSuccess,
                          ),

                          const SizedBox(width: 10),

                          Expanded(
                            child: Text(
                              _adminTranslate('طلبات تم تسليمها'),

                              style: TextStyle(
                                color: adminDark,

                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                          Text(
                            '$completed',

                            style: const TextStyle(
                              color: adminSuccess,

                              fontSize: 20,

                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 25),

                    Text(
                      _adminTranslate('قائمة الطلبات'),

                      style: TextStyle(
                        color: adminDark,

                        fontSize: 18,

                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Wrap(
                      spacing: 8,

                      runSpacing: 6,

                      children: [
                        _filterChip(_adminTranslate('الكل'), 'all'),

                        _filterChip(
                          _adminTranslate('قيد المراجعة'),
                          'pending_review',
                        ),

                        _filterChip(
                          _adminTranslate('الموافق عليها'),
                          'approved',
                        ),

                        _filterChip(_adminTranslate('المرفوضة'), 'rejected'),

                        _filterChip(_adminTranslate('تم التسليم'), 'completed'),
                      ],
                    ),

                    const SizedBox(height: 18),

                    if (filtered.isEmpty)
                      adminPanel(
                        padding: const EdgeInsets.all(35),

                        child: Column(
                          children: [
                            Icon(
                              Icons.inbox_outlined,

                              color: adminSecondary,

                              size: 40,
                            ),

                            SizedBox(height: 12),

                            Text(
                              _adminTranslate('لا توجد طلبات في هذا القسم'),

                              style: TextStyle(color: adminSecondary),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final request in filtered) _requestCard(request),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// =====================================================



// =====================================================

class AdminMessagesScreen extends StatefulWidget {
  const AdminMessagesScreen({super.key});

  @override
  State<AdminMessagesScreen> createState() => _AdminMessagesScreenState();
}

class _AdminMessagesScreenState extends State<AdminMessagesScreen> {
  late final Future<bool> adminCheck = isActiveAdmin();

  final FirebaseFirestore db = FirebaseFirestore.instance;

  Future<String> _parentName(String parentId) async {
    try {
      final doc = await db.collection('parents').doc(parentId).get();

      final data = doc.data();

      if (data == null) return _adminTranslate('ولي الأمر');

      final name =
          (data['fullName'] ?? data['name'] ?? _adminTranslate('ولي الأمر'))
              .toString();

      return name;
    } catch (_) {
      return _adminTranslate('ولي الأمر');
    }
  }

  Widget _conversationCard({
    required String parentId,

    required List<QueryDocumentSnapshot<Map<String, dynamic>>> messages,
  }) {
    messages.sort((a, b) {
      return adminToDate(b.data()['createdAt'])
          .compareTo(adminToDate(a.data()['createdAt']));
    });

    final latest = messages.first.data();

    final unread = messages.where((doc) {
      final data = doc.data();

      return data['senderRole'] == 'parent' && data['readByAdmin'] != true;
    }).length;

    return FutureBuilder<String>(
      future: _parentName(parentId),

      builder: (context, snapshot) {
        final name = snapshot.data ?? _adminTranslate('ولي الأمر');

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),

          child: Material(
            color: Colors.white,

            borderRadius: BorderRadius.circular(18),

            child: InkWell(
              borderRadius: BorderRadius.circular(18),

              onTap: () {
                Navigator.push(
                  context,

                  MaterialPageRoute(
                    builder: (_) =>
                        AdminChatScreen(parentId: parentId, parentName: name),
                  ),
                );
              },

              child: Container(
                padding: const EdgeInsets.all(16),

                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),

                  border: Border.all(color: adminBorder),
                ),

                child: Row(
                  children: [
                    Container(
                      width: 49,

                      height: 49,

                      decoration: BoxDecoration(
                        color: adminSoft,

                        borderRadius: BorderRadius.circular(14),
                      ),

                      child: const Icon(
                        Icons.person_outline_rounded,

                        color: adminColor,

                        size: 26,
                      ),
                    ),

                    const SizedBox(width: 13),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          Text(
                            name,

                            style: const TextStyle(
                              color: adminDark,

                              fontWeight: FontWeight.bold,

                              fontSize: 15,
                            ),
                          ),

                          const SizedBox(height: 5),

                          Text(
                            latest['message']?.toString() ?? '',

                            maxLines: 2,

                            overflow: TextOverflow.ellipsis,

                            style: const TextStyle(
                              color: adminSecondary,

                              fontSize: 12,
                            ),
                          ),

                          const SizedBox(height: 7),

                          Text(
                            adminFormatDate(latest['createdAt']),

                            style: const TextStyle(
                              color: adminSecondary,

                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (unread > 0)
                      Container(
                        padding: const EdgeInsets.all(8),

                        decoration: const BoxDecoration(
                          color: adminDanger,

                          shape: BoxShape.circle,
                        ),

                        child: Text(
                          '$unread',

                          style: const TextStyle(
                            color: Colors.white,

                            fontSize: 11,

                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                    const SizedBox(width: 8),

                    const Icon(
                      Icons.arrow_back_ios_new_rounded,

                      color: adminColor,

                      size: 15,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,

      child: Scaffold(
        backgroundColor: adminBackground,

        appBar: AppBar(
          title: Text(
            _adminTranslate('رسائل أولياء الأمور'),

            style: TextStyle(
              color: adminDark,

              fontSize: 18,

              fontWeight: FontWeight.bold,
            ),
          ),

          centerTitle: true,

          backgroundColor: Colors.white,

          foregroundColor: adminDark,

          surfaceTintColor: Colors.white,

          elevation: 0,
        ),

        body: FutureBuilder<bool>(
          future: adminCheck,

          builder: (context, permission) {
            if (permission.hasError) {
              return Center(
                child: Text(_adminTranslate('تعذر التحقق من صلاحية الإدارة')),
              );
            }

            if (!permission.hasData) {
              return Center(
                child: CircularProgressIndicator(color: adminColor),
              );
            }

            if (permission.data != true) {
              return Center(
                child: Text(_adminTranslate('غير مصرح لك بعرض الرسائل')),
              );
            }

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('admin_messages').snapshots(),

              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      _adminTranslate(
                        'تعذر تحميل الرسائل. '
                        'تحققي من صلاحيات Firebase.',
                      ),

                      textAlign: TextAlign.center,
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: adminColor),
                  );
                }

                final groups =
                    <
                      String,

                      List<QueryDocumentSnapshot<Map<String, dynamic>>>
                    >{};

                for (final doc in snapshot.data!.docs) {
                  final parentId = doc.data()['parentId']?.toString();

                  if (parentId == null || parentId.isEmpty) {
                    continue;
                  }

                  groups.putIfAbsent(parentId, () => []).add(doc);
                }

                if (groups.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,

                      children: [
                        Icon(
                          Icons.mark_chat_unread_outlined,

                          color: adminColor,

                          size: 48,
                        ),

                        SizedBox(height: 14),

                        Text(
                          _adminTranslate('لا توجد رسائل حتى الآن'),

                          style: TextStyle(
                            color: adminDark,

                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        SizedBox(height: 7),

                        Text(
                          _adminTranslate('ستظهر هنا رسائل أولياء الأمور'),

                          style: TextStyle(color: adminSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  );
                }

                final parentIds = groups.keys.toList();

                parentIds.sort((a, b) {
                  DateTime latest(String id) {
                    final docs = groups[id]!;

                    DateTime result = DateTime(1970);

                    for (final doc in docs) {
                      final date = adminToDate(doc.data()['createdAt']);

                      if (date.isAfter(result)) {
                        result = date;
                      }
                    }

                    return result;
                  }

                  return latest(b).compareTo(latest(a));
                });

                final unreadTotal = snapshot.data!.docs.where((doc) {
                  final data = doc.data();

                  return data['senderRole'] == 'parent' &&
                      data['readByAdmin'] != true;
                }).length;

                return ListView(
                  padding: const EdgeInsets.all(18),

                  children: [
                    adminPanel(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.forum_outlined,

                            color: adminColor,

                            size: 30,
                          ),

                          const SizedBox(width: 13),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,

                              children: [
                                Text(
                                  _adminTranslate('محادثات أولياء الأمور'),

                                  style: TextStyle(
                                    color: adminDark,

                                    fontSize: 16,

                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                SizedBox(height: 5),

                                Text(
                                  _adminTranslate(
                                    'الرسائل والردود تظهر مباشرة',
                                  ),

                                  style: TextStyle(
                                    color: adminSecondary,

                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 15),

                    Row(
                      children: [
                        Expanded(
                          child: adminPanel(
                            child: Column(
                              children: [
                                Text(
                                  '${parentIds.length}',

                                  style: const TextStyle(
                                    color: adminColor,

                                    fontSize: 25,

                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                const SizedBox(height: 5),

                                Text(
                                  _adminTranslate('المحادثات'),

                                  style: TextStyle(
                                    color: adminSecondary,

                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(width: 10),

                        Expanded(
                          child: adminPanel(
                            child: Column(
                              children: [
                                Text(
                                  '$unreadTotal',

                                  style: const TextStyle(
                                    color: adminDanger,

                                    fontSize: 25,

                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                const SizedBox(height: 5),

                                Text(
                                  _adminTranslate('غير المقروءة'),

                                  style: TextStyle(
                                    color: adminSecondary,

                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    Text(
                      _adminTranslate('المحادثات'),

                      style: TextStyle(
                        color: adminDark,

                        fontSize: 18,

                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    for (final parentId in parentIds)
                      _conversationCard(
                        parentId: parentId,

                        messages: groups[parentId]!,
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// =====================================================



// =====================================================

class AdminChatScreen extends StatefulWidget {
  const AdminChatScreen({
    super.key,

    required this.parentId,

    required this.parentName,
  });

  final String parentId;

  final String parentName;

  @override
  State<AdminChatScreen> createState() => _AdminChatScreenState();
}

class _AdminChatScreenState extends State<AdminChatScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  final TextEditingController controller = TextEditingController();

  late final Future<bool> adminCheck = isActiveAdmin();

  bool sending = false;

  bool markingRead = false;

  @override
  void dispose() {
    controller.dispose();

    super.dispose();
  }

  // ===================================================

  

  // ===================================================

  Future<void> _markMessagesRead(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> messages,
  ) async {
    if (markingRead) return;

    final unread = messages.where((doc) {
      final data = doc.data();

      return data['senderRole'] == 'parent' && data['readByAdmin'] != true;
    }).toList();

    if (unread.isEmpty) return;

    markingRead = true;

    try {
      if (!await isActiveAdmin()) return;

      

      for (int start = 0; start < unread.length; start += 400) {
        final end = (start + 400 < unread.length) ? start + 400 : unread.length;

        final batch = db.batch();

        for (final doc in unread.sublist(start, end)) {
          batch.update(doc.reference, {
            'readByAdmin': true,

            'readByAdminAt': FieldValue.serverTimestamp(),
          });
        }

        await batch.commit();
      }
    } catch (_) {
      
    } finally {
      markingRead = false;
    }
  }

  // ===================================================

  

  // ===================================================

  Widget _suggestedReplies() {
    final suggestions = <String>[
      AppLanguage.isEnglish.value
          ? 'Your request has been received.'
          : 'تم استلام طلبك بنجاح.',
      AppLanguage.isEnglish.value
          ? 'Please wait for request confirmation.'
          : 'يرجى الانتظار حتى تأكيد الطلب.',
      AppLanguage.isEnglish.value
          ? 'Thank you for contacting us.'
          : 'شكرًا لتواصلك معنا.',
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => ActionChip(
          label: Text(suggestions[index]),
          backgroundColor: adminSoft,
          side: const BorderSide(color: adminBorder),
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

  Future<void> _sendReply() async {
    final message = controller.text.trim();

    if (message.isEmpty || sending) return;

    if (message.length > 1000) {
      adminSnack(context, _adminTranslate('الرسالة طويلة جدًا'));

      return;
    }

    setState(() => sending = true);

    try {
      if (!await isActiveAdmin()) {
        throw StateError(_adminTranslate('غير مصرح بإرسال الرد'));
      }

      final uid = FirebaseAuth.instance.currentUser?.uid;

      if (uid == null) {
        throw StateError(_adminTranslate('يجب تسجيل الدخول'));
      }

      await NurseryApi.post(
        '/admin/messages/send',

        fields: {'parent_id': widget.parentId, 'message': message},
        asForm: true,
      );

      controller.clear();

      if (mounted) {
        adminSnack(context, _adminTranslate('تم إرسال الرد'));
      }
    } catch (e) {
      if (mounted) {
        adminSnack(context, _adminTranslate('تعذر إرسال الرد: $e'));
      }
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  Widget _bubble(Map<String, dynamic> data) {
    final fromAdmin = data['senderRole'] == 'admin';

    return Align(
      alignment: fromAdmin ? Alignment.centerRight : Alignment.centerLeft,

      child: Container(
        constraints: const BoxConstraints(maxWidth: 310),

        margin: const EdgeInsets.only(bottom: 11),

        padding: const EdgeInsets.all(14),

        decoration: BoxDecoration(
          color: fromAdmin ? adminSoft : Colors.white,

          borderRadius: BorderRadius.circular(16),

          border: Border.all(color: adminBorder),
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            Text(
              fromAdmin ? _adminTranslate('الإدارة') : widget.parentName,

              style: const TextStyle(
                color: adminColor,

                fontWeight: FontWeight.bold,

                fontSize: 12,
              ),
            ),

            const SizedBox(height: 7),

            Text(
              data['message']?.toString() ?? '',

              style: const TextStyle(
                color: adminDark,

                fontSize: 13,

                height: 1.5,
              ),
            ),

            const SizedBox(height: 7),

            Text(
              adminFormatDate(data['createdAt']),

              style: const TextStyle(color: adminSecondary, fontSize: 10),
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
        backgroundColor: adminBackground,

        appBar: AppBar(
          title: Column(
            children: [
              Text(
                widget.parentName,

                style: const TextStyle(
                  color: adminDark,

                  fontSize: 17,

                  fontWeight: FontWeight.bold,
                ),
              ),

              Text(
                _adminTranslate('محادثة ولي الأمر'),

                style: TextStyle(color: adminSecondary, fontSize: 11),
              ),
            ],
          ),

          centerTitle: true,

          backgroundColor: Colors.white,

          foregroundColor: adminDark,

          surfaceTintColor: Colors.white,

          elevation: 0,
        ),

        body: FutureBuilder<bool>(
          future: adminCheck,

          builder: (context, permission) {
            if (permission.hasError) {
              return Center(
                child: Text(_adminTranslate('تعذر التحقق من صلاحية الإدارة')),
              );
            }

            if (!permission.hasData) {
              return Center(
                child: CircularProgressIndicator(color: adminColor),
              );
            }

            if (permission.data != true) {
              return Center(
                child: Text(_adminTranslate('غير مصرح بعرض المحادثة')),
              );
            }

            return Column(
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
                          child: Text(_adminTranslate('تعذر تحميل المحادثة')),
                        );
                      }

                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: adminColor),
                        );
                      }

                      final messages = snapshot.data!.docs.toList();

                      messages.sort((a, b) {
                        return adminToDate(a.data()['createdAt'])
                            .compareTo(adminToDate(b.data()['createdAt']));
                      });

                      

                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          _markMessagesRead(messages);
                        }
                      });

                      if (messages.isEmpty) {
                        return Center(
                          child: Text(
                            _adminTranslate('لا توجد رسائل في هذه المحادثة'),

                            style: TextStyle(color: adminSecondary),
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.all(16),

                        itemCount: messages.length,

                        itemBuilder: (context, index) {
                          return _bubble(messages[index].data());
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

                      border: Border(top: BorderSide(color: adminBorder)),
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

                                minLines: 1,

                                maxLines: 4,

                                maxLength: 1000,

                                decoration: InputDecoration(
                                  hintText: _adminTranslate(
                                    'اكتبي ردك لولي الأمر...',
                                  ),

                                  counterText: '',

                                  filled: true,

                                  fillColor: adminBackground,

                                  contentPadding: const EdgeInsets.all(13),

                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(width: 10),

                            IconButton.filled(
                              onPressed: sending ? null : _sendReply,

                              style: IconButton.styleFrom(
                                backgroundColor: adminColor,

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
            );
          },
        ),
      ),
    );
  }
}
