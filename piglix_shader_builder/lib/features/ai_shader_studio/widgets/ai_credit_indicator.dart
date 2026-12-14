import 'package:flutter/material.dart';
import '../models/ai_credit_state.dart';
import 'nether_pixel_box.dart';

class AiCreditIndicator extends StatelessWidget {
  final AiCreditState state;
  final bool isSyncing;
  final NetherPalette palette;

  const AiCreditIndicator({
    super.key,
    required this.state,
    required this.palette,
    this.isSyncing = false,
  });

  @override
  Widget build(BuildContext context) {
    final rem = state.remainingCredits;
    final total = state.initialCredits;

    final String shortText;
    final String semanticsText;
    final Color textColor;
    final Color borderColor;

    if (!state.isLoaded) {
      shortText = isSyncing ? 'CHECKING...' : 'UNAVAILABLE';
      semanticsText = isSyncing ? 'CHECKING CREDITS...' : 'CREDITS UNAVAILABLE';
      textColor = isSyncing ? palette.lavender : const Color(0xFFF59E0B);
      borderColor = isSyncing ? palette.cryingPurple : const Color(0xFFF59E0B);
    } else if (!state.quotaAvailable) {
      shortText = '◆ $rem / $total';
      semanticsText = '$rem / $total FREE CREDITS';
      textColor = const Color(0xFFF59E0B);
      borderColor = const Color(0xFFF59E0B);
    } else if (rem <= 0) {
      shortText = '◆ 0 / $total';
      semanticsText = '0 / $total FREE CREDITS';
      textColor = const Color(0xFFEF4444);
      borderColor = const Color(0xFFEF4444);
    } else {
      shortText = '◆ $rem / $total';
      semanticsText = '$rem / $total FREE CREDITS';
      textColor = palette.lavender;
      borderColor = palette.borderLine;
    }

    return Semantics(
      label: semanticsText,
      child: NetherPixelBox(
        borderWidth: 2,
        borderColor: borderColor,
        fillColor: palette.deep,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          shortText,
          style: TextStyle(
            color: textColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}
