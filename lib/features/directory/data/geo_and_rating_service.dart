import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web/web.dart' as web;

/// Resolves and caches the visitor's ISO 3166-1 alpha-2 country code (e.g. 'US', 'PH').
final visitorCountryProvider = FutureProvider<String>((ref) async {
  const cacheKey = 'oc_visitor_cc';
  final cached = web.window.sessionStorage.getItem(cacheKey);
  if (cached != null && cached.length == 2) {
    return cached.toUpperCase();
  }

  try {
    final res = await http
        .get(Uri.parse('https://api.country.is'))
        .timeout(const Duration(seconds: 3));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final cc = (data['country'] as String? ?? '').trim().toUpperCase();
      if (cc.length == 2) {
        web.window.sessionStorage.setItem(cacheKey, cc);
        return cc;
      }
    }
  } catch (_) {}

  try {
    final fallback = await http
        .get(Uri.parse('https://ipapi.co/country/'))
        .timeout(const Duration(seconds: 3));
    if (fallback.statusCode == 200) {
      final cc = fallback.body.trim().toUpperCase();
      if (cc.length == 2) {
        web.window.sessionStorage.setItem(cacheKey, cc);
        return cc;
      }
    }
  } catch (_) {}

  return '';
});

class VisitorEngagementRepository {
  final SupabaseClient _client;

  VisitorEngagementRepository(this._client);

  String getOrCreateVoterToken() {
    const key = 'oc_voter_token';
    final existing = web.window.localStorage.getItem(key);
    if (existing != null && existing.length >= 16) {
      return existing;
    }
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    final token = List.generate(24, (_) => chars[rng.nextInt(chars.length)]).join();
    web.window.localStorage.setItem(key, token);
    return token;
  }

  Future<int?> fetchMyRating(String modelId) async {
    final token = getOrCreateVoterToken();
    final res = await _client
        .from('model_ratings')
        .select('rating')
        .eq('model_id', modelId)
        .eq('voter_token', token)
        .maybeSingle();
    return (res?['rating'] as num?)?.toInt();
  }

  Future<void> submitRating({
    required String modelId,
    required int rating,
  }) async {
    final token = getOrCreateVoterToken();
    await _client.from('model_ratings').upsert(
      {
        'model_id': modelId,
        'voter_token': token,
        'rating': rating.clamp(1, 5),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'model_id,voter_token',
    );
  }

  Future<void> recordProfileVisit(String modelId) async {
    try {
      await _client.rpc('increment_model_views', params: {
        'p_model_id': modelId,
      });
    } catch (_) {}
  }

  /// Resolves the protected destination URL via RPC only on human tap,
  /// passing country code and User-Agent so bots and blocked geos receive null.
  Future<String?> resolveProtectedLink({
    required String modelId,
    required String countryCode,
  }) async {
    final ua = web.window.navigator.userAgent;
    final res = await _client.rpc('resolve_creator_link', params: {
      'p_model_id': modelId,
      'p_country_code': countryCode,
      'p_user_agent': ua,
    });
    final url = res?.toString().trim() ?? '';
    return url.isEmpty ? null : url;
  }
}

final visitorEngagementProvider = Provider<VisitorEngagementRepository>((ref) {
  return VisitorEngagementRepository(Supabase.instance.client);
});