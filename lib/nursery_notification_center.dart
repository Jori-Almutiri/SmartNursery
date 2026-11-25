import 'app_language.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'nursery_api.dart';

class NurseryDeviceRegistration extends StatefulWidget {
  const NurseryDeviceRegistration({
    super.key,
    required this.isAdmin,
    required this.child,
  });

  final bool isAdmin;
  final Widget child;

  @override
  State<NurseryDeviceRegistration> createState() =>
      _NurseryDeviceRegistrationState();
}

class _NurseryDeviceRegistrationState extends State<NurseryDeviceRegistration> {
  StreamSubscription<String>? subscription;

  @override
  void initState() {
    super.initState();
    _register();
  }

  Future<void> _register() async {
    try {
      final messaging = FirebaseMessaging.instance;

      await messaging.requestPermission(alert: true, sound: true, badge: true);

      final token = await messaging.getToken();

      if (token != null) {
        await _send(token);
      }

      subscription = messaging.onTokenRefresh.listen((token) {
        _send(token);
      });
    } catch (e) {
      debugPrint('Push registration: $e');
    }
  }

  Future<void> _send(String token) async {
    try {
      await NurseryApi.post(
        widget.isAdmin
            ? '/admin/notifications/device'
            : '/parent/notifications/device',
        fields: {'token': token},
      );
    } catch (e) {
      debugPrint('Push token: $e');
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class NurseryNotificationBell extends StatelessWidget {
  const NurseryNotificationBell({super.key, required this.isAdmin});

  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return const SizedBox.shrink();
    }

    final collection = isAdmin ? 'admin_notifications' : 'parent_notifications';

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots(),
      builder: (context, userSnapshot) {
        final parentId = userSnapshot.data?.data()?['parentId']?.toString();

        if (!isAdmin && (parentId == null || parentId.isEmpty)) {
          return const SizedBox.shrink();
        }

        final stream = FirebaseFirestore.instance
            .collection(collection)
            .where(
              isAdmin ? 'adminId' : 'parentId',
              isEqualTo: isAdmin ? uid : parentId,
            )
            .snapshots();

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snapshot) {
            final unread =
                snapshot.data?.docs
                    .where((doc) => doc.data()['isRead'] != true)
                    .length ??
                0;

            return Stack(
              children: [
                IconButton(
                  tooltip: AppLanguage.text('مركز الإشعارات'),
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NurseryNotificationScreen(
                          isAdmin: isAdmin,
                          userId: uid,
                          parentId: parentId,
                        ),
                      ),
                    );
                  },
                ),
                if (unread > 0)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: IgnorePointer(
                      child: CircleAvatar(
                        radius: 9,
                        backgroundColor: const Color(0xFFA34D4D),
                        child: Text(
                          unread > 9 ? '9+' : '$unread',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class NurseryNotificationScreen extends StatefulWidget {
  const NurseryNotificationScreen({
    super.key,
    required this.isAdmin,
    required this.userId,
    this.parentId,
  });

  final bool isAdmin;
  final String userId;
  final String? parentId;

  @override
  State<NurseryNotificationScreen> createState() =>
      _NurseryNotificationScreenState();
}

class _NurseryNotificationScreenState extends State<NurseryNotificationScreen> {
  String _notificationTitle(String title) {
    if (!AppLanguage.isEnglish.value) return title;
    const titles = <String, String>{
      'طلب استلام جديد': 'New pickup request',
      'تمت الموافقة على طلب الاستلام': 'Pickup request approved',
      'تحديث طلب الاستلام': 'Pickup request update',
      'تأكيد الاستلام': 'Confirm pickup',
      'اكتمل التسليم': 'Handover completed',
      'ولي الأمر في الطريق': 'Parent on the way',
      'تم تسجيل صورة الوجه بنجاح': 'Face registered successfully',
    };
    return titles[title] ?? AppLanguage.text(title);
  }

  String _notificationBody(String body) {
    body = body.replaceAll('انتظر إشعار الجاهزية.', 'يمكنك تحديد وقت الوصول.')
        .replaceAll('انتظر إشعار الجاهزية', 'يمكنك تحديد وقت الوصول');
    if (!AppLanguage.isEnglish.value) return body;
    final patterns = <RegExp, String Function(String)>{
      RegExp(r'^تمت الموافقة على طلب استلام (.+?)\.\s*يمكنك تحديد وقت الوصول\.?$'): (name) => 'Pickup request for $name was approved. You can set your arrival time.',
      RegExp(r'^تم رفض طلب استلام (.+?)\.\s*تواصل مع إدارة الحضانة\.?$'): (name) => 'Pickup request for $name was rejected. Please contact the nursery administration.',
      RegExp(r'^أكدت الإدارة تسليم (.+?)\.\s*أك[ّ]?د الاستلام من التطبيق بعد استلام الطفل فعلي[ً]?ا\.?$'): (name) => 'The administration confirmed handover of $name. Confirm pickup in the app only after receiving the child.',
      RegExp(r'^تم تأكيد استلام (.+?) من الطرفين\.?$'): (name) => 'Pickup of $name was confirmed by both parties.',
      RegExp(r'^طلب استلام للطفل (.+)$'): (name) => 'New pickup request for $name',
      RegExp(r'^ولي أمر (.+?) في الطريق للاستلام\.?$'): (name) => 'The parent of $name is on the way for pickup.',
    };
    for (final entry in patterns.entries) {
      final match = entry.key.firstMatch(body.trim());
      if (match != null) return entry.value(match.group(1)!);
    }
    return AppLanguage.text(body);
  }

  bool _markingAllRead = false;

  String get _collection =>
      widget.isAdmin ? 'admin_notifications' : 'parent_notifications';

  String get _key => widget.isAdmin ? 'adminId' : 'parentId';

  String get _value => widget.isAdmin ? widget.userId : widget.parentId ?? '';

  Future<void> _markAllAsRead() async {
    if (_markingAllRead || _value.isEmpty) {
      return;
    }

    setState(() {
      _markingAllRead = true;
    });

    try {
      final firestore = FirebaseFirestore.instance;

      // Fetch all notifications belonging to this account.
      // Older notifications may not contain the isRead field.
      final snapshot = await firestore
          .collection(_collection)
          .where(_key, isEqualTo: _value)
          .get();

      final unreadDocs = snapshot.docs
          .where((doc) => doc.data()['isRead'] != true)
          .toList();

      // Firestore batches are limited in size.
      // Use 400 updates per batch.
      for (var i = 0; i < unreadDocs.length; i += 400) {
        final batch = firestore.batch();

        final end = i + 400 < unreadDocs.length ? i + 400 : unreadDocs.length;

        for (var j = i; j < end; j++) {
          batch.update(unreadDocs[j].reference, {'isRead': true});
        }

        await batch.commit();
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            unreadDocs.isEmpty
                ? AppLanguage.text('جميع الإشعارات مقروءة بالفعل')
                : AppLanguage.text('تم جعل جميع الإشعارات مقروءة'),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Mark all notifications read failed: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLanguage.text('تعذر تحديث الإشعارات: $e'))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _markingAllRead = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_value.isEmpty) {
      return Scaffold(
        body: Center(
          child: Text(AppLanguage.text('تعذر تحديد حساب الإشعارات')),
        ),
      );
    }

    return Directionality(
      textDirection: AppLanguage.isEnglish.value
          ? TextDirection.ltr
          : TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(AppLanguage.text('مركز الإشعارات')),
          ),
          actions: [
            TextButton.icon(
              onPressed: _markingAllRead ? null : _markAllAsRead,
              icon: _markingAllRead
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.done_all),
              label: Text(AppLanguage.text('جعل الكل مقروء')),
            ),
          ],
        ),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection(_collection)
              .where(_key, isEqualTo: _value)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text(AppLanguage.text('تعذر تحميل الإشعارات')),
              );
            }

            if (!snapshot.hasData) {
              return Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data!.docs.toList()
              ..sort((a, b) {
                final aa = a.data()['createdAt'];
                final bb = b.data()['createdAt'];

                final at = aa is Timestamp ? aa.millisecondsSinceEpoch : 0;

                final bt = bb is Timestamp ? bb.millisecondsSinceEpoch : 0;

                return bt.compareTo(at);
              });

            if (docs.isEmpty) {
              return Center(
                child: Text(AppLanguage.text('لا توجد إشعارات بعد')),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final doc = docs[index];
                final data = doc.data();

                final read = data['isRead'] == true;

                return Card(
                  child: ListTile(
                    leading: Icon(
                      read
                          ? Icons.notifications_none
                          : Icons.notifications_active_outlined,
                      color: const Color(0xFF496B86),
                    ),
                    title: Text(
                      _notificationTitle(data['title']?.toString() ?? 'إشعار'),
                      style: TextStyle(
                        fontWeight: read ? FontWeight.normal : FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(_notificationBody(data['body']?.toString() ?? '')),
                    trailing: !read ? const Icon(Icons.circle, size: 9) : null,
                    onTap: () async {
                      if (read) return;

                      try {
                        await doc.reference.update({'isRead': true});
                      } catch (e) {
                        if (!context.mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppLanguage.text('تعذر تحديث حالة القراءة: $e'),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
