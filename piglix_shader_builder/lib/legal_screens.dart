import 'package:flutter/material.dart';

enum LegalType { privacy, terms, trademark, licenses }

class LegalPage extends StatelessWidget {
  final LegalType type;

  const LegalPage({super.key, required this.type});

  @override
  Widget build(BuildContext context) {
    final title = _getTitle(type);
    final icon = _getIcon(type);

    return Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1722),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF22C55E),
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Icon(icon, color: const Color(0xFF22C55E), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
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
          child: Container(color: const Color(0xFF1E293B), height: 1),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(type),
              const SizedBox(height: 20),
              ..._buildCards(type),
              const SizedBox(height: 30),
              Center(
                child: Text(
                  '© 2026 Piglix Labs • All rights reserved',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35),
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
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

  Widget _buildHeader(LegalType t) {
    switch (t) {
      case LegalType.trademark:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              'UNOFFICIAL MINECRAFT\nCOMPANION APP',
              style: TextStyle(
                color: Colors.white,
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
            const Text(
              'Shader Generator for MCPE —\nPrivacy Policy',
              style: TextStyle(
                color: Colors.white,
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
                color: Colors.white.withValues(alpha: 0.45),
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
            const Text(
              'Terms of Service',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Piglix Labs • Last updated: October 1, 2026',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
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
            const Text(
              'Open Source Licenses & Attributions',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Third-Party Software & Open-Source Projects',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );
    }
  }

  List<Widget> _buildCards(LegalType t) {
    switch (t) {
      case LegalType.trademark:
        return [
          _legalCard(
            title: 'Important Notice',
            content:
                'NOT AN OFFICIAL MINECRAFT PRODUCT. NOT APPROVED BY OR ASSOCIATED WITH MOJANG OR MICROSOFT.',
            highlight: true,
          ),
          _legalCard(
            title: 'Trademark Information',
            content:
                '• "Minecraft" is a registered trademark of Mojang Synergies AB.\n\n'
                '• All Minecraft assets, brands, and textures belong strictly to Mojang AB and Microsoft Corporation.\n\n'
                '• Shader Generator for MCPE is an independent, third-party utility created by fans for fans. It is not affiliated with, endorsed by, sponsored by, or otherwise connected to Mojang AB or Microsoft Corporation in any way.\n\n'
                '• This app complies with the Minecraft Commercial Usage Guidelines.',
          ),
          _legalCard(
            title: 'Commercial Guidelines Compliance',
            content:
                '• In accordance with Mojang Brand and Asset Guidelines, this application does not distribute core Minecraft game assets or binaries.\n\n'
                '• Shaders generated with this tool customize lighting and visual parameter definitions locally on the user\'s device without altering game executables.',
          ),
        ];

      case LegalType.privacy:
        return [
          _legalCard(
            title: 'Overview',
            content:
                'Piglix Labs ("we", "our", or "us") operates the Shader Generator for MCPE mobile application (com.piglixlabs.shadermakerformcpe). This page informs you of our policies regarding the collection, use, and disclosure of data when you use our Application.',
          ),
          _legalCard(
            title: '1. Data We Collect & Process',
            content:
                '• No Personal Account or PII: We do NOT collect, store, or sell personally identifiable information (PII) such as your name, email, phone number, or physical location.\n\n'
                '• Local Processing: Manual shader configurations, lighting adjustments, and .mcpack generations are processed directly and locally on your device.\n\n'
                '• Optional AI Shader Studio: When you use AI Shader Studio, the app uses Google Firebase Anonymous Authentication (an anonymous random ID) to enforce free credit limits. Your text prompt and a sanitized shader settings snapshot are sent over HTTPS to our Cloudflare Worker and processed by Cloudflare Workers AI solely to return a shader patch. Raw prompt text is not stored in our database; anonymous operational metadata (UID, prompt length, generated patch JSON, model/provider, latency, error codes, and optional feedback choice) is stored in Cloudflare D1.',
          ),
          _legalCard(
            title: '2. Device Storage & File Permissions',
            content:
                'The Application may request permission to access device storage solely for the purpose of importing and exporting generated shader .mcpack files directly to your device or Minecraft resource pack folder. We do not access, read, or modify any personal photos, private documents, or unrelated files.',
          ),
          _legalCard(
            title: '3. Advertising & Anonymous Usage Analytics',
            content:
                'Shader Generator for MCPE does NOT contain any third-party advertising SDKs, banner ads, or ad networks, and we do not sell data to data brokers.\n\n'
                'On mobile builds, the app uses Google Firebase Analytics (which uses the Android Advertising ID strictly for analytics) to record anonymous, non-personal usage events (such as app opens, preset selections, guide views, and shader exports) to improve app stability and features.',
          ),
          _legalCard(
            title: '4. Data Retention, Deletion & Families',
            content:
                'All network communication uses encrypted HTTPS (TLS). Clearing app data or reinstalling resets your anonymous Firebase ID. To request deletion of anonymous server-side AI usage records, email realpiglix@gmail.com.\n\n'
                'The Application collects no PII, requires no personal login, and serves zero ads, consistent with COPPA, GDPR-K, and Google Play Families policies.',
          ),
          _legalCard(
            title: '5. Changes to This Policy',
            content:
                'We may update our Privacy Policy periodically. Any updates will be posted directly to this page and our hosted policy URL with a revised "Last updated" date.',
          ),
          _legalCard(
            title: '6. Official Web Policy & Contact',
            content:
                'Official Hosted Policy:\nhttps://mcpe-shader-privacy.pages.dev/\n\n'
                'If you have questions regarding our Privacy Policy or data safety, contact us at:\n'
                'Email: realpiglix@gmail.com',
          ),
        ];

      case LegalType.terms:
        return [
          _legalCard(
            title: '1. Acceptance of Terms',
            content:
                'By downloading, installing, or using Shader Generator for MCPE, you agree to be bound by these Terms of Service. If you do not agree, do not use the application.',
          ),
          _legalCard(
            title: '2. User Responsibility',
            content:
                'You are solely responsible for the content you generate. You agree not to use this tool to modify files in ways that violate the End User License Agreement (EULA) of Minecraft or any third-party copyrights.',
          ),
          _legalCard(
            title: '3. Limitation of Liability',
            content:
                'The app is provided "AS IS". Piglix Labs assumes no liability for game crashes, data loss, or account issues resulting from the use of custom shaders generated by this tool.',
          ),
          _legalCard(
            title: '4. Intellectual Property',
            content:
                'The app\'s code and original UI are copyright Piglix Labs. Users retain rights to their custom shader configurations.',
          ),
          _legalCard(
            title: '5. Contact',
            content:
                'Email: realpiglix@gmail.com\nWebsite: https://piglixmcmods.dev',
          ),
        ];

      case LegalType.licenses:
        return [
          _legalCard(
            title: 'Flutter Framework',
            content:
                'License: BSD 3-Clause License\n'
                'Copyright 2014 The Flutter Authors. All rights reserved.',
          ),
          _legalCard(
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
    required String title,
    required String content,
    bool highlight = false,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1722),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight
              ? const Color(0xFF22C55E).withValues(alpha: 0.6)
              : const Color(0xFF1E293B),
          width: 1.2,
        ),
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
                  color: const Color(0xFF22C55E),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF22C55E),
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
            style: const TextStyle(
              color: Color(0xFF94A3B8),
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
