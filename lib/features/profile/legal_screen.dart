import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/states.dart';

/// Shows assets/legal/{doc}.md. Works offline and before sign-up.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final String doc;

  static List<InlineSpan> _inline(String s) {
    final parts = s.split('**');
    return [
      for (var i = 0; i < parts.length; i++)
        TextSpan(
            text: parts[i],
            style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(doc == 'terms' ? 'Terms of Use' : 'Privacy Policy')),
        body: FutureBuilder<String>(
          future: rootBundle.loadString('assets/legal/$doc.md'),
          builder: (context, snap) {
            if (snap.hasError) return ErrorView(error: snap.error!);
            if (!snap.hasData) return const LoadingView();
            final pad = pagePadding(context, min: 20);
            return SelectionArea(
              child: ListView(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 40),
                children: [
                  // The first heading is already in the app bar.
                  for (final line in snap.data!.split('\n').skip(1))
                    if (line.startsWith('## '))
                      Padding(
                        padding: const EdgeInsets.only(top: 22, bottom: 6),
                        child: Semantics(
                            header: true,
                            child: Text(line.substring(3).trim(), style: context.text.titleLarge)),
                      )
                    else if (line.startsWith('- '))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('•  '),
                            Expanded(
                                child: Text.rich(TextSpan(children: _inline(line.substring(2).trim())))),
                          ],
                        ),
                      )
                    else if (line.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text.rich(TextSpan(children: _inline(line.trim()))),
                      ),
                ],
              ),
            );
          },
        ),
      );
}

/// "By continuing you agree to the Terms and Privacy Policy" with links.
class LegalConsentLine extends StatefulWidget {
  const LegalConsentLine({super.key});

  @override
  State<LegalConsentLine> createState() => _LegalConsentLineState();
}

class _LegalConsentLineState extends State<LegalConsentLine> {
  late final _terms = TapGestureRecognizer()..onTap = () => context.push('/legal/terms');
  late final _privacy = TapGestureRecognizer()..onTap = () => context.push('/legal/privacy');

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(color: context.tint, fontWeight: FontWeight.w600);
    return Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'By continuing you confirm you are 18 or over and agree to the '),
        TextSpan(text: 'Terms', style: link, recognizer: _terms),
        const TextSpan(text: ' and '),
        TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
        const TextSpan(text: '.'),
      ]),
      textAlign: TextAlign.center,
      style: TextStyle(color: context.secondaryLabel, fontSize: 12.5, height: 1.4),
    );
  }
}
