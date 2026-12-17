import 'dart:async';

import 'package:hiddify/core/directories/directories_provider.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/features/crash_report/data/crash_excerpt.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcommon/common.pb.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final _log = appLogger('CrashReport');

final crashReportNotifierProvider = NotifierProvider<CrashReportNotifier, CrashReport?>(CrashReportNotifier.new);

/// After a crash, the next run offers to send a report: the core archives what the crashed
/// process wrote to stderr, the app keeps its own crashes in app_crashes/ (crash_excerpt.dart),
/// and this shows the dialog once for the newest of them all. The name of the newest report the
/// user has seen is kept, so a crash is offered once, whether the user sent it or not.
/// On desktop the app starts the core's process again when it crashes, so a crash there is also
/// offered as soon as the core has come back, without waiting for the next run.
class CrashReportNotifier extends Notifier<CrashReport?> {
  @override
  CrashReport? build() {
    // HLP2VPN does not interrupt users with automatic crash-report dialogs.
    // Diagnostic reports remain available from the app's manual report entry points.
    return null;
  }

  bool _checked = false;
  bool _offering = false;

  /// Automatic crash prompts are disabled in HLP2VPN. Keep this method as a no-op because
  /// startup still calls it; users can submit diagnostics manually from the report screen.
  Future<void> checkOnStart() async {}

  Future<void> _offer(List<CrashReport> reports) async {
    // one dialog at a time: a crash while it is open is offered after it, by the next check
    if (_offering) return;
    final crashes = reports.where((report) => report.isCrash).toList()
      ..sort((a, b) => a.crashedAt.compareTo(b.crashedAt));
    if (crashes.isEmpty) return;
    final newest = crashes.last;
    final key = _seenKey(newest);
    if (key == ref.read(Preferences.lastSeenCrashReport)) return;
    _log.info('new crash report ${newest.name} (${newest.source}), asking to send it');
    _offering = true;
    try {
      // Persist before opening the dialog. If Android kills the app while the report is
      // visible (or the user force-closes it), the same crash must not prompt on every launch.
      await ref.read(Preferences.lastSeenCrashReport.notifier).update(key);
      state = newest;
      await ref.read(dialogNotifierProvider.notifier).showCrashReport();
    } finally {
      state = null;
      _offering = false;
    }
  }

  /// An archived report is named by its time, but a live stderr file (an engine that crashed and
  /// has not started again) keeps its name from one crash to the next, so its time tells them apart.
  static String _seenKey(CrashReport report) =>
      report.source == report.name ? '${report.name}@${report.crashedAt}' : report.name;
}
