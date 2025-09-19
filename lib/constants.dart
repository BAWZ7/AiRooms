import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/material.dart';

// استدعاء متغيرات Supabase من ملف .env
final String supabaseUrl = dotenv.env['SUPABASE_URL']!;
final String supabaseAnonKey = dotenv.env['SUPABASE_ANON_KEY']!;

// استدعاء مفتاح Gemini API
final String geminiApiKey = dotenv.env['GEMINI_API_KEY']!;

// دالة بسيطة لعرض رسائل الخطأ للمستخدم بشكل جميل
void showErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: Theme.of(context).colorScheme.error,
    ),
  );
}
