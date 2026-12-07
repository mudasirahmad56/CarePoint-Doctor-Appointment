import 'package:flutter/material.dart';

import '../../models/doctor.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_widgets.dart';

class BookingScreen extends StatefulWidget {
  final Doctor doctor;
  final Future<void> Function(
    Doctor doctor,
    DateTime date,
    String timeSlot,
    String notes,
  )
  onBook;
  final FirestoreService? firestoreService;

  const BookingScreen({
    super.key,
    required this.doctor,
    required this.onBook,
    this.firestoreService,
  });

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  late DateTime selectedDate;
  String? selectedTime;
  final TextEditingController _notesController = TextEditingController();
  bool _isBooking = false;

  FirestoreService get _service =>
      widget.firestoreService ?? FirestoreService();

  @override
  void initState() {
    super.initState();
    selectedDate = _findInitialAvailableDate();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  List<DateTime> _nextAvailableDays({int count = 6}) {
    final days = <DateTime>[];
    final today = DateTime.now();
    for (int i = 0; i < 30 && days.length < count; i++) {
      final candidate = DateTime(today.year, today.month, today.day + i);
      if (widget.doctor.isAvailableOnDay(candidate)) {
        days.add(candidate);
      }
    }
    return days;
  }

  DateTime _findInitialAvailableDate() {
    final available = _nextAvailableDays(count: 1);
    if (available.isNotEmpty) return available.first;
    final start = DateTime.now().add(const Duration(days: 1));
    return DateTime(start.year, start.month, start.day);
  }

  @override
  Widget build(BuildContext context) {
    final dateKey = ScheduleHelper.toDateKey(selectedDate);
    final isWorkingDay = widget.doctor.isAvailableOnDay(selectedDate);
    final clinicName = widget.doctor.hospital.isNotEmpty
        ? widget.doctor.hospital
        : widget.doctor.name;

    return Scaffold(
      appBar: AppBar(title: const Text('Book Appointment')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                DoctorCard(doctor: widget.doctor),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Select Appointment Date',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Doctor works on: ${widget.doctor.availableDays.join(', ')}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final quickDays = _nextAvailableDays();
                            if (quickDays.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: quickDays.map((day) {
                                    final dayKey = ScheduleHelper.toDateKey(
                                      day,
                                    );
                                    final selected = dayKey == dateKey;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                        label: Text(
                                          '${ScheduleHelper.weekdayShort(day)} ${day.day}',
                                        ),
                                        selected: selected,
                                        selectedColor: AppTheme.lightGreen,
                                        labelStyle: TextStyle(
                                          color: selected
                                              ? AppTheme.primaryGreen
                                              : AppTheme.darkText,
                                          fontWeight: selected
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                        ),
                                        onSelected: _isBooking
                                            ? null
                                            : (_) => setState(() {
                                                selectedDate = day;
                                                selectedTime = null;
                                              }),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            );
                          },
                        ),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _isBooking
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
                                      selectableDayPredicate: (day) {
                                        if (widget
                                            .doctor
                                            .availableDays
                                            .isEmpty) {
                                          return true;
                                        }
                                        return widget.doctor.isAvailableOnDay(
                                          day,
                                        );
                                      },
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
                        if (!isWorkingDay) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.warningOrange.withValues(
                                alpha: 0.1,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: AppTheme.warningOrange,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    widget.doctor.isDateBlocked(selectedDate)
                                        ? 'The doctor has marked this date as unavailable/leave. Please choose another date.'
                                        : 'The doctor is unavailable on this day. Please choose a working day.',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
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
                          'Available Time Slots',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Booked or past time slots are automatically disabled.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (!isWorkingDay)
                          const Text(
                            'No slots available on a non-working day.',
                            style: TextStyle(color: AppTheme.mutedText),
                          )
                        else
                          StreamBuilder<Set<String>>(
                            stream: _service.streamBookedTimeSlots(
                              doctorId: widget.doctor.id,
                              dateKey: dateKey,
                            ),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    CarePointSkeletonBox(width: 90, height: 38),
                                    CarePointSkeletonBox(width: 90, height: 38),
                                    CarePointSkeletonBox(width: 90, height: 38),
                                    CarePointSkeletonBox(width: 90, height: 38),
                                  ],
                                );
                              }

                              final bookedSlots = snapshot.data ?? <String>{};
                              final configuredSlots =
                                  widget.doctor.availableTimeSlots;

                              if (configuredSlots.isEmpty) {
                                return const Text(
                                  'This doctor has not configured any time slots yet.',
                                  style: TextStyle(color: AppTheme.mutedText),
                                );
                              }

                              return Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: configuredSlots.map((time) {
                                  final isBooked = bookedSlots.contains(time);
                                  final isPast = ScheduleHelper.isSlotInPast(
                                    selectedDate,
                                    time,
                                  );
                                  final disabled = isBooked || isPast;
                                  final isSelected =
                                      !disabled && selectedTime == time;

                                  return ChoiceChip(
                                    label: Text(
                                      isBooked ? '$time (Booked)' : time,
                                    ),
                                    selected: isSelected,
                                    onSelected: disabled || _isBooking
                                        ? null
                                        : (_) => setState(
                                            () => selectedTime = time,
                                          ),
                                    selectedColor: AppTheme.lightGreen,
                                    disabledColor: AppTheme.backgroundColor,
                                    labelStyle: TextStyle(
                                      color: disabled
                                          ? AppTheme.mutedText
                                          : isSelected
                                          ? AppTheme.primaryGreen
                                          : AppTheme.darkText,
                                      fontWeight: isSelected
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
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reason for Visit (Optional)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _notesController,
                          maxLines: 3,
                          enabled: !_isBooking,
                          decoration: const InputDecoration(
                            hintText: 'Briefly describe symptoms or questions for the doctor...',
                          ),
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
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Consultation Fee',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.darkText,
                              ),
                            ),
                            ConsultationFeePill(
                              rawFee: widget.doctor.rawFee,
                              clinicPhone: widget.doctor.clinicPhone,
                              clinicName: clinicName,
                            ),
                          ],
                        ),
                        const Divider(height: 22),
                        const Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: AppTheme.mutedText,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Fee is settled directly at the clinic and verified by the doctor or clinic desk.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.mutedText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    onPressed:
                        _isBooking || !isWorkingDay || selectedTime == null
                        ? null
                        : _submitBooking,
                    child: _isBooking
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            selectedTime == null
                                ? 'Select a Time Slot to Confirm'
                                : 'Confirm Appointment',
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submitBooking() async {
    final slot = selectedTime;
    if (slot == null) return;

    setState(() => _isBooking = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await widget.onBook(
        widget.doctor,
        selectedDate,
        slot,
        _notesController.text,
      );

      if (!mounted) return;
      await BookingConfirmedDialog.show(
        context,
        doctorName: widget.doctor.name,
        specialty: widget.doctor.specialty,
        dateLabel: ScheduleHelper.formatReadableDate(selectedDate),
        timeSlot: slot,
        feeLabel: widget.doctor.formattedFee,
      );
      if (!mounted) return;
      navigator.popUntil((route) => route.isFirst);
      CarePointFeedback.showSuccess(
        context,
        'Appointment requested! Track status in Bookings.',
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() => _isBooking = false);
      }
    }
  }
}
