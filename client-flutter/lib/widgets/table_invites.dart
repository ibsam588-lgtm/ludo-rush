import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../services/room_link.dart';
import '../state/app_state.dart';

/// A foreground lobby advertises availability only while idle. In a game the
/// same heartbeat reports busy. The server expires missed heartbeats.
class TableInvites extends NavigatorObserver {
  TableInvites(this.state);

  final AppState state;
  Timer? _timer;
  bool _started = false;
  bool _foreground = true;
  bool _requesting = false;
  bool _waiting = false;
  bool _popup = false;
  String? _page;
  RoomLink? _pendingLink;
  String? _lastInvite;
  String? _lastPresence;

  bool get _lobby => _page == '/home' || _page == '/';
  bool get _available => _lobby && state.canJoinTable && !_waiting;
  String get _presence => !_foreground
      ? 'offline'
      : _available
          ? 'available'
          : 'online';

  void start() {
    if (_started) return;
    _started = true;
    unawaited(RoomLinkInbox.listen(receive));
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_foreground) refresh();
    });
    refresh();
  }

  void dispose() {
    if (_started) RoomLinkInbox.channel.setMethodCallHandler(null);
    _started = false;
    _timer?.cancel();
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _popup = topRoute is! PageRoute;
    if (!_popup) _page = topRoute.settings.name;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openLink();
      if (_presence != _lastPresence) refresh();
    });
  }

  void lifecycle(AppLifecycleState status) {
    if (status == AppLifecycleState.resumed) {
      _foreground = true;
      _openLink();
      refresh();
    } else if (status == AppLifecycleState.paused) {
      _foreground = false;
      refresh();
    }
  }

  void receive(RoomLink link) {
    _pendingLink = link;
    _openLink();
  }

  void _openLink() {
    final link = _pendingLink;
    if (!_started ||
        link == null ||
        !_foreground ||
        _page == null ||
        _page == '/splash' ||
        !state.updateCheckComplete ||
        state.forceUpdateRequired) return;
    _pendingLink = null;
    if (link.beta != state.privateRoomsUseBeta) {
      _notice(link.beta
          ? 'This invite is for TestFlight. Open it with the TestFlight version.'
          : 'This invite needs the store version of Ludo Cheer.');
      return;
    }
    if (!state.canJoinTable ||
        _waiting ||
        _page == '/game' ||
        _page == '/matchmaking') {
      _notice('Finish your current game and open the invite again.');
      return;
    }
    if (_popup || !_lobby) {
      navigator?.popUntil(
          (route) => route.settings.name == '/home' || route.isFirst);
    }
    unawaited(state.joinRoomLink(link.code));
  }

  Future<void> refresh() async {
    if (!_started ||
        _requesting ||
        state.authToken == null ||
        state.forceUpdateRequired ||
        !state.updateCheckComplete) return;
    if (state.friends.isEmpty && _lastPresence == null) return;
    _requesting = true;
    final playerId = state.playerId;
    final presence = _presence;
    _lastPresence = presence;
    try {
      final result = await state.tableRequest('presence', {'state': presence});
      if (!_started || playerId != state.playerId || presence != _presence)
        return;
      if (presence != 'available') return;
      final friends = (result['friends'] as List?) ?? const [];
      state.updateFriendPresence({
        for (final f in friends.whereType<Map>())
          if (f['id'] is String && f['state'] is String)
            f['id'] as String: f['state'] as String,
      });
      final invite = result['invite'];
      if (!_popup &&
          invite is Map &&
          invite['id'] is String &&
          invite['id'] != _lastInvite) {
        final context = navigator?.overlay?.context;
        if (context == null || !context.mounted) return;
        _lastInvite = invite['id'] as String;
        unawaited(_respond(context, _lastInvite!,
            invite['senderName'] as String? ?? 'Friend'));
      }
    } catch (_) {
      if (_started) state.updateFriendPresence(const {});
    } finally {
      _requesting = false;
      if (_started && presence != _presence) unawaited(refresh());
    }
  }

  void _notice(String message) {
    state.scaffoldMessengerKey.currentState
      ?..clearSnackBars()
      ..showSnackBar(SnackBar(content: LocalizedText(message)));
  }

  Future<void> _respond(BuildContext context, String id, String sender) async {
    _waiting = true;
    try {
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const LocalizedText('Friend challenge'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(sender, style: Theme.of(dialog).textTheme.titleLarge),
            const SizedBox(height: 12),
            const LocalizedText('Play a two-player Classic match?'),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const LocalizedText('Decline')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const LocalizedText('Accept')),
          ],
        ),
      );
      if (!_started || !context.mounted) return;
      if (yes != true || !state.canJoinTable) {
        await state.tableRequest(
            'challenge', {'action': 'decline', 'challengeId': id});
        return;
      }
      await _wait(
          context, 'challenge', {'action': 'accept', 'challengeId': id});
    } catch (_) {
      _notice('The challenge could not be opened. Try again.');
    } finally {
      _waiting = false;
      unawaited(refresh());
    }
  }

  Future<void> challenge(BuildContext context, String friendId) async {
    if (_waiting || !state.canJoinTable) return;
    await _wait(
        context, 'challenge', {'action': 'send', 'targetPlayerId': friendId});
  }

  Future<void> rematch(BuildContext context) async {
    final previous = state.lastSnapshot;
    if (_waiting ||
        !state.canJoinTable ||
        previous == null ||
        state.isSpectator ||
        state.isCupMatch) return;
    if (state.currentMatchIsBot) {
      state.replayBotTable();
      return;
    }
    await _wait(
        context, 'rematch', {'action': 'join', 'matchId': previous.roomId});
  }

  Future<void> _wait(
      BuildContext context, String path, Map<String, dynamic> body) async {
    _waiting = true;
    unawaited(refresh());
    try {
      final result = await showDialog<Map<String, dynamic>>(
        barrierDismissible: false,
        context: context,
        builder: (_) => _TableWait(state: state, path: path, body: body),
      );
      if (!context.mounted || result == null) return;
      if (result['status'] == 'matched') {
        state.openReservedTable(result);
      } else {
        _notice(result['error'] as String? ??
            (path == 'rematch'
                ? 'This rematch is no longer available.'
                : 'This challenge has ended.'));
      }
    } finally {
      _waiting = false;
      if (state.canJoinTable) unawaited(refresh());
    }
  }
}

