import 'package:flutter/material.dart';

// Model to represent a user's profile
@immutable
class Profile {
  final String id;
  final String username;
  final DateTime createdAt;

  const Profile({
    required this.id,
    required this.username,
    required this.createdAt,
  });

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'],
      username: map['username'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }
}

// Model to represent a chat room
@immutable
class Room {
  final int id;
  final String name;
  final String? description;
  final String createdBy;
  final String inviteCode;
  final bool showHistory;
  final String? aiPersonality;
  final DateTime createdAt;

  const Room({
    required this.id,
    required this.name,
    this.description,
    required this.createdBy,
    required this.inviteCode,
    required this.showHistory,
    this.aiPersonality,
    required this.createdAt,
  });

  factory Room.fromMap(Map<String, dynamic> map) {
    return Room(
      id: map['id'],
      name: map['name'],
      description: map['description'],
      createdBy: map['created_by'],
      inviteCode: map['invite_code'],
      showHistory: map['show_history'],
      aiPersonality: map['ai_personality'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }
}

// Model to represent a message in a chat room
@immutable
class Message {
  final int id;
  final String roomId;
  final String userId;
  final String content;
  final bool isFromAi;
  final DateTime createdAt;
  final String username; // Added to display sender's name

  const Message({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.content,
    required this.isFromAi,
    required this.createdAt,
    required this.username,
  });

  factory Message.fromMap(Map<String, dynamic> map) {
    return Message(
      id: map['id'],
      roomId: map['room_id'].toString(),
      userId: map['user_id'],
      content: map['content'],
      isFromAi: map['is_from_ai'],
      createdAt: DateTime.parse(map['created_at']),
      // Handles username from both direct field (from view) and nested object (from join)
      username: map['username'] ?? (map['profiles'] != null ? map['profiles']['username'] : 'مجهول'),
    );
  }
}
