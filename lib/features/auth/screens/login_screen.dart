import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_chat_app/constants.dart';
import 'package:supabase_chat_app/main.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _isLoading = false;
  final _usernameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  // دالة لتسجيل الدخول كضيف
  Future<void> _signInAsGuest() async {
    // التحقق من صحة المدخلات أولاً
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // تسجيل مستخدم مجهول في Supabase
      final authResponse = await supabase.auth.signInAnonymously();
      
      if (authResponse.user != null) {
        // تحديث بيانات المستخدم بالاسم المستعار
        await supabase.from('profiles').upsert({
          'id': authResponse.user!.id,
          'username': _usernameController.text.trim(),
        });

        // التوجه إلى شاشة قائمة الرومات بعد النجاح
        if (mounted) context.go('/rooms');
      }
    } catch (e) {
      if (mounted) {
        // عرض الخطأ للمستخدم
        showErrorSnackBar(context, 'حدث خطأ: تأكد من أن الاسم غير مستخدم');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          // SingleChildScrollView يجعل الواجهة مناسبة للشاشات الصغيرة لتجنب تجاوز الحدود
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // شعار التطبيق
                Icon(
                  Icons.chat_bubble_rounded,
                  size: 80,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 24),
                Text(
                  'مرحباً بك في غرف الدردشة',
                  textAlign: TextAlign.center,
                  // -- تعديل #2: التأكد من أن لون الخط فاتح وواضح --
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'اختر اسماً مستعاراً وادخل كضيف',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Colors.white70,
                      ),
                ),
                const SizedBox(height: 40),
                // حقل إدخال الاسم المستعار
                TextFormField(
                  controller: _usernameController,
                  decoration: const InputDecoration(
                    labelText: 'الاسم المستعار',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'الاسم المستعار لا يمكن أن يكون فارغاً';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                // زر الدخول
                _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ElevatedButton(
                        onPressed: _signInAsGuest,
                        child: const Text('الدخول كضيف'),
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

