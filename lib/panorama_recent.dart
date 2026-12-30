import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'models/watch_next_program.dart';

/// Orders "continue watching" by when a video was last watched.
///
/// Apps do not always keep the Watch Next engagement time up to date, so a
/// changed playback position also counts as watching.
class RecentOrder {
  RecentOrder(this.prefs);

  static const _key = 'watchSeen', _limit = 200;
  final SharedPreferences prefs;

  // A title survives apps re-publishing their rows under new ids.
  String _id(WatchNextProgram v) => '${v.packageName}|${v.title}';

  /// Video to [playback position, time it was seen changing].
  Map<String, dynamic> _load() =>
      jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;

  void _save(Map<String, dynamic> seen) {
    final entries = seen.entries.toList()
      ..sort((a, b) => (b.value[1] as int).compareTo(a.value[1] as int));
    final text = jsonEncode(Map.fromEntries(entries.take(_limit)));
    if (text != prefs.getString(_key)) prefs.setString(_key, text);
  }

  void watched(WatchNextProgram v, {DateTime? now}) {
    final seen = _load();
    seen[_id(v)] = [
      v.playbackPosition,
      (now ?? DateTime.now()).millisecondsSinceEpoch
    ];
    _save(seen);
  }

  List<WatchNextProgram> sort(List<WatchNextProgram> programs,
      {DateTime? now}) {
    if (programs.isEmpty) return programs;
    final time = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final seen = _load();
    final firstRun = seen.isEmpty;
    final times = <WatchNextProgram, int>{};
    for (final v in programs) {
      final old = seen[_id(v)];
      var local = old == null ? (firstRun ? 0 : time) : old[1] as int;
      if (old != null && old[0] != v.playbackPosition) local = time;
      seen[_id(v)] = [v.playbackPosition, local];
      var reported = v.lastEngagementTime;
      if (reported > 0 && reported < 10000000000) reported *= 1000;
      times[v] = math.max(local, math.min(reported, time));
    }
    _save(seen);
    return [...programs]..sort((a, b) {
        final order = times[b]!.compareTo(times[a]!);
        return order != 0 ? order : b.id.compareTo(a.id);
      });
  }
}
