import 'package:audioplayers/audioplayers.dart';

abstract interface class ClickAudio {
  Future<void> initialize();
  Future<void> play({required bool accent});
  Future<void> dispose();
}

/// Uses audioplayers' native/web adapters. Call initialize after a user gesture
/// on Web. Real click assets must be supplied before enabling the metronome UI.
class AssetClickAudio implements ClickAudio {
  AssetClickAudio({required this.highAsset, required this.lowAsset});
  final String highAsset;
  final String lowAsset;
  AudioPlayer? _high;
  AudioPlayer? _low;

  @override
  Future<void> initialize() async {
    _high ??= AudioPlayer();
    _low ??= AudioPlayer();
    await _high!.setReleaseMode(ReleaseMode.stop);
    await _low!.setReleaseMode(ReleaseMode.stop);
  }

  @override
  Future<void> play({required bool accent}) async {
    final player = accent ? _high : _low;
    if (player == null) throw StateError('Audio chưa được khởi tạo.');
    await player.play(AssetSource(accent ? highAsset : lowAsset));
  }

  @override
  Future<void> dispose() async {
    await _high?.dispose();
    await _low?.dispose();
    _high = null;
    _low = null;
  }
}
