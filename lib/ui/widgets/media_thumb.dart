import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../theme/sift_theme.dart';

/// Thumbnail for a photo-library asset, cached for the session.
class MediaThumb extends StatelessWidget {
  const MediaThumb({super.key, required this.assetId, this.seed = 0});

  final String assetId;
  final int seed;

  static final _cache = <String, Future<Uint8List?>>{};

  static Future<Uint8List?> _load(String id) async {
    try {
      final e = await AssetEntity.fromId(id);
      return await e?.thumbnailDataWithSize(const ThumbnailSize.square(240), quality: 80);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (assetId.startsWith('demo:')) return _placeholder(seed);
    return FutureBuilder<Uint8List?>(
      future: _cache.putIfAbsent(assetId, () => _load(assetId)),
      builder: (_, snap) {
        final data = snap.data;
        if (data == null) return _placeholder(seed, loading: snap.connectionState != ConnectionState.done);
        return Image.memory(data, fit: BoxFit.cover, gaplessPlayback: true);
      },
    );
  }

  static Widget _placeholder(int seed, {bool loading = false}) {
    const palette = [SiftColors.violet, SiftColors.sky, SiftColors.mint, SiftColors.pink, SiftColors.amber];
    final a = palette[seed % palette.length];
    final b = palette[(seed + 2) % palette.length];
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: loading ? 0.35 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [a.withValues(alpha: 0.5), b.withValues(alpha: 0.25)],
          ),
        ),
      ),
    );
  }
}
