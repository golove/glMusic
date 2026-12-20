import 'dart:math' as math;
import '../l10n/app_strings.dart';

class Artist {
  final int id;
  final String name;
  final String picUrl;

  const Artist({
    required this.id,
    required this.name,
    this.picUrl = '',
  });

  factory Artist.fromJson(Map<String, dynamic> json) {
    return Artist(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? S.unknownArtist,
      picUrl: (json['picUrl'] ?? json['img1v1Url'] ?? '') as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'picUrl': picUrl,
  };
}

class Album {
  final int id;
  final String name;
  final String picUrl;
  final Artist? artist;
  final int? publishTime;

  const Album({
    required this.id,
    required this.name,
    this.picUrl = '',
    this.artist,
    this.publishTime,
  });

  factory Album.fromJson(Map<String, dynamic> json) {
    return Album(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? S.unknownAlbum,
      picUrl: (json['picUrl'] ?? '') as String,
      artist: json['artist'] != null
          ? Artist.fromJson(json['artist'] as Map<String, dynamic>)
          : null,
      publishTime: (json['publishTime'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'picUrl': picUrl,
    if (artist != null) 'artist': artist!.toJson(),
    'publishTime': publishTime,
  };
}

class Song {
  final int id;
  final String name;
  final List<Artist> artists;
  final String artistText;
  final Album album;
  final int duration; // in milliseconds
  final String durationText;
  final String? url;

  const Song({
    required this.id,
    required this.name,
    required this.artists,
    required this.artistText,
    required this.album,
    required this.duration,
    required this.durationText,
    this.url,
  });

  factory Song.fromRaw(Map<String, dynamic> raw) {
    final rawArtists = (raw['ar'] ?? raw['artists'] ?? []) as List<dynamic>;
    final artists =
        rawArtists.map((a) => Artist.fromJson(a as Map<String, dynamic>)).toList();
    final artistText =
        artists.isNotEmpty ? artists.map((a) => a.name).join(' / ') : S.unknownArtist;

    final rawAlbum = (raw['al'] ?? raw['album'] ?? {}) as Map<String, dynamic>;
    final album = Album.fromJson(rawAlbum);

    final duration = ((raw['dt'] ?? raw['duration'] ?? 0) as num).toInt();
    final durSec = duration ~/ 1000;
    final min = durSec ~/ 60;
    final sec = durSec % 60;
    final durationText = '$min:${sec < 10 ? '0' : ''}$sec';

    return Song(
      id: (raw['id'] as num?)?.toInt() ?? 0,
      name: (raw['name'] ?? S.unknownSong) as String,
      artists: artists,
      artistText: artistText,
      album: album,
      duration: duration,
      durationText: durationText,
      url: raw['url'] as String?,
    );
  }

  factory Song.fromJson(Map<String, dynamic> json) {
    final artists = ((json['artists'] ?? []) as List<dynamic>)
        .map((a) => Artist.fromJson(a as Map<String, dynamic>))
        .toList();
    return Song(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? S.unknownSong,
      artists: artists,
      artistText: json['artistText'] as String? ?? '',
      album: Album.fromJson((json['album'] ?? {}) as Map<String, dynamic>),
      duration: ((json['duration'] ?? 0) as num).toInt(),
      durationText: json['durationText'] as String? ?? '0:00',
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'artists': artists.map((a) => a.toJson()).toList(),
    'artistText': artistText,
    'album': album.toJson(),
    'duration': duration,
    'durationText': durationText,
    'url': url,
  };
}

class Playlist {
  final int id;
  final String name;
  final String coverImgUrl;
  final String? description;
  final int? playCount;
  final int? trackCount;
  final int? userId;
  final Map<String, dynamic>? creator;

  const Playlist({
    required this.id,
    required this.name,
    required this.coverImgUrl,
    this.description,
    this.playCount,
    this.trackCount,
    this.userId,
    this.creator,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    final creator = json['creator'] as Map<String, dynamic>?;
    return Playlist(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? S.featuredPlaylist,
      coverImgUrl: (json['coverImgUrl'] ?? json['picUrl'] ?? '') as String,
      description: (json['description'] ?? json['copywriter']) as String?,
      playCount: (json['playCount'] as num?)?.toInt(),
      trackCount: (json['trackCount'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt() ??
          (creator?['userId'] as num?)?.toInt(),
      creator: creator,
    );
  }
}

class CustomPlaylist {
  final String id;
  final String name;
  final String description;
  final List<Song> songs;
  final int createdAtMs;

  const CustomPlaylist({
    required this.id,
    required this.name,
    this.description = '',
    this.songs = const [],
    required this.createdAtMs,
  });

  String? get coverUrl {
    for (final s in songs) {
      if (s.album.picUrl.isNotEmpty) return s.album.picUrl;
    }
    return null;
  }

  CustomPlaylist copyWith({
    String? name,
    String? description,
    List<Song>? songs,
  }) {
    return CustomPlaylist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      songs: songs ?? this.songs,
      createdAtMs: createdAtMs,
    );
  }

  factory CustomPlaylist.fromJson(Map<String, dynamic> json) {
    final rawSongs = (json['songs'] ?? []) as List<dynamic>;
    return CustomPlaylist(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? S.customPlaylists,
      description: json['description'] as String? ?? '',
      songs: rawSongs
          .map((s) => Song.fromJson(s as Map<String, dynamic>))
          .toList(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'songs': songs.map((s) => s.toJson()).toList(),
    'createdAtMs': createdAtMs,
  };
}

class BannerItem {
  final String imageUrl;
  final int? targetId;
  final int? targetType;
  final String typeTitle;
  final String? url;

  const BannerItem({
    required this.imageUrl,
    this.targetId,
    this.targetType,
    required this.typeTitle,
    this.url,
  });

  factory BannerItem.fromJson(Map<String, dynamic> json) {
    return BannerItem(
      imageUrl: (json['pic'] ?? json['imageUrl'] ?? '') as String,
      targetId: (json['targetId'] as num?)?.toInt(),
      targetType: (json['targetType'] as num?)?.toInt(),
      typeTitle: json['typeTitle'] as String? ?? S.recommended,
      url: json['url'] as String?,
    );
  }
}

class LyricWord {
  final double time; // seconds
  final double duration; // seconds
  final String text;

  const LyricWord({
    required this.time,
    required this.duration,
    required this.text,
  });
}

class LyricLine {
  final double time; // seconds
  final String text;
  final String? translation;
  final double duration; // seconds
  final List<LyricWord> words;

  const LyricLine({
    required this.time,
    required this.text,
    this.translation,
    this.duration = 4.0,
    this.words = const [],
  });

  bool get isWordSynced => words.isNotEmpty;

  /// Character-weighted karaoke fill progress in [0.0, 1.0] at [timeSec].
  double progressAt(double timeSec) {
    if (timeSec <= time) return 0.0;

    if (words.isEmpty) {
      final dur = duration > 0 ? duration : 4.0;
      return ((timeSec - time) / dur).clamp(0.0, 1.0);
    }

    int totalChars = 0;
    for (final w in words) {
      totalChars += math.max(1, w.text.length);
    }
    if (totalChars <= 0) return 1.0;

    double completedChars = 0.0;
    for (final w in words) {
      final charWeight = math.max(1, w.text.length).toDouble();
      final wEnd = w.time + math.max(0.05, w.duration);
      if (timeSec >= wEnd) {
        completedChars += charWeight;
      } else if (timeSec > w.time) {
        final wordFrac =
            ((timeSec - w.time) / math.max(0.05, w.duration)).clamp(0.0, 1.0);
        completedChars += charWeight * wordFrac;
        break;
      } else {
        // Currently in an inter-word pause; hold previous word boundary steady.
        break;
      }
    }

    return (completedChars / totalChars).clamp(0.0, 1.0);
  }
}

enum SoundQuality {
  standard('standard'),
  exhigh('exhigh'),
  lossless('lossless'),
  hires('hires');

  final String code;
  const SoundQuality(this.code);

  String get label {
    switch (this) {
      case SoundQuality.standard:
        return S.qualityStandard;
      case SoundQuality.exhigh:
        return S.qualityVeryHigh;
      case SoundQuality.lossless:
        return S.lossless;
      case SoundQuality.hires:
        return 'Hi-Res';
    }
  }

  String get subtitle {
    switch (this) {
      case SoundQuality.standard:
        return S.qualityStandardSubtitle;
      case SoundQuality.exhigh:
        return S.qualityVeryHighSubtitle;
      case SoundQuality.lossless:
        return S.qualityLosslessSubtitle;
      case SoundQuality.hires:
        return S.qualityHiResSubtitle;
    }
  }

  bool get isLossless => this == SoundQuality.lossless || this == SoundQuality.hires;
  bool get isHiRes => this == SoundQuality.hires;
}

class AudioQualitySpec {
  final String level;
  final String format;
  final int bitrate; // bps
  final int sampleRate; // Hz
  final int bitDepth; // bits
  final int size; // bytes
  final bool isTrial;
  final String? sourceName;

  const AudioQualitySpec({
    required this.level,
    required this.format,
    required this.bitrate,
    required this.sampleRate,
    required this.bitDepth,
    this.size = 0,
    this.isTrial = false,
    this.sourceName,
  });

  bool get isHiRes =>
      !isTrial &&
      (level == 'hires' ||
          level == 'jymaster' ||
          level == 'sky' ||
          bitDepth >= 24 ||
          sampleRate > 48000);

  bool get isLossless =>
      !isTrial &&
      (isHiRes ||
          level == 'lossless' ||
          format.toUpperCase() == 'FLAC' ||
          format.toUpperCase() == 'ALAC' ||
          bitrate >= 700000);

  String get formattedSampleRate {
    final khz = sampleRate / 1000.0;
    return khz == khz.roundToDouble()
        ? '${khz.round()} kHz'
        : '${khz.toStringAsFixed(1)} kHz';
  }

  String get formattedBitDepth => '$bitDepth-bit';

  String get formattedBitrate {
    if (bitrate >= 1000) {
      return '${(bitrate / 1000).round()} kbps';
    }
    return '$bitrate bps';
  }

  String get formattedSize {
    if (size <= 0) return S.unknown;
    final mb = size / (1024.0 * 1024.0);
    return '${mb.toStringAsFixed(1)} MB';
  }

  String get technicalSummary =>
      '$formattedBitDepth / $formattedSampleRate · ${format.toUpperCase()}';

  factory AudioQualitySpec.fromFallback(
    SoundQuality quality, {
    bool isTrial = false,
    String? sourceName,
  }) {
    switch (quality) {
      case SoundQuality.hires:
        return AudioQualitySpec(
          level: quality.code,
          format: 'FLAC',
          bitrate: 1411200,
          sampleRate: 96000,
          bitDepth: 24,
          isTrial: isTrial,
          sourceName: sourceName,
        );
      case SoundQuality.lossless:
        return AudioQualitySpec(
          level: quality.code,
          format: 'FLAC',
          bitrate: 960000,
          sampleRate: 44100,
          bitDepth: 16,
          isTrial: isTrial,
          sourceName: sourceName,
        );
      case SoundQuality.exhigh:
        return AudioQualitySpec(
          level: quality.code,
          format: 'MP3',
          bitrate: 320000,
          sampleRate: 44100,
          bitDepth: 16,
          isTrial: isTrial,
          sourceName: sourceName,
        );
      case SoundQuality.standard:
        return AudioQualitySpec(
          level: quality.code,
          format: 'MP3',
          bitrate: 128000,
          sampleRate: 44100,
          bitDepth: 16,
          isTrial: isTrial,
          sourceName: sourceName,
        );
    }
  }

  factory AudioQualitySpec.fromUrlData(
    Map<String, dynamic> data,
    SoundQuality requested,
  ) {
    final url = (data['url'] as String? ?? '').toLowerCase();
    final level = (data['level'] as String? ?? requested.code).toLowerCase();
    final rawType = (data['type'] as String? ?? '').trim();
    final inferredExt = url.contains('.flac')
        ? 'FLAC'
        : (url.contains('.m4a') || url.contains('.aac'))
            ? 'AAC'
            : url.contains('.mp3')
                ? 'MP3'
                : (level == 'hires' || level == 'lossless' ? 'FLAC' : 'MP3');
    final format = rawType.isNotEmpty ? rawType.toUpperCase() : inferredExt;

    final br = (data['br'] as num?)?.toInt() ?? 0;
    final size = (data['size'] as num?)?.toInt() ?? 0;
    final sr = (data['sr'] as num?)?.toInt() ?? 0;

    final freeTrialInfo = data['freeTrialInfo'];
    final remainTime =
        (data['freeTimeTrialPrivilege']?['remainTime'] as num?)?.toInt() ?? 0;
    final isTrial = freeTrialInfo != null || remainTime > 0;

    final fallback = AudioQualitySpec.fromFallback(requested);
    final effectiveLevel = level.isNotEmpty ? level : requested.code;
    final isHiResLevel = effectiveLevel == 'hires' || effectiveLevel == 'jymaster';
    final isLosslessFormat = format == 'FLAC' || format == 'ALAC';

    return AudioQualitySpec(
      level: effectiveLevel,
      format: format,
      bitrate: br > 0
          ? br
          : (isLosslessFormat ? (isHiResLevel ? 1411200 : 960000) : fallback.bitrate),
      sampleRate: sr > 0 ? sr : (isHiResLevel ? 96000 : 44100),
      bitDepth: isHiResLevel ? 24 : 16,
      size: size,
      isTrial: isTrial,
      sourceName: data['source'] as String?,
    );
  }
}

enum PlayRepeatMode {
  off,
  all,
  one;

  String get label {
    switch (this) {
      case PlayRepeatMode.off:
        return S.repeatOff;
      case PlayRepeatMode.all:
        return S.repeatAll;
      case PlayRepeatMode.one:
        return S.repeatOne;
    }
  }
}

class UserProfile {
  final int userId;
  final String nickname;
  final String avatarUrl;

  const UserProfile({
    required this.userId,
    required this.nickname,
    required this.avatarUrl,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      nickname: json['nickname'] as String? ?? S.neteaseUser,
      avatarUrl: json['avatarUrl'] as String? ?? '',
    );
  }
}
