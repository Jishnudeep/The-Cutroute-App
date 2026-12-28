import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/orange_theme.dart';
import 'rest_alert.dart';

class RestAlertHint extends ConsumerStatefulWidget {
  const RestAlertHint({super.key});

  @override
  ConsumerState<RestAlertHint> createState() => _RestAlertHintState();
}

class _RestAlertHintState extends ConsumerState<RestAlertHint>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(restAlertProvider).refreshPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(restAlertProvider).refreshPermissionStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final alert = ref.watch(restAlertProvider);
    return ValueListenableBuilder<bool>(
      valueListenable: alert.shouldShowPermissionHint,
      builder: (context, shouldShow, _) {
        if (!shouldShow) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            decoration: BoxDecoration(
              color: OrangeColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: OrangeColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.notifications_off_outlined,
                        size: 20,
                        color: OrangeColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'Notifications are off, so the rest alert can only vibrate while CutRoute is open.',
                          style: OrangeTypography.bodyMuted,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Dismiss notification hint',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      color: OrangeColors.textSecondary,
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: alert.dismissPermissionHint,
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: OrangeColors.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ).copyWith(foregroundBuilder: roomForWrappedLabel),
                    onPressed: alert.openNotificationSettings,
                    child: const Text('Open settings'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
