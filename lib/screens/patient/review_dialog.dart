import 'package:flutter/material.dart';

import '../../models/appointment.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_widgets.dart';

class ReviewDialog extends StatefulWidget {
  final AppointmentRecord appointment;
  final FirestoreService firestoreService;

  const ReviewDialog({
    super.key,
    required this.appointment,
    required this.firestoreService,
  });

  static Future<void> show(
    BuildContext context, {
    required AppointmentRecord appointment,
    required FirestoreService firestoreService,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => ReviewDialog(
        appointment: appointment,
        firestoreService: firestoreService,
      ),
    );
  }

  @override
  State<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<ReviewDialog> {
  int _rating = 5;
  final _commentController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await widget.firestoreService.submitDoctorReview(
        appointment: widget.appointment,
        rating: _rating,
        comment: _commentController.text,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you for your review!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not submit review: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Rate ${widget.appointment.doctorName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              final star = index + 1;
              return IconButton(
                onPressed: _submitting
                    ? null
                    : () => setState(() => _rating = star),
                icon: Icon(
                  star <= _rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: AppTheme.starAmber,
                  size: 32,
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _commentController,
            maxLines: 3,
            enabled: !_submitting,
            decoration: const InputDecoration(
              labelText: 'Share your experience (optional)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Submit Review'),
        ),
      ],
    );
  }
}

class BillingHistoryScreen extends StatefulWidget {
  final String patientId;
  final FirestoreService firestoreService;

  const BillingHistoryScreen({
    super.key,
    required this.patientId,
    required this.firestoreService,
  });

  @override
  State<BillingHistoryScreen> createState() => _BillingHistoryScreenState();
}

class _BillingHistoryScreenState extends State<BillingHistoryScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Consultation Fees & Billing')),
      body: StreamBuilder<List<AppointmentRecord>>(
        stream: widget.firestoreService.streamPatientAppointments(
          widget.patientId,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const ListCardSkeleton(count: 3);
          }
          final items = snapshot.data ?? const <AppointmentRecord>[];
          if (items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: EmptyStateCard(
                  icon: Icons.receipt_long_outlined,
                  title: 'No billing records yet',
                  message: 'Saved consultation fees and payment receipts for your bookings will appear here.',
                ),
              ),
            );
          }

          double paidTotal = 0;
          double pendingTotal = 0;
          int paidCount = 0;
          int unpaidCount = 0;

          for (final appt in items) {
            if (appt.isPaid) {
              paidCount++;
              paidTotal +=
                  FeeHelper.parseNumericFee(
                    appt.paidAmount.isNotEmpty ? appt.paidAmount : appt.rawFee,
                  ) ??
                  0;
            } else if (!appt.isCancelled && !appt.isRejected) {
              unpaidCount++;
              pendingTotal += FeeHelper.parseNumericFee(appt.rawFee) ?? 0;
            }
          }

          final visible = items.where((a) {
            if (_filter == 'paid') return a.isPaid;
            if (_filter == 'unpaid') return !a.isPaid;
            return true;
          }).toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  StaggeredFadeSlide(
                    index: 0,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: AppTheme.heroGradient,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Fee & Payment Summary',
                            style: TextStyle(
                              color: AppTheme.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              _BillingStatChip(
                                label: 'Paid Receipts ($paidCount)',
                                value: paidTotal > 0
                                    ? FeeHelper.formatFee(paidTotal)
                                    : 'PKR 0',
                              ),
                              _BillingStatChip(
                                label: 'Pending Clinic ($unpaidCount)',
                                value: pendingTotal > 0
                                    ? FeeHelper.formatFee(pendingTotal)
                                    : 'PKR 0',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.lightGreen,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.25),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          color: AppTheme.primaryGreen,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Consultation fees are settled directly at the clinic and marked Paid by the doctor or administrator once collected.',
                            style: TextStyle(fontSize: 12.5, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in const {
                          'all': 'All Visits',
                          'paid': 'Paid',
                          'unpaid': 'Pay at Clinic',
                        }.entries)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(entry.value),
                              selected: _filter == entry.key,
                              selectedColor: AppTheme.lightGreen,
                              labelStyle: TextStyle(
                                color: _filter == entry.key
                                    ? AppTheme.primaryGreen
                                    : AppTheme.darkText,
                                fontWeight: _filter == entry.key
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                              onSelected: (_) =>
                                  setState(() => _filter = entry.key),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (visible.isEmpty)
                    const EmptyStateCard(
                      icon: Icons.receipt_long_outlined,
                      title: 'No matching billing records',
                      message: 'Switch filters above to view other visits.',
                    )
                  else
                    ...visible.asMap().entries.map((entry) {
                      final appt = entry.value;
                      final isPaid = appt.isPaid;
                      final amountLabel = isPaid && appt.paidAmount.isNotEmpty
                          ? FeeHelper.formatFee(appt.paidAmount)
                          : appt.formattedFee;
                      return StaggeredFadeSlide(
                        index: entry.key + 1,
                        child: Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(15),
                            leading: CircleAvatar(
                              backgroundColor: isPaid
                                  ? AppTheme.lightGreen
                                  : AppTheme.warningOrange.withValues(
                                      alpha: 0.14,
                                    ),
                              child: Icon(
                                isPaid
                                    ? Icons.receipt_rounded
                                    : Icons.payments_outlined,
                                color: isPaid
                                    ? AppTheme.primaryGreen
                                    : AppTheme.warningOrange,
                              ),
                            ),
                            title: Text(
                              appt.doctorName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${ScheduleHelper.formatReadableDate(appt.appointmentDate)} • ${appt.appointmentTime}\n'
                                'Visit Status: ${appt.status.toUpperCase()}'
                                '${isPaid && appt.paymentMethod.isNotEmpty ? ' • ${appt.paymentMethod}' : ''}'
                                '${appt.paymentReference.isNotEmpty ? '\nRef: ${appt.paymentReference}' : ''}',
                              ),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  amountLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryGreen,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPaid
                                        ? AppTheme.lightGreen
                                        : AppTheme.warningOrange.withValues(
                                            alpha: 0.14,
                                          ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    isPaid ? 'PAID' : 'PAY AT CLINIC',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isPaid
                                          ? AppTheme.primaryGreen
                                          : AppTheme.warningOrange,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BillingStatChip extends StatelessWidget {
  final String label;
  final String value;

  const _BillingStatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: AppTheme.white.withValues(alpha: 0.85),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}
