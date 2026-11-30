import 'package:flutter/material.dart';

import '../../models/doctor.dart';
import '../../models/review.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/carepoint_widgets.dart';
import 'booking_screen.dart';

class DoctorDetailsScreen extends StatelessWidget {
  final Doctor doctor;
  final Future<void> Function(
    Doctor doctor,
    DateTime date,
    String timeSlot,
    String notes,
  ) onBook;
  final FirestoreService? firestoreService;
  final Stream<List<DoctorReview>>? reviewsStream;

  const DoctorDetailsScreen({
    super.key,
    required this.doctor,
    required this.onBook,
    this.firestoreService,
    this.reviewsStream,
  });

  @override
  Widget build(BuildContext context) {
    final clinicLabel =
        doctor.hospital.isNotEmpty ? doctor.hospital : doctor.name;
    final ratingDisplay = doctor.ratingCount > 0
        ? '${doctor.rating} (${doctor.ratingCount})'
        : doctor.rating;

    return Scaffold(
      appBar: AppBar(title: const Text('Doctor Details')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 48,
                          backgroundColor: AppTheme.softBlueSurface,
                          child: Text(
                            doctor.initials,
                            style: const TextStyle(
                              color: AppTheme.primaryBlue,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          doctor.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          doctor.specialty,
                          style: const TextStyle(
                            color: AppTheme.primaryBlue,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (doctor.qualification.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            doctor.qualification,
                            style: const TextStyle(
                              color: AppTheme.mutedText,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 24,
                          runSpacing: 14,
                          alignment: WrapAlignment.spaceEvenly,
                          children: [
                            _DetailStat(title: 'Rating', value: ratingDisplay),
                            _DetailStat(
                              title: 'Experience',
                              value: doctor.experience,
                            ),
                            Column(
                              children: [
                                ConsultationFeePill(
                                  rawFee: doctor.rawFee,
                                  clinicPhone: doctor.clinicPhone,
                                  clinicName: clinicLabel,
                                ),
                                const SizedBox(height: 5),
                                const Text(
                                  'Consultation Fee',
                                  style: TextStyle(
                                    color: AppTheme.mutedText,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ],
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
                          'Clinic & Contact Information',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 14),
                        InfoRow(
                          icon: Icons.local_hospital_outlined,
                          label: 'Hospital',
                          value: doctor.hospital.isEmpty
                              ? 'Not specified'
                              : doctor.hospital,
                        ),
                        InfoRow(
                          icon: Icons.location_city_outlined,
                          label: 'City',
                          value:
                              doctor.city.isEmpty ? 'Not specified' : doctor.city,
                        ),
                        if (doctor.clinicAddress.isNotEmpty)
                          InfoRow(
                            icon: Icons.place_outlined,
                            label: 'Address',
                            value: doctor.clinicAddress,
                          ),
                        InfoRow(
                          icon: Icons.phone_outlined,
                          label: 'Clinic Phone',
                          value: doctor.clinicPhone.isEmpty
                              ? 'Not provided'
                              : doctor.clinicPhone,
                          trailing: FilledButton.tonalIcon(
                            onPressed: () => ContactDialer.callClinic(
                              context,
                              phoneNumber: doctor.clinicPhone,
                              clinicOrDoctorName: clinicLabel,
                            ),
                            icon: const Icon(Icons.call, size: 17),
                            label: const Text('Contact Clinic'),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Availability Schedule',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: doctor.availableDays
                              .map(
                                (day) => Chip(
                                  label: Text(day),
                                  backgroundColor: AppTheme.softBlueSurface,
                                  side: BorderSide.none,
                                  labelStyle: const TextStyle(
                                    color: AppTheme.primaryBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${doctor.availableTimeSlots.length} daily slots configured (${doctor.availableTimeSlots.first} – ${doctor.availableTimeSlots.last})',
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 13,
                          ),
                        ),
                        if (doctor.blockedDates.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Leave / unavailable dates: ${doctor.blockedDates.join(', ')}',
                            style: const TextStyle(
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
                          'About Doctor',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          doctor.bio.isNotEmpty
                              ? doctor.bio
                              : '${doctor.name} is a verified ${doctor.specialty.toLowerCase()} specialist${doctor.hospital.isNotEmpty ? ' practicing at ${doctor.hospital}' : ''}. Select an available date and time slot to book an appointment.',
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            height: 1.55,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _DoctorReviewsCard(
                  stream: reviewsStream ??
                      (doctor.id.isEmpty
                          ? const Stream.empty()
                          : (firestoreService ?? FirestoreService())
                              .streamDoctorReviews(doctor.id)),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BookingScreen(
                            doctor: doctor,
                            onBook: onBook,
                            firestoreService: firestoreService,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.calendar_month),
                    label: const Text('Book Appointment'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DoctorReviewsCard extends StatelessWidget {
  final Stream<List<DoctorReview>> stream;

  const _DoctorReviewsCard({required this.stream});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Patient Reviews',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 10),
            StreamBuilder<List<DoctorReview>>(
              stream: stream,
              builder: (context, snapshot) {
                final reviews = snapshot.data ?? const <DoctorReview>[];
                if (reviews.isEmpty) {
                  return const Text(
                    'No patient reviews yet. Reviews can be submitted after an accepted consultation.',
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                  );
                }

                return Column(
                  children: reviews.take(5).map((r) {
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.patientName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              Row(
                                children: List.generate(
                                  5,
                                  (i) => Icon(
                                    i < r.rating
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    color: Colors.orange,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (r.comment.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              r.comment,
                              style: const TextStyle(
                                color: AppTheme.darkText,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          if (r.createdAt != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              ScheduleHelper.formatReadableDate(r.createdAt!),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailStat extends StatelessWidget {
  final String title;
  final String value;

  const _DetailStat({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: AppTheme.primaryBlue,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          style: const TextStyle(color: AppTheme.mutedText, fontSize: 11.5),
        ),
      ],
    );
  }
}
