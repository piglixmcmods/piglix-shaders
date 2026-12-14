import 'package:flutter/material.dart';
import '../models/ai_credit_state.dart';
import 'ai_interest_form.dart';
import 'nether_pixel_box.dart';

class AiCreditExhausted extends StatelessWidget {
  final NetherPalette palette;
  final AiCreditState creditState;
  final String? confirmationMessage;
  final Future<void> Function(bool interested) onSubmitInterest;
  final VoidCallback onOpenManualEditor;

  const AiCreditExhausted({
    super.key,
    required this.palette,
    required this.creditState,
    required this.onSubmitInterest,
    required this.onOpenManualEditor,
    this.confirmationMessage,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'You have used all 3 free AI credits',
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Let us know what you think so we can prioritize what comes next.',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        AiInterestForm(
          palette: p,
          alreadySubmitted: creditState.interestSubmitted,
          submittedInterested: creditState.submittedInterested,
          serverConfirmationMessage: confirmationMessage,
          onSubmit: onSubmitInterest,
        ),
        const SizedBox(height: 12),
        NetherActionButton(
          label: 'CONTINUE IN SHADER EDITOR',
          palette: p,
          isSecondary: true,
          onPressed: onOpenManualEditor,
        ),
      ],
    );
  }
}
