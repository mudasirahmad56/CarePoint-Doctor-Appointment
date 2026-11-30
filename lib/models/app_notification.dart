import 'package:cloud_firestore/cloud_firestore.dart';

/// In-app notification item stored in `notifications/{id}`.
class AppNotification {
  final String id;
  final String recipientId;
  final String senderId;
  final String title;
  final String body;
  final String type;
  final String appointmentId;
  final bool isRead;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.recipientId,
    this.senderId = '',
    required this.title,
    required this.body,
    required this.type,
    this.appointmentId = '',
    this.isRead = false,
    this.createdAt,
  });

  factory AppNotification.fromFirestore(String id, Map<String, dynamic> data) {
    final createdRaw = data['createdAt'];
    return AppNotification(
      id: id,
      recipientId: data['recipientId']?.toString() ?? '',
      senderId: data['senderId']?.toString() ?? '',
      title: data['title']?.toString() ?? 'CarePoint Update',
      body: data['body']?.toString() ?? '',
      type: data['type']?.toString() ?? 'appointment',
      appointmentId: data['appointmentId']?.toString() ?? '',
      isRead: data['isRead'] is bool ? data['isRead'] as bool : false,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }
}
