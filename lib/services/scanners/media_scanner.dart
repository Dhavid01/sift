import 'dart:async';

import 'package:photo_manager/photo_manager.dart';

import '../../models/junk.dart';
import '../../utils/format.dart';

/// Finds media junk in the photo library (iOS & Android).
class MediaScanner {
  static Future<bool>? _access;

  static void resetSession() => _access = null;

  static Future<bool> ensureAccess() => _access ??= () async {
        try {
          final ps = await PhotoManager.requestPermissionExtend(
            requestOption: const PermissionRequestOption(
              iosAccessLevel: IosAccessLevel.readWrite,
              androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: false),
            ),
          );
          return ps.hasAccess;
        } catch (_) {
          return false;
        }
      }();

  static CategoryResult _noAccess(JunkKind kind) => CategoryResult(
        kind: kind,
        items: const [],
        needsAccess: true,
        note: 'Allow photo access so Sift can look through your library.',
      );

  static Future<List<int>> _sizes(List<AssetEntity> assets) async {
    final out = List<int>.filled(assets.length, 0);
    const batch = 24;
    for (var i = 0; i < assets.length; i += batch) {
      final end = (i + batch).clamp(0, assets.length);
      final sizes = await Future.wait([
        for (var j = i; j < end; j++)
          assets[j].fileSize.then((v) => v, onError: (_) => 0),
      ]);
      for (var j = i; j < end; j++) {
        var s = sizes[j - i];
        if (s <= 0) {
          // Rough estimate when the platform can't tell us.
          final a = assets[j];
          s = a.type == AssetType.video
              ? (a.duration * 1500000).toInt()
              : (a.width * a.height * 0.45).toInt();
        }
        out[j] = s;
      }
    }
    return out;
  }

  static bool _isScreenshot(AssetEntity a) {
    // iOS: PHAssetMediaSubtypePhotoScreenshot = 1 << 2.
    if ((a.subtype & 4) != 0) return true;
    final t = (a.title ?? '').toLowerCase();
    final rp = (a.relativePath ?? '').toLowerCase();
    return t.startsWith('screenshot') || rp.contains('screenshot');
  }

  static Future<AssetPathEntity?> _all(RequestType type) async {
    final paths = await PhotoManager.getAssetPathList(type: type, onlyAll: true);
    return paths.isEmpty ? null : paths.first;
  }

  static Future<CategoryResult> screenshots({int limit = 400}) async {
    const kind = JunkKind.screenshots;
    if (!await ensureAccess()) return _noAccess(kind);

    List<AssetEntity> shots = [];
    final albums = await PhotoManager.getAssetPathList(type: RequestType.image, hasAll: false);
    final album = albums.where((p) => p.name.toLowerCase().contains('screenshot')).firstOrNull;
    if (album != null) {
      shots = await album.getAssetListPaged(page: 0, size: limit);
    } else {
      final all = await _all(RequestType.image);
      if (all != null) {
        final recent = await all.getAssetListPaged(page: 0, size: 1500);
        shots = recent.where(_isScreenshot).take(limit).toList();
      }
    }
    final sizes = await _sizes(shots);
    final items = [
      for (var i = 0; i < shots.length; i++)
        JunkItem(
          id: 'shot:${shots[i].id}',
          kind: kind,
          title: 'Screenshot',
          detail: shortDate(shots[i].createDateTime),
          bytes: sizes[i],
          assetId: shots[i].id,
          modified: shots[i].createDateTime,
        ),
    ];
    return CategoryResult(kind: kind, items: items);
  }

  static Future<CategoryResult> largeVideos({int minBytes = 40 * 1000 * 1000, int scan = 500}) async {
    const kind = JunkKind.largeVideos;
    if (!await ensureAccess()) return _noAccess(kind);
    final all = await _all(RequestType.video);
    if (all == null) return const CategoryResult(kind: kind, items: []);
    final vids = await all.getAssetListPaged(page: 0, size: scan);
    final sizes = await _sizes(vids);
    final items = <JunkItem>[];
    for (var i = 0; i < vids.length; i++) {
      if (sizes[i] < minBytes) continue;
      final v = vids[i];
      items.add(JunkItem(
        id: 'video:${v.id}',
        kind: kind,
        title: 'Video · ${formatDuration(v.videoDuration)}',
        detail: shortDate(v.createDateTime),
        bytes: sizes[i],
        assetId: v.id,
        modified: v.createDateTime,
        duration: v.videoDuration,
      ));
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return CategoryResult(kind: kind, items: items.take(80).toList());
  }

  /// Bursts and near-duplicates: same dimensions, taken within 3 seconds.
  static Future<CategoryResult> similarPhotos({int scan = 1200}) async {
    const kind = JunkKind.similarPhotos;
    if (!await ensureAccess()) return _noAccess(kind);
    final all = await _all(RequestType.image);
    if (all == null) return const CategoryResult(kind: kind, items: []);
    final photos = (await all.getAssetListPaged(page: 0, size: scan))
        .where((a) => !_isScreenshot(a))
        .toList()
      ..sort((a, b) => a.createDateTime.compareTo(b.createDateTime));

    final extras = <AssetEntity>[];
    final groupSize = <String, int>{};
    var i = 0;
    while (i < photos.length) {
      var j = i + 1;
      while (j < photos.length &&
          photos[j].width == photos[i].width &&
          photos[j].height == photos[i].height &&
          photos[j].createDateTime.difference(photos[j - 1].createDateTime).inSeconds.abs() <= 3) {
        j++;
      }
      if (j - i > 1) {
        for (var k = i + 1; k < j; k++) {
          extras.add(photos[k]);
          groupSize[photos[k].id] = j - i;
        }
      }
      i = j;
    }
    final picked = extras.reversed.take(300).toList();
    final sizes = await _sizes(picked);
    final items = [
      for (var k = 0; k < picked.length; k++)
        JunkItem(
          id: 'similar:${picked[k].id}',
          kind: kind,
          title: 'Similar shot',
          detail: '1 of ${groupSize[picked[k].id]} · ${shortDate(picked[k].createDateTime)}',
          bytes: sizes[k],
          assetId: picked[k].id,
          modified: picked[k].createDateTime,
        ),
    ];
    return CategoryResult(kind: kind, items: items);
  }

  /// Deletes assets; the OS shows its own confirmation. Returns deleted ids.
  static Future<Set<String>> delete(List<String> ids) async {
    final gone = <String>{};
    const batch = 200;
    for (var i = 0; i < ids.length; i += batch) {
      try {
        final res = await PhotoManager.editor.deleteWithIds(ids.sublist(i, (i + batch).clamp(0, ids.length)));
        gone.addAll(res);
      } catch (_) {}
    }
    return gone;
  }
}