class _TableWait extends StatefulWidget {
  const _TableWait(
      {required this.state, required this.path, required this.body});
  final AppState state;
  final String path;
  final Map<String, dynamic> body;

  @override
  State<_TableWait> createState() => _TableWaitState();
}

class _TableWaitState extends State<_TableWait> {
  Timer? _timer;
  late Map<String, dynamic> _query = widget.body;
  bool _complete = false;
  String _count = '';
  bool get _rematch => widget.path == 'rematch';

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
  }

  Future<void> _cancel() async {
    if (_query['challengeId'] == null && !_rematch) return;
    try {
      await widget.state
          .tableRequest(widget.path, {..._query, 'action': 'cancel'});
    } catch (_) {
      // Lost connections are also covered by server-side expiry.
    }
  }

  Future<void> _poll() async {
    final state = widget.state;
    final path = widget.path;
    try {
      final result = await state.tableRequest(path, _query);
      if (result['challengeId'] != null) {
        _query = {'challengeId': result['challengeId']};
      }
      if (!mounted || _complete) {
        if (result['status'] == 'waiting') {
          try {
            await state.tableRequest(path, {..._query, 'action': 'cancel'});
          } catch (_) {}
        }
        return;
      }
      if (result['status'] != 'waiting') {
        _complete = true;
        Navigator.pop(context, result);
        return;
      }
      _query = {..._query, 'action': 'poll'};
      if (_rematch)
        setState(
            () => _count = "${result['confirmed']} / ${result['required']}");
      _timer = Timer(const Duration(seconds: 2), _poll);
    } catch (error) {
      if (!mounted || _complete) return;
      _complete = true;
      unawaited(_cancel());
      Navigator.pop(context, <String, dynamic>{
        'error': error is StateError
            ? error.message
            : 'Connection lost. Please try again.',
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_complete) unawaited(_cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: LocalizedText(_rematch ? 'Rematch' : 'Friend challenge'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 16),
          LocalizedText(_rematch
              ? 'Waiting for everyone to choose Rematch.'
              : widget.body['action'] == 'accept'
                  ? 'Joining the table...'
                  : 'Waiting for your friend to accept.'),
          if (_count.isNotEmpty)
            Text(_count, style: Theme.of(context).textTheme.titleLarge),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              _complete = true;
              unawaited(_cancel());
              Navigator.pop(context);
            },
            child: const LocalizedText('Cancel'),
          ),
        ],
      );
}
