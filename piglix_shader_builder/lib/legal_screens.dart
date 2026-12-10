import 'package:flutter/material.dart';
import 'theme/winter/winter.dart';

enum LegalType { privacy, terms, trademark, licenses }

class LegalPage extends StatelessWidget {
  final LegalType type;

  const LegalPage({super.key, required this.type});

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final title = _getTitle(type);
    final icon = _getIcon(type);

    return Scaffold(
      backgroundColor: c.backgroundDeep,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: WinterDecorations.appBarGradient(c),
          ),
        ),
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: c.isWinter ? c.accentGoldText : c.primary,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Icon(icon, color: c.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: c.border, height: 1),
        ),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: WinterDecorations.backgroundGradient(c),
        ),
        child: SafeArea(
          child: Scrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(type, c),
                  const SizedBox(height: 20),
                  ..._buildCards(type, c),
                  const SizedBox(height: 30),
                  Center(
                    child: Text(
                      '© 2026 Piglix Labs • All rights reserved',
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _getTitle(LegalType t) {
    switch (t) {
      case LegalType.privacy:
        return 'Privacy Policy';
      case LegalType.terms:
        return 'Terms of Service';
      case LegalType.trademark:
        return 'Trademark & Legal Disclaimer';
      case LegalType.licenses:
        return 'Open Source Licenses';
    }
  }

  IconData _getIcon(LegalType t) {
    switch (t) {
      case LegalType.privacy:
        return Icons.security_outlined;
      case LegalType.terms:
        return Icons.description_outlined;
      case LegalType.trademark:
        return Icons.verified_user_outlined;
      case LegalType.licenses:
        return Icons.code_rounded;
    }
  }

  Widget _buildHeader(LegalType t, WinterColors c) {
    switch (t) {
      case LegalType.trademark:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'UNOFFICIAL MINECRAFT\nCOMPANION APP',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                height: 1.25,
              ),
            ),
          ],
        );
      case LegalType.privacy:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Shader Generator for MCPE —\nPrivacy Policy',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Piglix Labs • Last updated: October 1, 2026',
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );
      case LegalType.terms:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Terms of Service',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Piglix Labs • Last updated: October 1, 2026',
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );
      case LegalType.licenses:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Open Source Licenses & Attributions',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Third-Party Software & Open-Source Projects',
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );
    }
  }

  List<Widget> _buildCards(LegalType t, WinterColors c) {
    switch (t) {
      case LegalType.trademark:
        return [
          _legalCard(
            colors: c,
            title: 'Important Notice',
            content:
                'NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH MOJANG OR MICROSOFT.',
            highlight: true,
          ),
          _legalCard(
            colors: c,
            title: 'Trademark Information',
            content:
                '• "Minecraft" is a registered trademark of Mojang Synergies AB.\n\n'
                '• All Minecraft assets, brands, and textures belong strictly to Mojang AB and Microsoft Corporation.\n\n'
                '• Shader Generator for MCPE is an independent, third-party utility created by fans for fans. It is not affiliated with, endorsed by, sponsored by, or otherwise connected to Mojang AB or Microsoft Corporation in any way.\n\n'
                '• This app complies with the Minecraft Commercial Usage Guidelines.',
          ),
          _legalCard(
            colors: c,
            title: 'Commercial Guidelines Compliance',
            content:
                '• In accordance with Mojang Brand and Asset Guidelines, this application does not distribute core Minecraft game assets or binaries.\n\n'
                '• Shaders generated with this tool customize lighting and visual parameter definitions locally on the user\'s device without altering game executables.',
          ),
        ];

      case LegalType.privacy:
        return [
          _legalCard(
            colors: c,
            title: 'Overview',
            content:
                'Piglix Labs ("we", "our", or "us") operates the Shader Generator for MCPE mobile application. This page informs you of our policies regarding the collection, use, and disclosure of personal data when you use our Application.',
          ),
          _legalCard(
            colors: c,
            title: '1. Information Collection and Use',
            content:
                'Shader Generator for MCPE is designed as a standalone utility tool:\n\n'
                '• Zero Personal Data Collection: We do NOT collect, store, or sell any personally identifiable information (PII) such as your name, email, phone number, or physical location.\n\n'
                '• Local Processing: All shader configurations, lighting adjustments, and pack generations are processed directly and locally on your device.',
          ),
          _legalCard(
            colors: c,
            title: '2. Device Storage & File Permissions',
            content:
                'The Application may request permission to access device storage solely for the purpose of exporting and saving generated shader .mcpack files directly to your device or Minecraft resource pack folder. We do not access, read, or modify any personal photos, private documents, or unrelated files.',
          ),
          _legalCard(
            colors: c,
            title: '3. Advertising & Anonymous Usage Analytics',
            content:
                'Shader Generator for MCPE does NOT contain any third-party advertising SDKs or ad trackers.\n\n'
                'All shader configurations and .mcpack files are compiled 100% locally on your device. On mobile builds, the app uses Google Firebase Analytics solely to record anonymous, non-personal usage events (such as app opens, preset selections, guide views, and shader exports) to improve app stability and features.',
          ),
          _legalCard(
            colors: c,
            title: '4. Families & All-Audience Friendly',
            content:
                'Our Application is designed for all audiences and entertainment gaming players of all ages.\n\n'
                'The Application collects no personally identifiable information (PII), requires no account, and contains zero advertisements. Aggregate usage telemetry collected by Firebase Analytics does not identify individual users.',
          ),
          _legalCard(
            colors: c,
            title: '5. Changes to This Policy',
            content:
                'We may update our Privacy Policy periodically. Any updates will be posted directly to this page with a revised "Last updated" date.',
          ),
          _legalCard(
            colors: c,
            title: '6. Official Web Policy & Contact',
            content:
                'Official Hosted Policy (Vercel):\nhttps://mcpe-shader-privacy.vercel.app\n\n'
                'If you have questions regarding our Privacy Policy or data safety, contact us at:\n'
                'Email: realpiglix@gmail.com',
          ),
        ];

      case LegalType.terms:
        return [
          _legalCard(
            colors: c,
            title: '1. Acceptance of Terms',
            content:
                'By downloading, installing, or using Shader Generator for MCPE, you agree to be bound by these Terms of Service. If you do not agree, do not use the application.',
          ),
          _legalCard(
            colors: c,
            title: '2. User Responsibility',
            content:
                'You are solely responsible for the content you generate. You agree not to use this tool to modify files in ways that violate the End User License Agreement (EULA) of Minecraft or any third-party copyrights.',
          ),
          _legalCard(
            colors: c,
            title: '3. Limitation of Liability',
            content:
                'The app is provided "AS IS". Piglix Labs assumes no liability for game crashes, data loss, or account issues resulting from the use of custom shaders generated by this tool.',
          ),
          _legalCard(
            colors: c,
            title: '4. Intellectual Property',
            content:
                'The app\'s code and original UI are copyright Piglix Labs. Users retain rights to their custom shader configurations.',
          ),
          _legalCard(
            colors: c,
            title: '5. Contact',
            content:
                'Email: realpiglix@gmail.com\nWebsite: https://piglixmcmods.dev',
          ),
        ];

      case LegalType.licenses:
        return [
          _legalCard(
            colors: c,
            title: 'Flutter Framework',
            content:
                'License: BSD 3-Clause License\n'
                'Copyright 2014 The Flutter Authors. All rights reserved.',
          ),
          _legalCard(
            colors: c,
            title: 'Packages & Third-Party Libraries',
            content:
                '• archive — Apache 2.0 / MIT\n'
                '• file_saver — MIT License\n'
                '• file_picker — MIT License\n'
                '• firebase_core — BSD 3-Clause\n'
                '• firebase_analytics — BSD 3-Clause\n'
                '• flutter_colorpicker — MIT License\n'
                '• path_provider — BSD 3-Clause\n'
                '• shared_preferences — BSD 3-Clause\n'
                '• universal_html — Apache 2.0\n'
                '• uuid — MIT License\n'
                '• Pixelify Sans Font — SIL Open Font License 1.1',
          ),
        ];
    }
  }

  Widget _legalCard({
    required WinterColors colors,
    required String title,
    required String content,
    bool highlight = false,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: WinterDecorations.frostedCard(
        colors,
        highlighted: highlight,
        radius: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 3.5,
                height: 16,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            content,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 14,
              height: 1.55,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
