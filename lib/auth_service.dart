import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  
  User? get currentUser => _auth.currentUser;

  
  bool get isLoggedIn => currentUser != null;

  
  Stream<User?> get authChanges => _auth.authStateChanges();

  
  
  Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
    String role = 'parent',
  }) async {
    throw StateError(
      'استخدمي نموذج تسجيل ولي الأمر والطفل لإنشاء حساب جديد. '
      'حسابات الإدارة تُنشأ بواسطة مسؤول النظام فقط.',
    );
  }

  // =====================================================
  
  // =====================================================

  Future<void> requestParentRegistration({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String childName,
    required DateTime childBirthDate,
    required String childGender,
    required String emergencyContactName,
    required String emergencyContactPhone,
    String childMedicalNotes = '',
  }) async {
    
    if ([
      name,
      email,
      phone,
      childName,
      emergencyContactName,
      emergencyContactPhone,
    ].any((value) => value.trim().isEmpty)) {
      throw StateError('أكملي جميع الحقول المطلوبة.');
    }

    
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email.trim())) {
      throw StateError('البريد الإلكتروني غير صحيح.');
    }

    
    if (!RegExp(r'^05\d{8}$').hasMatch(phone.trim()) ||
        !RegExp(r'^05\d{8}$').hasMatch(emergencyContactPhone.trim())) {
      throw StateError('رقم الجوال يجب أن يبدأ بـ 05 ويتكون من 10 أرقام.');
    }

    
    if (password.length < 6) {
      throw StateError('كلمة المرور يجب أن تتكون من 6 أحرف على الأقل.');
    }

    
    if (!['male', 'female'].contains(childGender)) {
      throw StateError('اختاري جنس الطفل.');
    }

    
    if (childBirthDate.isAfter(DateTime.now())) {
      throw StateError('تاريخ ميلاد الطفل غير صحيح.');
    }

    UserCredential? credential;
    bool saved = false;

    try {
      
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final uid = credential.user!.uid;

      
      await _db.collection('users').doc(uid).set({
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),

        
        'role': 'parent',

        
        'status': 'pending',

        'parentId': null,
        'createdAt': FieldValue.serverTimestamp(),

        
        'pendingChild': {
          'name': childName.trim(),
          'fullName': childName.trim(),
          'dateOfBirth': Timestamp.fromDate(childBirthDate),
          'gender': childGender,
          'medicalNotes': childMedicalNotes.trim(),
          'emergencyContactName': emergencyContactName.trim(),
          'emergencyContactPhone': emergencyContactPhone.trim(),
        },
      });

      saved = true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw StateError('البريد الإلكتروني مستخدم مسبقًا.');
      }

      if (e.code == 'invalid-email') {
        throw StateError('البريد الإلكتروني غير صحيح.');
      }

      if (e.code == 'weak-password') {
        throw StateError('كلمة المرور ضعيفة، اختاري كلمة مرور أقوى.');
      }

      throw StateError(e.message ?? e.code);
    } finally {
      if (credential != null) {
        
        
        if (!saved) {
          try {
            await credential.user?.delete();
          } catch (_) {
            
          }
        }

        
        
        await _auth.signOut();
      }
    }
  }

  // =====================================================
  
  // =====================================================

  static bool isAuthorizedUser(Map<String, dynamic>? data) {
    if (data == null) {
      return false;
    }

    final status = data['status'];
    final role = data['role'];

    return status == 'active' && (role == 'admin' || role == 'parent');
  }

  // =====================================================
  
  // =====================================================

  static bool matchesSelectedRole(String? actualRole, String selectedRole) {
    if (selectedRole == 'parent') {
      return actualRole == 'parent';
    }

    if (selectedRole == 'admin') {
      return actualRole == 'admin';
    }

    return false;
  }

  // =====================================================
  
  // =====================================================

  Future<UserCredential> login({
    required String email,
    required String password,
    required String selectedRole,
  }) async {
    
    if (!['parent', 'admin'].contains(selectedRole)) {
      throw StateError('نوع الحساب غير صحيح.');
    }

    if (email.trim().isEmpty || password.isEmpty) {
      throw StateError('أدخلي البريد الإلكتروني وكلمة المرور.');
    }

    UserCredential credential;

    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-credential' ||
          e.code == 'wrong-password' ||
          e.code == 'user-not-found') {
        throw StateError('البريد الإلكتروني أو كلمة المرور غير صحيحة.');
      }

      if (e.code == 'user-disabled') {
        throw StateError('تم تعطيل هذا الحساب.');
      }

      throw StateError(e.message ?? e.code);
    }

    try {
      
      final data = await getCurrentUserData();

      if (data == null) {
        throw StateError('بيانات الحساب غير موجودة.');
      }

      
      if (data['status'] == 'pending') {
        throw StateError('حسابك بانتظار موافقة الإدارة.');
      }

      
      if (data['status'] == 'rejected') {
        throw StateError('تم رفض طلب التسجيل.');
      }

      
      if (!isAuthorizedUser(data)) {
        throw StateError('الحساب غير مفعل أو غير مصرح له بالدخول.');
      }

      
      if (!matchesSelectedRole(data['role'] as String?, selectedRole)) {
        throw StateError(
          'نوع الحساب غير مطابق. '
          'اختاري نوع الحساب الصحيح.',
        );
      }

      return credential;
    } catch (_) {
      
      await _auth.signOut();
      rethrow;
    }
  }

  // =====================================================
  
  // =====================================================

  Future<void> logout() async {
    await _auth.signOut();
  }

  // =====================================================
  
  // =====================================================

  Future<Map<String, dynamic>?> getCurrentUserData() async {
    final user = currentUser;

    if (user == null) {
      return null;
    }

    final snapshot = await _db
        .collection('users')
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));

    return snapshot.data();
  }

  // =====================================================
  
  // =====================================================

  Future<String?> getCurrentUserRole() async {
    final data = await getCurrentUserData();

    if (!isAuthorizedUser(data)) {
      return null;
    }

    return data!['role'] as String?;
  }

  // =====================================================
  
  // =====================================================

  Future<bool> isAdmin() async {
    final data = await getCurrentUserData();

    return data != null &&
        data['role'] == 'admin' &&
        data['status'] == 'active';
  }

  // =====================================================
  
  // =====================================================

  Future<bool> isParent() async {
    final data = await getCurrentUserData();

    return data != null &&
        data['role'] == 'parent' &&
        data['status'] == 'active';
  }
}
