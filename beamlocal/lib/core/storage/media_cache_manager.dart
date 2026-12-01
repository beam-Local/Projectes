import 'media_asset_session.dart';
import 'transfer_file.dart';

/// Process-wide cache of loaded results and their pagination sessions.
final class MediaCacheManager {
  MediaCacheManager._();

  static final MediaCacheManager instance = MediaCacheManager._();

  final Map<TransferFileCategory, MediaCategorySnapshot> _snapshots =
      <TransferFileCategory, MediaCategorySnapshot>{};
  final Map<TransferFileCategory, Future<MediaCategorySnapshot>> _loads =
      <TransferFileCategory, Future<MediaCategorySnapshot>>{};
  final Map<TransferFileCategory, Future<MediaCategorySnapshot>> _pageLoads =
      <TransferFileCategory, Future<MediaCategorySnapshot>>{};
  final Map<TransferFileCategory, int> _generations =
      <TransferFileCategory, int>{};

  Future<MediaCategorySnapshot> loadCategory(
    TransferFileCategory category,
    Future<MediaCategorySnapshot> Function() loader, {
    bool refresh = false,
  }) async {
    if (refresh) {
      _generations[category] = (_generations[category] ?? 0) + 1;
      _snapshots.remove(category);
      _loads.remove(category);
      _pageLoads.remove(category);
    }
    final cached = _snapshots[category];
    if (cached != null) return cached;
    final inFlight = _loads[category];
    if (inFlight != null) return inFlight;

    final generation = _generations[category] ?? 0;
    late final Future<MediaCategorySnapshot> load;
    load = loader()
        .then((snapshot) {
          if ((_generations[category] ?? 0) == generation) {
            _snapshots[category] = snapshot;
          }
          return snapshot;
        })
        .whenComplete(() {
          if (identical(_loads[category], load)) _loads.remove(category);
        });
    _loads[category] = load;
    return load;
  }

  Future<MediaCategorySnapshot> loadNextPage(
    TransferFileCategory category,
  ) async {
    final inFlight = _pageLoads[category];
    if (inFlight != null) return inFlight;
    final current = _snapshots[category];
    if (current == null || current.session == null || !current.hasMore) {
      return current ?? const MediaCategorySnapshot(items: <TransferFile>[]);
    }
    final generation = _generations[category] ?? 0;
    final session = current.session;
    if (session == null) return current;

    late final Future<MediaCategorySnapshot> pageLoad;
    pageLoad = () async {
      try {
        final nextPage = await session.loadNextPage();
        final updated = current.withAppended(nextPage);
        if ((_generations[category] ?? 0) == generation) {
          _snapshots[category] = updated;
        }
        return updated;
      } finally {
        if (identical(_pageLoads[category], pageLoad)) {
          _pageLoads.remove(category);
        }
      }
    }();
    _pageLoads[category] = pageLoad;
    return pageLoad;
  }

  bool hasMore(TransferFileCategory category) =>
      _snapshots[category]?.hasMore ?? false;

  void clear(TransferFileCategory category) {
    _generations[category] = (_generations[category] ?? 0) + 1;
    _snapshots.remove(category);
    _loads.remove(category);
    _pageLoads.remove(category);
  }
}
