import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../config/supabase_config.dart';

class VisitorPresenceTracker extends StatefulWidget {
  final String currentPath;
  final String? pageLabel;
  final String? modelId;
  final Widget child;

  const VisitorPresenceTracker({
    super.key,
    required this.currentPath,
    required this.child,
    this.pageLabel,
    this.modelId,
  });

  @override
  State<VisitorPresenceTracker> createState() => _VisitorPresenceTrackerState();
}

class _VisitorPresenceTrackerState extends State<VisitorPresenceTracker>
    with WidgetsBindingObserver {
  static final String _sessionId = _generateSessionId();
  static final DateTime _sessionStartedAt = DateTime.now().toUtc();
  Timer? _heartbeatTimer;

  static String _generateSessionId() {
    final rand = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(20, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  String get _deviceType {
    if (kIsWeb) return 'Web Browser';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android App';
      case TargetPlatform.iOS:
        return 'iOS App';
      default:
        return 'Desktop';
    }
  }

  String _resolveLabel(String path) {
    if (widget.pageLabel != null && widget.pageLabel!.isNotEmpty) {
      return widget.pageLabel!;
    }
    if (path == '/' || path.isEmpty) return 'Creator Directory (Home)';
    if (path.endsWith('/photos')) return 'Creator Photo Gallery';
    if (path.endsWith('/videos')) return 'Creator Video Player';
    if (path.startsWith('/creator/') || path.startsWith('/model/')) {
      return 'Creator Profile';
    }
    return path;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sendHeartbeat();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _sendHeartbeat(),
    );
  }

  @override
  void didUpdateWidget(covariant VisitorPresenceTracker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentPath != widget.currentPath ||
        oldWidget.modelId != widget.modelId) {
      _sendHeartbeat();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _sendHeartbeat();
    }
  }

  Future<void> _sendHeartbeat() async {
    if (widget.currentPath.startsWith('/only-admin')) return;
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    try {
      await client.from('active_visitors').upsert({
        'session_id': _sessionId,
        'current_path': widget.currentPath,
        'page_label': _resolveLabel(widget.currentPath),
        'model_id': widget.modelId,
        'device_type': _deviceType,
        'started_at': _sessionStartedAt.toIso8601String(),
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // Silently ignore network blips so visitor UX is never interrupted
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeatTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}