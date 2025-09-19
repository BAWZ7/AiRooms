import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Import for Clipboard
import 'package:go_router/go_router.dart';
import 'package:supabase_chat_app/constants.dart';
import 'package:supabase_chat_app/main.dart';

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key});

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _roomNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _showHistory = true;
  String _aiPersonality = 'مساعد';
  bool _isLoading = false;

  // دالة لتوليد رمز دعوة عشوائي
  String _generateInviteCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(Iterable.generate(
        6, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
  }

  // NEW: Method to show success dialog
  Future<void> _showCreationSuccessDialog(
      String roomName, String inviteCode) async {
    return showDialog<void>(
        context: context,
        barrierDismissible: false, // User must tap button to close
        builder: (BuildContext context) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green),
                SizedBox(width: 10),
                Text('تم بنجاح!'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('تم إنشاء روم "$roomName" بنجاح.'),
                const SizedBox(height: 20),
                const Text('رمز الدعوة الخاص بك:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SelectableText(
                        inviteCode,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 3,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: inviteCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ الرمز!')),
                          );
                        },
                        tooltip: 'نسخ الرمز',
                      ),
                    ],
                  ),
                )
              ],
            ),
            actions: <Widget>[
              ElevatedButton(
                child: const Text('حسناً'),
                onPressed: () {
                  Navigator.of(context).pop(); // Close the dialog
                  context.pop(); // Go back from create room screen
                },
              )
            ],
          );
        });
  }

  Future<void> _createRoom() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _isLoading = true;
    });

    try {
      final userId = supabase.auth.currentUser!.id;
      final inviteCode = _generateInviteCode();

      final newRoom = await supabase
          .from('rooms')
          .insert({
            'name': _roomNameController.text.trim(),
            'description': _descriptionController.text.trim(),
            'created_by': userId,
            'invite_code': inviteCode,
            'show_history': _showHistory,
            'ai_personality': _aiPersonality,
          })
          .select()
          .single();

      final newRoomId = newRoom['id'];

      await supabase.from('room_participants').insert({
        'room_id': newRoomId,
        'user_id': userId,
        'role': 'admin',
      });

      if (mounted) {
        // REPLACED SnackBar with the new Dialog
        _showCreationSuccessDialog(
            _roomNameController.text.trim(), inviteCode);
      }
    } catch (e) {
      debugPrint('*** Supabase Error creating room: $e');

      if (mounted) {
        showErrorSnackBar(context, 'حدث خطأ أثناء إنشاء الروم.');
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
    _roomNameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إنشاء روم جديدة'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _roomNameController,
                decoration: const InputDecoration(labelText: 'اسم الروم'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'الرجاء إدخال اسم للروم';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _descriptionController,
                decoration:
                    const InputDecoration(labelText: 'الوصف (اختياري)'),
              ),
              const SizedBox(height: 20),
              SwitchListTile(
                title: const Text('السماح للأعضاء الجدد برؤية التاريخ'),
                value: _showHistory,
                onChanged: (value) {
                  setState(() {
                    _showHistory = value;
                  });
                },
                secondary: Icon(
                    _showHistory ? Icons.visibility : Icons.visibility_off),
                contentPadding: EdgeInsets.zero,
                activeColor: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                value: _aiPersonality,
                decoration: const InputDecoration(
                    labelText: 'شخصية الذكاء الاصطناعي'),
                items: ['مساعد', 'مدرّس', 'صديق', 'خبير تقني']
                    .map((label) => DropdownMenuItem(
                          value: label,
                          child: Text(label),
                        ))
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    _aiPersonality = value!;
                  });
                },
              ),
              const SizedBox(height: 40),
              _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton(
                      onPressed: _createRoom,
                      child: const Text('إنشاء الروم'),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
