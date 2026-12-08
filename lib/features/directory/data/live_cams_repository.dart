import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

class LiveCamRoom {
  const LiveCamRoom({
    required this.username,
    required this.displayName,
    required this.age,
    required this.gender,
    required this.isHd,
    required this.numUsers,
    required this.roomSubject,
    required this.tags,
    required this.imageUrl,
    required this.chatRoomUrl,
    required this.location,
  });

  final String username;
  final String displayName;
  final int? age;
  final String gender;
  final bool isHd;
  final int numUsers;
  final String roomSubject;
  final List<String> tags;
  final String imageUrl;
  final String chatRoomUrl;
  final String location;

  static String _normalizeImageUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('//')) return 'https:$trimmed';
    return trimmed;
  }

  factory LiveCamRoom.fromJson(
    Map<String, dynamic> json, {
    String fallbackWm = 'rAYdK',
    String fallbackTrack = 'onlycatalogue_home',
  }) {
    final username = (json['username'] ?? '').toString().trim();
    final rawChatUrl = (json['chatRoomUrl'] ?? json['chat_room_url'] ?? '')
        .toString()
        .trim();
    final chatRoomUrl = rawChatUrl.isNotEmpty
        ? rawChatUrl
        : (username.isNotEmpty
            ? 'https://chaturbate.com/${Uri.encodeComponent(username)}/?wm=${Uri.encodeComponent(fallbackWm)}&track=${Uri.encodeComponent(fallbackTrack)}'
            : '');

    final rawAge = json['age'];
    final parsedAge =
        rawAge is int ? rawAge : int.tryParse('${rawAge ?? ''}');

    final rawImage = (json['imageUrl'] ??
            json['image_url'] ??
            json['image_url_360x270'] ??
            json['image_url_240x180'] ??
            '')
        .toString();

    return LiveCamRoom(
      username: username,
      displayName: (json['displayName'] ??
              json['display_name'] ??
              username)
          .toString()
          .trim(),
      age: (parsedAge != null && parsedAge > 0) ? parsedAge : null,
      gender: (json['gender'] ?? 'f').toString().trim().toLowerCase(),
      isHd: json['isHd'] == true || json['is_hd'] == true,
      numUsers: ((json['numUsers'] ?? json['num_users']) as num?)?.toInt() ?? 0,
      roomSubject: (json['roomSubject'] ?? json['room_subject'] ?? '')
          .toString()
          .trim(),
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      imageUrl: _normalizeImageUrl(rawImage),
      chatRoomUrl: chatRoomUrl,
      location: (json['location'] ?? '').toString().trim(),
    );
  }
}

class LiveCamsQuery {
  const LiveCamsQuery({
    this.gender = 'f',
    this.tag = '',
    this.track = 'onlycatalogue_home',
    this.limit = 16,
  });

  final String gender;
  final String tag;
  final String track;
  final int limit;

  @override
  bool operator ==(Object other) =>
      other is LiveCamsQuery &&
      other.gender == gender &&
      other.tag == tag &&
      other.track == track &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(gender, tag, track, limit);
}

List<LiveCamRoom> _parseRoomsPayload(
  Object? decodedRaw, {
  required String fallbackWm,
  required String fallbackTrack,
}) {
  final List<dynamic> rawList;
  if (decodedRaw is List<dynamic>) {
    rawList = decodedRaw;
  } else if (decodedRaw is Map<String, dynamic>) {
    rawList = (decodedRaw['rooms'] as List<dynamic>?) ??
        (decodedRaw['results'] as List<dynamic>?) ??
        const [];
  } else {
    rawList = const [];
  }

  return rawList
      .whereType<Map<String, dynamic>>()
      .map(
        (item) => LiveCamRoom.fromJson(
          item,
          fallbackWm: fallbackWm,
          fallbackTrack: fallbackTrack,
        ),
      )
      .where((r) => r.chatRoomUrl.isNotEmpty)
      .toList();
}

Future<List<LiveCamRoom>> _fetchDirectFromChaturbate(
  LiveCamsQuery query,
  String fallbackWm,
) async {
  final directUri = Uri.parse(
    'https://chaturbate.com/api/public/affiliates/onlinerooms/',
  ).replace(
    queryParameters: {
      'wm': fallbackWm,
      'client_ip': 'request_ip',
      'track': query.track,
      'limit': '${query.limit}',
      if (query.gender.isNotEmpty && query.gender != 'all')
        'gender': query.gender,
      if (query.tag.trim().isNotEmpty) 'tag': query.tag.trim(),
    },
  );

  final res = await http.get(directUri).timeout(const Duration(seconds: 12));
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw StateError('Chaturbate feed returned HTTP ${res.statusCode}.');
  }

  final body = res.body.trim();
  if (body.isEmpty || body.startsWith('<')) {
    throw StateError('Chaturbate feed returned non-JSON content.');
  }

  final decoded = jsonDecode(body);
  return _parseRoomsPayload(
    decoded,
    fallbackWm: fallbackWm,
    fallbackTrack: query.track,
  );
}

final liveCamsProvider =
    FutureProvider.autoDispose.family<List<LiveCamRoom>, LiveCamsQuery>(
  (ref, query) async {
    const apiBase = String.fromEnvironment(
      'R2_API_BASE_URL',
      defaultValue: 'https://onlycatalogue.com',
    );
    const fallbackWm = String.fromEnvironment(
      'CHATURBATE_WM_CODE',
      defaultValue: 'rAYdK',
    );

    final cleanBase = apiBase.replaceAll(RegExp(r'/+$'), '');
    final proxyUri = Uri.parse('$cleanBase/api/live-cams').replace(
      queryParameters: {
        'gender': query.gender,
        if (query.tag.trim().isNotEmpty) 'tag': query.tag.trim(),
        'track': query.track,
        'limit': '${query.limit}',
      },
    );

    try {
      final res = await http.get(proxyUri).timeout(const Duration(seconds: 10));
      final contentType = (res.headers['content-type'] ?? '').toLowerCase();
      final body = res.body.trim();

      // If proxy returned valid JSON, parse it directly
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          !contentType.contains('text/html') &&
          body.isNotEmpty &&
          !body.startsWith('<')) {
        final decoded = jsonDecode(body);
        final rooms = _parseRoomsPayload(
          decoded,
          fallbackWm: fallbackWm,
          fallbackTrack: query.track,
        );
        if (rooms.isNotEmpty) return rooms;
      }
    } catch (_) {
      // Fall through to direct affiliate JSON endpoint
    }

    // Fallback: fetch directly from Chaturbate's public affiliate JSON API
    return _fetchDirectFromChaturbate(query, fallbackWm);
  },
);