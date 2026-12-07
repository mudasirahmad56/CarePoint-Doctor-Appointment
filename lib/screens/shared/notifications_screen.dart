import 'package:flutter/material.dart';

import '../../models/app_notification.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/appointment_detail_sheet.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_widgets.dart';

class NotificationsScreen extends StatelessWidget {
  final String userId;
  final FirestoreService firestoreService;

  const NotificationsScreen({
    super.key,
    required this.userId,
    required this.firestoreService,
  });

  Future<void> _openNotification(
    BuildContext context,
    AppNotification item,
  ) async {
    if (!item.isRead) {
      await firestoreService.markNotificationRead(item.id);
    }

    if (item.appointmentId.isEmpty || !context.mounted) return;

    try {
      final appt = await firestoreService.getAppointmentById(
        item.appointmentId,
      );
      if (!context.mounted) return;
      if (appt == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Related appointment record was not found.'),
          ),
        );
        return;
      }
      await AppointmentDetailSheet.show(
        context,
        appointment: appt,
        isDoctorView: appt.doctorId == userId,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not open appointment: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: StreamBuilder<List<AppNotification>>(
        stream: firestoreService.streamNotifications(userId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const ListCardSkeleton(count: 4);
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: EmptyStateCard(
                  icon: Icons.error_outline,
                  title: 'Unable to load notifications',
                  message: '${snapshot.error}',
                ),
              ),
            );
          }

          final items = snapshot.data ?? const <AppNotification>[];
          final unreadCount = items.where((n) => !n.isRead).length;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  if (unreadCount > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$unreadCount unread',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => firestoreService
                                .markAllNotificationsRead(items),
                            icon: const Icon(Icons.done_all, size: 18),
                            label: const Text('Mark all read'),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: items.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(
                              child: EmptyStateCard(
                                icon: Icons.notifications_none_rounded,
                                title: 'No notifications yet',
                                message: 'Booking updates, confirmations, cancellations, and prescription alerts appear here.',
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(20),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              return StaggeredFadeSlide(
                                index: index,
                                child: Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  color: item.isRead
                                      ? Colors.white
                                      : AppTheme.lightGreen.withValues(
                                          alpha: 0.55,
                                        ),
                                  child: ListTile(
                                    onTap: () =>
                                        _openNotification(context, item),
                                    leading: CircleAvatar(
                                      backgroundColor: AppTheme.lightGreen,
                                      child: Icon(
                                        _iconForType(item.type),
                                        color: AppTheme.primaryGreen,
                                      ),
                                    ),
                                    title: Text(
                                      item.title,
                                      style: TextStyle(
                                        fontWeight: item.isRead
                                            ? FontWeight.w600
                                            : FontWeight.bold,
                                        color: AppTheme.darkText,
                                      ),
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(item.body),
                                          if (item.createdAt != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              ScheduleHelper.formatReadableDate(
                                                item.createdAt!,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: AppTheme.mutedText,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    trailing: item.isRead
                                        ? (item.appointmentId.isNotEmpty
                                              ? const Icon(
                                                  Icons.arrow_forward_ios,
                                                  size: 14,
                                                  color: AppTheme.mutedText,
                                                )
                                              : null)
                                        : const Icon(
                                            Icons.circle,
                                            size: 10,
                                            color: AppTheme.primaryGreen,
                                          ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _iconForType(String type) {
    if (type.contains('prescription')) return Icons.description_outlined;
    if (type.contains('accepted')) return Icons.check_circle_outline;
    if (type.contains('completed')) return Icons.task_alt;
    if (type.contains('rejected') || type.contains('cancelled')) {
      return Icons.cancel_outlined;
    }
    if (type.contains('rescheduled')) return Icons.update;
    return Icons.calendar_month_outlined;
  }
}
