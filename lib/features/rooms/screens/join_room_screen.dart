import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_chat_app/constants.dart';
import 'package:supabase_chat_app/core/models.dart';
import 'package:supabase_chat_app/main.dart';

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({super.key});

  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  final _inviteCodeController = TextEditingController();
  Room? _foundRoom;
  bool _isLoading = false;
  String? _errorText;

  Future<void> _searchRoom() async {
    final code = _inviteCodeController.text.trim().toUpperCase();
    if (code.isEmpty) return;

    setState(() {
      _isLoading = true;
      _foundRoom = null;
      _errorText = null;
    });

    try {
      final data = await supabase
          .from('rooms')
          .select()
          .eq('invite_code', code)
          .maybeSingle();

      if (data != null) {
        setState(() {
          _foundRoom = Room.fromMap(data);
        });
      } else {
        setState(() {
          _errorText = 'لم يتم العثور على غرفة بهذا الرمز.';
        });
      }
    } catch (e) {
      setState(() {
        _errorText = 'حدث خطأ أثناء البحث.';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _joinRoom() async {
    if (_foundRoom == null) return;
    setState(() => _isLoading = true);

    try {
      final userId = supabase.auth.currentUser!.id;
      // Add user to the room participants
      await supabase.from('room_participants').insert({
        'room_id': _foundRoom!.id,
        'user_id': userId,
      });

      if (mounted) {
        // Navigate to the joined room
        context.go('/chat/${_foundRoom!.id}', extra: _foundRoom);
      }
    } catch (e) {
      // Handle potential errors, e.g., user is already a member
      if (mounted) {
        showErrorSnackBar(context, 'أنت عضو بالفعل في هذه الغرفة أو حدث خطأ.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الانضمام إلى روم')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'أدخل رمز الدعوة للانضمام',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _inviteCodeController,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, letterSpacing: 4),
                    decoration: InputDecoration(
                      labelText: 'رمز الدعوة',
                      errorText: _errorText,
                    ),
                    textCapitalization: TextCapitalization.characters,
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: _searchRoom,
                  style: IconButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(16),
                  ),
                )
              ],
            ),
            const SizedBox(height: 30),
            if (_isLoading) const Center(child: CircularProgressIndicator()),
            if (_foundRoom != null && !_isLoading)
              _buildRoomPreviewCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomPreviewCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Text('معاينة الروم',
                style: Theme.of(context).textTheme.titleMedium),
            const Divider(height: 20),
            ListTile(
              leading: const Icon(Icons.group),
              title: Text(_foundRoom!.name),
              subtitle: Text(_foundRoom!.description ?? 'لا يوجد وصف'),
            ),
            ListTile(
              leading: const Icon(Icons.person),
              title: const Text('شخصية الذكاء الاصطناعي'),
              subtitle: Text(_foundRoom!.aiPersonality ?? 'مساعد'),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _joinRoom,
              child: const Text('انضمام'),
            ),
          ],
        ),
      ),
    );
  }
}
