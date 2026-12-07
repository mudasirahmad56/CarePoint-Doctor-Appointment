import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../models/appointment.dart';
import '../../models/doctor.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';

class RescheduleScreen extends StatefulWidget {
  final AppointmentRecord appointment;
  final FirestoreService firestoreService;

  const RescheduleScreen({
    super.key,
    required this.appointment,
    required this.firestoreService,
  });

  @override
  State<RescheduleScreen> createState() => _RescheduleScreenState();
}

class _RescheduleScreenState extends State<RescheduleScreen> {
  DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
  String? selectedTime;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final dateKey = ScheduleHelper.toDateKey(selectedDate);

    return Scaffold(
      appBar: AppBar(title: const Text('Reschedule Appointment')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: widget.firestoreService.streamDoctorDoc(
          widget.appointment.doctorId,
        ),
        builder: (context, docSnap) {
          if (docSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final doctor = Doctor.fromFirestore(
            widget.appointment.doctorId,
            docSnap.data?.data() ?? const {},
          );
          final isWorking = doctor.isAvailableOnDay(selectedDate);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.appointment.doctorName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Current slot: ${ScheduleHelper.formatReadableDate(widget.appointment.appointmentDate)} at ${widget.appointment.appointmentTime}',
                            style: const TextStyle(color: AppTheme.mutedText),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Select New Date',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _saving
                                  ? null
                                  : () async {
                                      final now = DateTime.now();
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: selectedDate,
                                        firstDate: DateTime(
                                          now.year,
                                          now.month,
                                          now.day,
                                        ),
                                        lastDate: now.add(
                                          const Duration(days: 90),
                                        ),
                                        selectableDayPredicate:
                                            doctor.isAvailableOnDay,
                                      );
                                      if (picked != null) {
                                        setState(() {
                                          selectedDate = picked;
                                          selectedTime = null;
                                        });
                                      }
                                    },
                              icon: const Icon(Icons.calendar_month),
                              label: Text(
                                ScheduleHelper.formatReadableDate(selectedDate),
                              ),
                            ),
                          ),
                          if (!isWorking) ...[
                            const SizedBox(height: 10),
                            const Text(
                              'Doctor is unavailable on this date (non-working day or leave).',
                              style: TextStyle(
                                color: AppTheme.warningOrange,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Select New Time Slot',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (!isWorking)
                            const Text(
                              'Choose an available date first.',
                              style: TextStyle(color: AppTheme.mutedText),
                            )
                          else
                            StreamBuilder<Set<String>>(
                              stream: widget.firestoreService
                                  .streamBookedTimeSlots(
                                    doctorId: doctor.id,
                                    dateKey: dateKey,
                                  ),
                              builder: (context, slotSnap) {
                                final booked = slotSnap.data ?? <String>{};
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: doctor.availableTimeSlots.map((
                                    slot,
                                  ) {
                                    final isBooked = booked.contains(slot);
                                    final isPast = ScheduleHelper.isSlotInPast(
                                      selectedDate,
                                      slot,
                                    );
                                    final disabled = isBooked || isPast;
                                    final selected =
                                        !disabled && selectedTime == slot;
                                    return ChoiceChip(
                                      label: Text(
                                        isBooked ? '$slot (Booked)' : slot,
                                      ),
                                      selected: selected,
                                      onSelected: disabled || _saving
                                          ? null
                                          : (_) => setState(
                                              () => selectedTime = slot,
                                            ),
                                      selectedColor: AppTheme.lightGreen,
                                      labelStyle: TextStyle(
                                        color: selected
                                            ? AppTheme.primaryGreen
                                            : AppTheme.darkText,
                                        fontWeight: selected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    );
                                  }).toList(),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _saving || !isWorking || selectedTime == null
                          ? null
                          : _submit,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Confirm Reschedule'),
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

  Future<void> _submit() async {
    final slot = selectedTime;
    if (slot == null) return;
    setState(() => _saving = true);

    try {
      await widget.firestoreService.rescheduleAppointment(
        appointment: widget.appointment,
        newDate: selectedDate,
        newTimeSlot: slot,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Appointment rescheduled. Waiting for doctor confirmation.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
