import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_chat_app/constants.dart';
import 'package:supabase_chat_app/core/models.dart';
import 'package:supabase_chat_app/main.dart';
import 'package:timeago/timeago.dart' as timeago;

// Enum to manage popup menu actions - MOVED TO TOP LEVEL
enum _RoomAction { edit, leave }

class RoomsListScreen extends StatefulWidget {
  const RoomsListScreen({super.key});

  @override
  State<RoomsListScreen> createState() => _RoomsListScreenState();
}

class _RoomsListScreenState extends State<RoomsListScreen> {
  bool _isFabMenuOpen = false;
  late Stream<List<Room>> _roomsStream;
  final _streamController = StreamController<List<Room>>.broadcast();

  @override
  void initState() {
    super.initState();
    _roomsStream = _streamController.stream;
    _fetchRooms();

    timeago.setLocaleMessages('ar', timeago.ArMessages());
  }

  Future<void> _fetchRooms() async {
    try {
      final data = await supabase.rpc('get_rooms_for_user');
      final rooms = (data as List).map((e) => Room.fromMap(e)).toList();
      if (mounted) {
        _streamController.add(rooms);
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, 'لا يمكن تحميل الغرف.');
        _streamController.addError(e);
      }
    }
  }

  void _toggleFabMenu() {
    setState(() {
      _isFabMenuOpen = !_isFabMenuOpen;
    });
  }

  Future<void> _signOut() async {
    try {
      await supabase.auth.signOut();
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, 'فشل تسجيل الخروج.');
      }
    }
  }

  @override
  void dispose() {
    _streamController.close();
    super.dispose();
  }

  // Method to show the edit room dialog
  Future<void> _showEditDialog(Room room) async {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: room.name);
    final descriptionController = TextEditingController(text: room.description);

    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('تعديل الروم'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'اسم الروم'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'الرجاء إدخال اسم للروم';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: descriptionController,
                  decoration:
                      const InputDecoration(labelText: 'الوصف (اختياري)'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('إلغاء'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            ElevatedButton(
              child: const Text('حفظ'),
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  try {
                    await supabase.from('rooms').update({
                      'name': nameController.text.trim(),
                      'description': descriptionController.text.trim(),
                    }).eq('id', room.id);

                    if (mounted) {
                      Navigator.of(context).pop();
                      _fetchRooms(); // Refresh the list
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('تم تحديث الروم بنجاح!')),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      showErrorSnackBar(context, 'فشل تحديث الروم.');
                    }
                  }
                }
              },
            ),
          ],
        );
      },
    );
  }

  // NEW: Method to show leave confirmation
  Future<void> _showLeaveConfirmationDialog(Room room) async {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('تأكيد المغادرة'),
          content: Text('هل أنت متأكد أنك تريد مغادرة روم "${room.name}"؟'),
          actions: <Widget>[
            TextButton(
              child: const Text('إلغاء'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error),
              child: const Text('مغادرة'),
              onPressed: () async {
                Navigator.of(context).pop(); // Close confirmation dialog
                _leaveRoom(room);
              },
            ),
          ],
        );
      },
    );
  }

  // NEW: Method to leave a room (replaces delete)
  Future<void> _leaveRoom(Room room) async {
    try {
      final userId = supabase.auth.currentUser!.id;
      // This removes only the current user from the room
      await supabase
          .from('room_participants')
          .delete()
          .match({'room_id': room.id, 'user_id': userId});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('لقد غادرت روم "${room.name}"')),
        );
        _fetchRooms(); // Refresh the list
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, 'فشل مغادرة الروم.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('غرف الدردشة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchRooms,
            tooltip: 'تحديث',
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
            tooltip: 'تسجيل الخروج',
          ),
        ],
      ),
      body: StreamBuilder<List<Room>>(
        stream: _roomsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
                child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('حدث خطأ أثناء تحميل الغرف.'),
                const SizedBox(height: 10),
                ElevatedButton(
                    onPressed: _fetchRooms, child: const Text('حاول مرة أخرى'))
              ],
            ));
          }
          final rooms = snapshot.data;
          if (rooms == null || rooms.isEmpty) {
            return _buildEmptyState();
          }
          return RefreshIndicator(
            onRefresh: _fetchRooms,
            child: ListView.builder(
              itemCount: rooms.length,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemBuilder: (context, index) {
                final room = rooms[index];
                final isCreator =
                    room.createdBy == supabase.auth.currentUser!.id;

                return Card(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    onTap: () {
                      context
                          .push('/chat/${room.id}', extra: room)
                          .then((_) => _fetchRooms());
                    },
                    leading: CircleAvatar(
                      child: Text(room.name.isNotEmpty ? room.name[0] : ''),
                    ),
                    title: Text(
                      room.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      room.description ?? 'لا يوجد وصف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: PopupMenuButton<_RoomAction>(
                      onSelected: (_RoomAction action) {
                        switch (action) {
                          case _RoomAction.edit:
                            _showEditDialog(room);
                            break;
                          case _RoomAction.leave:
                            _showLeaveConfirmationDialog(room);
                            break;
                        }
                      },
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuEntry<_RoomAction>>[
                        if (isCreator)
                          const PopupMenuItem<_RoomAction>(
                            value: _RoomAction.edit,
                            child: Row(
                              children: [
                                Icon(Icons.edit_note),
                                SizedBox(width: 8),
                                Text('تعديل'),
                              ],
                            ),
                          ),
                        const PopupMenuItem<_RoomAction>(
                          value: _RoomAction.leave,
                          child: Row(
                            children: [
                              Icon(Icons.logout, color: Colors.redAccent),
                              SizedBox(width: 8),
                              Text('مغادرة الروم'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
      floatingActionButton: _buildFloatingActionButtons(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.forum_outlined,
            size: 80,
            color: Colors.grey.shade700,
          ),
          const SizedBox(height: 16),
          Text(
            'لا توجد غرف حالياً',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'قم بإنشاء غرفة جديدة أو انضم لواحدة!',
            style: TextStyle(color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingActionButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_isFabMenuOpen) ...[
          FloatingActionButton.extended(
            heroTag: 'join_room_fab',
            onPressed: () {
              _toggleFabMenu();
              context.push('/join-room').then((_) => _fetchRooms());
            },
            label: const Text('انضمام لروم'),
            icon: const Icon(Icons.group_add),
          ),
          const SizedBox(height: 16),
          FloatingActionButton.extended(
            heroTag: 'create_room_fab',
            onPressed: () {
              _toggleFabMenu();
              context.push('/create-room').then((_) => _fetchRooms());
            },
            label: const Text('إنشاء روم'),
            icon: const Icon(Icons.add_comment),
          ),
          const SizedBox(height: 16),
        ],
        FloatingActionButton(
          heroTag: 'main_fab',
          onPressed: _toggleFabMenu,
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: AnimatedRotation(
            duration: const Duration(milliseconds: 200),
            turns: _isFabMenuOpen ? 0.125 : 0, // 45 degrees
            child: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }
}

