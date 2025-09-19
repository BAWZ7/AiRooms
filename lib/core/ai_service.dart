import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_chat_app/constants.dart';
import 'package:supabase_chat_app/core/models.dart';

class AiService {
  // A map to translate personality from Arabic to an English prompt for the AI
  static final _personalityPrompts = {
    'مساعد': 'You are a helpful assistant. Your responses should be concise and helpful.',
    'مدرّس': 'You are a patient and knowledgeable teacher. Explain concepts clearly.',
    'صديق': 'You are a friendly and supportive friend. Your tone should be warm and encouraging.',
    'خبير تقني': 'You are a technical expert with deep knowledge. Provide accurate and detailed technical answers.',
  };

  // IMPORTANT: Make sure your GEMINI_API_KEY in the .env file is correct.
  final String _apiKey = geminiApiKey;
  final String _url = 'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-pro:generateContent';

  // **FINAL FIX: AI now receives chat history for context-aware responses**
  Future<String> getAiResponse({
    required String userPrompt,
    String? personality,
    List<Message>? history,
  }) async {
    try {
      final systemInstruction = _personalityPrompts[personality ?? 'مساعد'] ?? 'You are a helpful assistant.';
      
      final List<Map<String, dynamic>> contents = [];

      // Format the history for the Gemini API
      if (history != null) {
        for (final message in history) {
          // If the message is from AI, the role is 'model'
          // If it's from a human user, the role is 'user'
          if (message.isFromAi) {
            contents.add({
              "role": "model",
              "parts": [{"text": message.content}]
            });
          } else {
             // Add user messages to history, but avoid adding the prompt that triggered this call
            if (message.content != userPrompt) {
              contents.add({
                "role": "user",
                "parts": [{"text": message.content}]
              });
            }
          }
        }
      }

      // Add the current user's prompt as the last message
      contents.add({
        "role": "user",
        "parts": [{"text": userPrompt}]
      });

      final body = jsonEncode({
        "contents": contents,
        "systemInstruction": {
           "parts": [
             {"text": systemInstruction}
           ]
        },
        // Optional: Add safety settings
        "safetySettings": [
          {
            "category": "HARM_CATEGORY_HARASSMENT",
            "threshold": "BLOCK_MEDIUM_AND_ABOVE"
          },
          {
            "category": "HARM_CATEGORY_HATE_SPEECH",
            "threshold": "BLOCK_MEDIUM_AND_ABOVE"
          }
        ]
      });

      final response = await http.post(
        Uri.parse('$_url?key=$_apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: body,
      );

      final decodedResponse = jsonDecode(response.body);

      if (response.statusCode == 200) {
        // Check for empty or blocked responses
        if ((decodedResponse['candidates'] as List).isEmpty) {
          return 'تم حظر الرد بسبب سياسات الأمان.';
        }
        return decodedResponse['candidates'][0]['content']['parts'][0]['text'] ?? 'لم أستطع معالجة الطلب.';
      } else {
        // Provide more detailed error information
        final error = decodedResponse['error']?['message'] ?? response.body;
        print('*** Gemini API Error: $error');
        return 'حدث خطأ أثناء التواصل مع الذكاء الاصطناعي.';
      }
    } catch (e) {
      print('*** Gemini API Exception: $e');
      return 'حدث خطأ استثنائي أثناء الاتصال بالذكاء الاصطناعي.';
    }
  }
}
