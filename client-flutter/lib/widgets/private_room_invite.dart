import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/localized_text.dart';
import '../l10n/ludo_strings.dart';
import '../services/app_platform_service.dart';
import '../services/room_link.dart';
import 'match_style.dart';

class PrivateRoomInvite extends StatelessWidget {
  const PrivateRoomInvite({super.key, required this.code, required this.beta});

  final String code;
  final bool beta;

  void _notify(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: LocalizedText(text),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (context.mounted) _notify(context, 'Code copied');
    } catch (_) {
      if (context.mounted) _notify(context, 'Could not copy the code.');
    }
  }

  Future<void> _share(BuildContext context) async {
    final instructions = LudoStringsScope.translate(
      context,
      beta
          ? 'Join me in Ludo Cheer on TestFlight! Tap the link or open Private, paste the invite and tap Join Code.'
          : 'Join me in Ludo Cheer! Tap the link or open Private, paste the invite and tap Join Code.',
    );
    final opened = await AppPlatformService.shareText(
      '$code — $instructions\n${RoomLink(code, beta: beta)}',
      copyOnFailure: false,
    );
    if (!opened && context.mounted) {
      _notify(context, 'Sharing is unavailable — tap Copy code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = MatchStyle.of(context);
    final label = LudoStringsScope.translate(context, 'Code');
    final spokenCode = code.split('').join(' ');
    Widget action(
      String text,
      IconData icon,
      VoidCallback onTap, {
      bool primary = false,
    }) {
      return Expanded(
        child: FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: primary ? palette.accent : Colors.white12,
            foregroundColor: primary ? const Color(0xFF210F25) : Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: Size.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18),
                const SizedBox(width: 6),
                LocalizedText(
                  text,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: palette.panel),
        border: Border.all(color: palette.accent.withAlpha(190)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.vpn_key_rounded,
                      color: palette.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      '$label $code',
                      textDirection: TextDirection.ltr,
                      semanticsLabel: '$label $spokenCode',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (beta) ...[
                      const SizedBox(width: 12),
                      Text(
                        'TestFlight',
                        style: TextStyle(
                          color: palette.accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                action('Copy code', Icons.copy_rounded, () => _copy(context)),
                const SizedBox(width: 8),
                action(
                  'Share',
                  Icons.share_rounded,
                  () => _share(context),
                  primary: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Keep leading zeroes. The code is always first, independent of the locale
// used for the rest of a shared invitation.
String? privateRoomCode(String text, {bool? beta}) {
  final last = text.trim().split('\n').last.trim();
  if (last.startsWith('ludocheer://')) {
    final link = RoomLink.parse(last);
    if (link == null || (beta != null && link.beta != beta)) return null;
    return link.code;
  }
  final code = text.trim().split('—').first.trim();
  return RoomLink.validCode(code) ? code.toUpperCase() : null;
}

class PrivateRoomCodeFormatter extends TextInputFormatter {
  const PrivateRoomCodeFormatter({this.beta});
  final bool? beta;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final code = privateRoomCode(newValue.text, beta: beta);
    if (code == null || code == newValue.text) return newValue;
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }
}
