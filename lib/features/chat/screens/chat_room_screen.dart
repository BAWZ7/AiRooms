import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart'; // Import for Clipboard
import 'package:flutter_markdown/flutter_markdown.dart'; // <-- ١. استيراد الحزمة الجديدة
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:supabase_chat_app/constants.dart';
import 'package:supabase_chat_app/core/ai_service.dart';
import 'package:supabase_chat_app/core/models.dart';
import 'package:supabase_chat_app/main.dart';
import 'package:timeago/timeago.dart' as timeago;

// Typing Indicator Widget
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  _TypIndicatorState createState() => _TypIndicatorState();
}

class _TypIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (index) {
        return ScaleTransition(
          scale: Tween(begin: 0.5, end: 1.0).animate(
            CurvedAnimation(
              parent: _controller,
              curve: Interval(0.2 * index, 0.5 + 0.2 * index,
                  curve: Curves.easeInOut),
            ),
          ),
          child: CircleAvatar(
            radius: 4,
            backgroundColor: Colors.grey.shade400,
          ),
        );
      }),
    );
  }
}

class ChatRoomScreen extends StatefulWidget {
  final String roomId;
  final Room? room;

  const ChatRoomScreen({
    super.key,
    required this.roomId,
    this.room,
  });

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final List<Message> _messages = [];
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _aiService = AiService();
  bool _isAiThinking = false;
  String? _currentUsername;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
    _fetchInitialMessages();
    _subscribeToNewMessages();
    timeago.setLocaleMessages('ar', timeago.ArMessages());
  }

  Future<void> _fetchProfile() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId != null) {
      try {
        final data = await supabase
            .from('profiles')
            .select('username')
            .eq('id', userId)
            .single();
        if (mounted) {
          setState(() {
            _currentUsername = data['username'] as String? ?? 'أنا';
          });
        }
      } catch (e) {
        if (mounted) setState(() => _currentUsername = 'أنا');
      }
    }
  }

  Future<void> _fetchInitialMessages() async {
    try {
      final intRoomId = int.parse(widget.roomId);
      final data = await supabase
          .from('detailed_messages')
          .select()
          .eq('room_id', intRoomId)
          .order('created_at', ascending: true);

      final messages =
          data.map<Message>((map) => Message.fromMap(map)).toList();
      if (mounted) {
        setState(() {
          _messages.clear();
          _messages.addAll(messages);
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, 'فشل تحميل الرسائل السابقة.');
      }
    }
  }

  void _subscribeToNewMessages() {
    final intRoomId = int.parse(widget.roomId);
    _channel = supabase
        .channel('room:${widget.roomId}')
        .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'room_id',
              value: intRoomId,
            ),
            callback: (payload) {
              _fetchInitialMessages();
            })
        .subscribe();
  }

  void _scrollToBottom() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients &&
          _scrollController.position.maxScrollExtent > 0) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty) return;

    final userId = supabase.auth.currentUser!.id;
    final intRoomId = int.parse(widget.roomId);
    _messageController.clear();

    try {
      await supabase.from('messages').insert({
        'room_id': intRoomId,
        'user_id': userId,
        'content': content,
      });
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, 'فشل إرسال الرسالة.');
      }
      return;
    }

    if (content.toLowerCase().startsWith('@ai')) {
      setState(() => _isAiThinking = true);
      _scrollToBottom();
      _getAndPostAiResponse(content, intRoomId, userId);
    }
  }

  Future<void> _getAndPostAiResponse(
      String content, int roomId, String userId) async {
    try {
      final prompt = content.replaceFirst(RegExp(r'@AI\s*|@ai\s*'), '').trim();
      final history = List<Message>.from(_messages);

      final aiResponse = await _aiService.getAiResponse(
        userPrompt: prompt,
        personality: widget.room?.aiPersonality,
        history: history,
      );

      await supabase.from('messages').insert({
        'room_id': roomId,
        'user_id': userId,
        'content': aiResponse,
        'is_from_ai': true,
      });
    } catch (e) {
      if (mounted) {
        await supabase.from('messages').insert({
          'room_id': roomId,
          'user_id': userId,
          'content': 'عذراً، لم أتمكن من إنشاء رد. قد تكون هناك مشكلة في الاتصال.',
          'is_from_ai': true,
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isAiThinking = false);
      }
    }
  }

  Future<List<String>> _getRoomMembers() async {
    try {
      final intRoomId = int.parse(widget.roomId);
      final participantsResponse = await supabase
          .from('room_participants')
          .select('user_id')
          .eq('room_id', intRoomId);

      final userIds = (participantsResponse as List)
          .map((participant) => participant['user_id'] as String)
          .toList();

      if (userIds.isEmpty) {
        return [];
      }

      final profilesResponse = await supabase
          .from('profiles')
          .select('username')
          .inFilter('id', userIds);

      return (profilesResponse as List)
          .map((profile) =>
              (profile['username'] as String?) ?? 'مستخدم غير معروف')
          .toList();
    } catch (e) {
      debugPrint('*** Error fetching room members: $e');
      return [];
    }
  }

  void _showRoomDetails() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade700,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    widget.room?.name ?? 'تفاصيل الروم',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.room?.description ?? 'لا يوجد وصف',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: Colors.grey.shade400),
                  ),
                  const Divider(height: 30),
                  const Text('رمز الدعوة',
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
                          widget.room?.inviteCode ?? 'N/A',
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy),
                          onPressed: () {
                            if (widget.room?.inviteCode != null) {
                              Clipboard.setData(
                                  ClipboardData(text: widget.room!.inviteCode));
                              Navigator.of(context).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('تم نسخ الرمز!')),
                              );
                            }
                          },
                          tooltip: 'نسخ الرمز',
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 30),
                  const Text('الأعضاء',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: FutureBuilder<List<String>>(
                      future: _getRoomMembers(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (snapshot.hasError) {
                           return const Center(
                              child: Text('حدث خطأ أثناء تحميل الأعضاء.'));
                        }
                         if (!snapshot.hasData || snapshot.data!.isEmpty) {
                          return const Center(
                              child: Text('لا يوجد أعضاء لعرضهم.'));
                        }
                        final members = snapshot.data!;
                        return ListView.builder(
                          controller: scrollController,
                          itemCount: members.length,
                          itemBuilder: (context, index) {
                            return ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(members[index]),
                              dense: true,
                            );
                          },
                        );
                      },
                    ),
                  )
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    if (_channel != null) {
      supabase.removeChannel(_channel!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.room?.name ?? 'غرفة محادثة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: _showRoomDetails,
            tooltip: 'معلومات الروم',
          )
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              reverse: false,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              itemCount: _messages.length + (_isAiThinking ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isAiThinking && index == _messages.length) {
                  final pseudoMessage = Message(
                      id: 0,
                      roomId: '0',
                      userId: 'ai',
                      content: '',
                      isFromAi: true,
                      createdAt: DateTime.now(),
                      username: 'المساعد الذكي');
                  return _buildMessageBubble(
                      message: pseudoMessage, isMe: false, isTyping: true);
                }

                final message = _messages[index];
                final isMe = message.userId == supabase.auth.currentUser!.id;

                return _buildMessageBubble(message: message, isMe: isMe);
              },
            ),
          ),
          _buildMessageInputField(),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
      {required Message message, required bool isMe, bool isTyping = false}) {
    final bool isMyOwnMessage = isMe && !message.isFromAi;
    final Alignment bubbleAlignment =
        isMyOwnMessage ? Alignment.centerRight : Alignment.centerLeft;

    final Color bubbleColor;
    if (message.isFromAi) {
      bubbleColor = const Color(0xFF005A4A);
    } else if (isMyOwnMessage) {
      bubbleColor = const Color(0xFF263238);
    } else {
      bubbleColor = Theme.of(context).colorScheme.primary;
    }

    final String senderName = message.isFromAi
        ? 'المساعد الذكي'
        : (isMyOwnMessage ? 'أنا' : message.username);

    Widget messageContentWidget;
    final messageText = message.content;
    final isAiMention = messageText.trim().toLowerCase().startsWith('@ai');

    if (isTyping) {
      messageContentWidget = const TypingIndicator();
    } else if (isAiMention && !message.isFromAi) {
      final mentionEndIndex = messageText.toLowerCase().indexOf('ai') + 2;
      final mentionPart = messageText.substring(0, mentionEndIndex);
      final restOfText = messageText.substring(mentionEndIndex);

      messageContentWidget = RichText(
        text: TextSpan(
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: Colors.white, fontSize: 16),
          children: <TextSpan>[
            TextSpan(
                text: mentionPart,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.secondary,
                    fontWeight: FontWeight.bold)),
            TextSpan(text: restOfText),
          ],
        ),
      );
    } else {
      // --- ٢. التعديل هنا ---
      // إذا كانت الرسالة من الذكاء الاصطناعي، استخدم MarkdownBody
      if (message.isFromAi) {
        messageContentWidget = MarkdownBody(
          data: messageText,
          // تنسيق النص ليتناسب مع تصميم التطبيق
          styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
            p: const TextStyle(color: Colors.white, fontSize: 16),
            h1: const TextStyle(color: Colors.white, fontSize: 24),
            h2: const TextStyle(color: Colors.white, fontSize: 22),
            h3: const TextStyle(color: Colors.white, fontSize: 20),
            listBullet: const TextStyle(color: Colors.white, fontSize: 16),
            code: const TextStyle(backgroundColor: Colors.black12),
          ),
        );
      } else {
        // إذا كانت من مستخدم عادي، استخدم Text
        messageContentWidget =
            Text(messageText, style: const TextStyle(color: Colors.white, fontSize: 16));
      }
    }

    return Align(
      alignment: bubbleAlignment,
      child: Container(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        margin: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 8.0),
        child: Column(
          crossAxisAlignment:
              isMyOwnMessage ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 5.0, left: 8, right: 8),
              child: Text(
                senderName,
                style: TextStyle(fontSize: 13, color: Colors.grey[400]),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: isMyOwnMessage
                      ? const Radius.circular(18)
                      : const Radius.circular(4),
                  bottomRight: isMyOwnMessage
                      ? const Radius.circular(4)
                      : const Radius.circular(18),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: messageContentWidget,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 5.0, left: 8, right: 8),
              child: Text(
                timeago.format(message.createdAt, locale: 'ar'),
                style: TextStyle(fontSize: 10, color: Colors.grey[500]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInputField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).appBarTheme.backgroundColor,
        border: Border(top: BorderSide(color: Colors.grey[800]!, width: 0.5)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'اكتب رسالتك... أو اذكر @AI',
                  hintStyle: TextStyle(color: Colors.white54),
                  border: InputBorder.none,
                  filled: false,
                ),
                maxLines: 5,
                minLines: 1,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            IconButton(
              tooltip: 'اذكر المساعد الذكي',
              icon: Icon(Icons.alternate_email,
                  color: Theme.of(context).colorScheme.secondary),
              onPressed: () {
                final currentText = _messageController.text;
                final selection = _messageController.selection;
                _messageController.text =
                    '${currentText.substring(0, selection.start)}@AI ${currentText.substring(selection.end)}';
                _messageController.selection = TextSelection.fromPosition(
                  TextPosition(offset: selection.start + 4),
                );
              },
            ),
            IconButton(
              icon: Icon(Icons.send,
                  color: Theme.of(context).colorScheme.primary),
              onPressed: _sendMessage,
            ),
          ],
        ),
      ),
    );
  }
}

