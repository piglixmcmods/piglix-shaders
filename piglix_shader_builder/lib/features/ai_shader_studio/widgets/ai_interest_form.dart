import 'package:flutter/material.dart';
import 'nether_pixel_box.dart';

class AiInterestForm extends StatefulWidget {
  final NetherPalette palette;
  final bool alreadySubmitted;
  final bool? submittedInterested;
  final String? serverConfirmationMessage;
  final Future<void> Function(bool interested) onSubmit;

  const AiInterestForm({
    super.key,
    required this.palette,
    required this.alreadySubmitted,
    required this.submittedInterested,
    required this.onSubmit,
    this.serverConfirmationMessage,
  });

  @override
  State<AiInterestForm> createState() => _AiInterestFormState();
}

class _AiInterestFormState extends State<AiInterestForm> {
  bool? _selectedInterested;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;

    if (widget.alreadySubmitted) {
      final isYes = widget.submittedInterested ?? true;
      final message =
          widget.serverConfirmationMessage ??
          (isYes
              ? 'Thanks! Our team will review your request and increase your quota if available.'
              : "Thanks for your feedback! We'll keep improving this AI feature.");

      return NetherPixelBox(
        borderWidth: 3,
        borderColor: p.cryingPurple,
        fillColor: p.deep,
        fillGradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.cardTop, p.deep],
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.check_circle_rounded, color: p.lavender, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget optionTile(bool value, String title) {
      final selected = _selectedInterested == value;
      return Semantics(
        inMutuallyExclusiveGroup: true,
        selected: selected,
        label: title,
        child: InkWell(
          onTap: _submitting
              ? null
              : () => setState(() => _selectedInterested = value),
          child: NetherPixelBox(
            borderWidth: 2,
            borderColor: selected ? p.portalViolet : p.borderLine,
            fillColor: selected ? p.elevated : p.deep,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: selected ? p.portalViolet : p.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NetherPixelBox(
          borderWidth: 3,
          borderColor: p.cryingPurple,
          fillColor: p.deep,
          fillGradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.cardTop, p.deep],
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              optionTile(true, 'Need more AI credits'),
              const SizedBox(height: 10),
              optionTile(false, "Didn't like this AI feature"),
            ],
          ),
        ),
        const SizedBox(height: 16),
        NetherActionButton(
          buttonKey: const Key('ai_submit_interest_btn'),
          label: 'SUBMIT RESPONSE',
          palette: p,
          enabled: _selectedInterested != null && !_submitting,
          loading: _submitting,
          onPressed: (_selectedInterested == null || _submitting)
              ? null
              : () async {
                  setState(() => _submitting = true);
                  try {
                    await widget.onSubmit(_selectedInterested!);
                  } finally {
                    if (mounted) {
                      setState(() => _submitting = false);
                    }
                  }
                },
        ),
      ],
    );
  }
}
