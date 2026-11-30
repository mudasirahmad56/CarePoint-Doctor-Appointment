import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'formatters.dart';

/// Launches the phone dialer for clinic/patient contact with validation and clear feedback.
class ContactDialer {
  ContactDialer._();

  static Future<void> callClinic(
    BuildContext context, {
    required String? phoneNumber,
    required String clinicOrDoctorName,
  }) async {
    final raw = phoneNumber?.trim() ?? '';
    if (raw.isEmpty) {
      _showMessage(
        context,
        '$clinicOrDoctorName has not provided a clinic phone number yet.',
      );
      return;
    }

    if (!PhoneHelper.isValid(raw)) {
      _showMessage(
        context,
        'The clinic phone number "$raw" appears invalid. Please contact support.',
      );
      return;
    }

    final normalized = PhoneHelper.normalize(raw);
    final uri = Uri(scheme: 'tel', path: normalized);

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        await _showFallbackDialog(context, clinicOrDoctorName, raw);
      }
    } catch (_) {
      if (context.mounted) {
        await _showFallbackDialog(context, clinicOrDoctorName, raw);
      }
    }
  }

  static void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static Future<void> _showFallbackDialog(
    BuildContext context,
    String title,
    String phone,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Contact $title'),
        content: Text(
          'Unable to open the phone dialer on this device.\n\nClinic Phone: $phone',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: phone));
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Phone number copied to clipboard.'),
                ),
              );
            },
            child: const Text('Copy Number'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
