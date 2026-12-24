import 'package:flutter/services.dart';

class RoomLink {
  const RoomLink(this.code, {required this.beta});

  final String code;
  final bool beta;

  @override
  String toString() => 'ludocheer://join/${beta ? 'beta' : 'live'}/$code';

  static bool validCode(String code) =>
      code.length == 6 &&
      code.codeUnits.every(
        (char) =>
            (char >= 48 && char <= 57) ||
            (char >= 65 && char <= 90) ||
            (char >= 97 && char <= 122),
      );

  static RoomLink? parse(String value) {
    const prefix = 'ludocheer://join/';
    if (!value.startsWith(prefix)) return null;
    final parts = value.substring(prefix.length).split('/');
    if (parts.length != 2 ||
        !validCode(parts.last) ||
        (parts.first != 'beta' && parts.first != 'live'))
      return null;
    return RoomLink(parts.last.toUpperCase(), beta: parts.first == 'beta');
  }
}

/// Each platform keeps the most recent link until Dart is listening, including
/// links received before the Flutter engine has finished starting up.
class RoomLinkInbox {
  static const channel = MethodChannel('ludo_rush/invites');

  static Future<void> listen(void Function(RoomLink) receive) async {
    Future<void> take() async {
      try {
        final raw = await channel.invokeMethod<String>('takeInvite');
        final link = RoomLink.parse(raw ?? '');
        if (link != null) receive(link);
      } on MissingPluginException {
        // Manual room codes also work on platforms without link support.
      } on PlatformException {
        // A broken link must never prevent normal startup.
      }
    }

    channel.setMethodCallHandler((call) async {
      if (call.method == 'inviteAvailable') await take();
    });
    await take();
  }
}
