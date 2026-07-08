import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/journal_entry.dart';
import '../models/feed_entry.dart';
import '../models/nappy_change.dart';
import '../models/sleep_schedule.dart';

/// Notion integration service.
///
/// Setup instructions for users:
/// 1. Go to https://www.notion.so/my-integrations and create a new integration.
///    Copy the "Internal Integration Token".
/// 2. In Notion, create a new database named "NightNest Log" with these properties:
///      Name        – Title (default)
///      Type        – Select
///      Date        – Date
///      Mood        – Select
///      Sub Type    – Select
///      Duration    – Number
///      Amount      – Text
///      Notes       – Text
/// 3. Open the database page, click "..." > "Connections" and add your integration.
/// 4. Copy the database ID from the URL:
///      https://www.notion.so/[workspace]/[DATABASE_ID]?v=...
/// 5. Paste both values into Night Nest Settings > Notion Sync.
class NotionService {
  static const _baseUrl = 'https://api.notion.com/v1';
  static const _notionVersion = '2022-06-28';

  static const _tokenKey = 'notion_integration_token_v1';
  static const _databaseIdKey = 'notion_database_id_v1';

  // ─── Credentials ───────────────────────────────────────────────────────────

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  Future<String?> getDatabaseId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_databaseIdKey);
  }

  Future<void> saveCredentials({
    required String token,
    required String databaseId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.trim());
    await prefs.setString(_databaseIdKey, databaseId.trim());
  }

  Future<bool> isConfigured() async {
    final token = await getToken();
    final dbId = await getDatabaseId();
    return token != null &&
        token.isNotEmpty &&
        dbId != null &&
        dbId.isNotEmpty;
  }

  // ─── HTTP helpers ───────────────────────────────────────────────────────────

  Map<String, String> _headers(String token) => {
        'Authorization': 'Bearer $token',
        'Notion-Version': _notionVersion,
        'Content-Type': 'application/json',
      };

  Future<bool> _createPage(Map<String, dynamic> body) async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) return false;

      final response = await http
          .post(
            Uri.parse('$_baseUrl/pages'),
            headers: _headers(token),
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        debugPrint('[Notion] Create page failed (${response.statusCode}): ${response.body}');
        return false;
      }
      return true;
    } catch (e) {
      debugPrint('[Notion] Error creating page: $e');
      return false;
    }
  }

  // ─── Public sync methods ────────────────────────────────────────────────────

  Future<bool> addJournalEntry(JournalEntry entry) async {
    final dbId = await getDatabaseId();
    if (dbId == null || dbId.isEmpty) return false;

    final date = entry.timestamp.toIso8601String().split('T')[0];
    final name = '📝 Journal – ${entry.mood ?? 'Note'} – $date';

    return _createPage({
      'parent': {'database_id': dbId},
      'properties': {
        'Name': {
          'title': [
            {
              'text': {'content': _truncate(name, 100)},
            },
          ],
        },
        'Type': {
          'select': {'name': 'Journal'},
        },
        'Date': {
          'date': {'start': entry.timestamp.toIso8601String()},
        },
        if (entry.mood != null)
          'Mood': {
            'select': {'name': entry.mood!},
          },
        'Notes': {
          'rich_text': [
            {
              'text': {'content': _truncate(entry.text, 2000)},
            },
          ],
        },
      },
    });
  }

  Future<bool> addFeedEntry(FeedEntry entry) async {
    final dbId = await getDatabaseId();
    if (dbId == null || dbId.isEmpty) return false;

    final name = '🍼 ${entry.displayType} – ${entry.displayTime}';

    final props = <String, dynamic>{
      'Name': {
        'title': [
          {
            'text': {'content': _truncate(name, 100)},
          },
        ],
      },
      'Type': {
        'select': {'name': 'Feed'},
      },
      'Date': {
        'date': {'start': entry.timestamp.toIso8601String()},
      },
      'Sub Type': {
        'select': {'name': entry.type},
      },
    };

    if (entry.amount != null && entry.amount!.isNotEmpty) {
      props['Amount'] = {
        'rich_text': [
          {
            'text': {'content': _truncate(entry.amount!, 200)},
          },
        ],
      };
    }
    if (entry.notes != null && entry.notes!.isNotEmpty) {
      props['Notes'] = {
        'rich_text': [
          {
            'text': {'content': _truncate(entry.notes!, 2000)},
          },
        ],
      };
    }

    return _createPage({'parent': {'database_id': dbId}, 'properties': props});
  }

  Future<bool> addNappyChange(NappyChange change) async {
    final dbId = await getDatabaseId();
    if (dbId == null || dbId.isEmpty) return false;

    final types = change.types.join(', ');
    final date = change.timestamp.toIso8601String().split('T')[0];
    final name = '🧷 Nappy ($types) – $date';

    final props = <String, dynamic>{
      'Name': {
        'title': [
          {
            'text': {'content': _truncate(name, 100)},
          },
        ],
      },
      'Type': {
        'select': {'name': 'Nappy'},
      },
      'Date': {
        'date': {'start': change.timestamp.toIso8601String()},
      },
      'Sub Type': {
        'select': {'name': types},
      },
    };

    if (change.notes != null && change.notes!.isNotEmpty) {
      props['Notes'] = {
        'rich_text': [
          {
            'text': {'content': _truncate(change.notes!, 2000)},
          },
        ],
      };
    }

    return _createPage({'parent': {'database_id': dbId}, 'properties': props});
  }

  /// Call this when a sleep/feed session is completed (has an endTime).
  Future<bool> addSleepEntry(SleepEntry entry) async {
    final dbId = await getDatabaseId();
    if (dbId == null || dbId.isEmpty) return false;

    final label = entry.type == 'sleep' ? '😴 Sleep' : '🍽 Feed Session';
    final date = entry.startTime.toIso8601String().split('T')[0];
    final name = '$label – $date (${entry.calculatedDuration} min)';

    final dateValue = entry.endTime != null
        ? {
            'start': entry.startTime.toIso8601String(),
            'end': entry.endTime!.toIso8601String(),
          }
        : {'start': entry.startTime.toIso8601String()};

    final props = <String, dynamic>{
      'Name': {
        'title': [
          {
            'text': {'content': _truncate(name, 100)},
          },
        ],
      },
      'Type': {
        'select': {'name': 'Sleep'},
      },
      'Date': {'date': dateValue},
      'Sub Type': {
        'select': {'name': entry.type},
      },
      'Duration': {'number': entry.calculatedDuration},
    };

    if (entry.notes != null && entry.notes!.isNotEmpty) {
      props['Notes'] = {
        'rich_text': [
          {
            'text': {'content': _truncate(entry.notes!, 2000)},
          },
        ],
      };
    }

    return _createPage({'parent': {'database_id': dbId}, 'properties': props});
  }

  Future<bool> addReflection({
    required String date,
    required double moodValue,
    required String moodLabel,
    required String reflection,
    required String intention,
  }) async {
    final dbId = await getDatabaseId();
    if (dbId == null || dbId.isEmpty) return false;

    final name = '🌙 Reflection – $date';

    final parts = <String>[];
    if (reflection.isNotEmpty) parts.add('Reflection:\n$reflection');
    if (intention.isNotEmpty) parts.add('Intention:\n$intention');
    final notes = parts.join('\n\n');

    final props = <String, dynamic>{
      'Name': {
        'title': [
          {
            'text': {'content': _truncate(name, 100)},
          },
        ],
      },
      'Type': {
        'select': {'name': 'Reflection'},
      },
      'Date': {
        'date': {'start': '${date}T00:00:00.000Z'},
      },
      'Mood': {
        'select': {'name': moodLabel},
      },
      'Duration': {'number': moodValue.toInt()},
    };

    if (notes.isNotEmpty) {
      props['Notes'] = {
        'rich_text': [
          {
            'text': {'content': _truncate(notes, 2000)},
          },
        ],
      };
    }

    return _createPage({'parent': {'database_id': dbId}, 'properties': props});
  }

  // ─── Connection test ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> testConnection() async {
    final token = await getToken();
    final dbId = await getDatabaseId();

    if (token == null || token.isEmpty) {
      return {'success': false, 'message': 'No integration token set'};
    }
    if (dbId == null || dbId.isEmpty) {
      return {'success': false, 'message': 'No database ID set'};
    }

    try {
      final response = await http
          .get(
            Uri.parse('$_baseUrl/databases/$dbId'),
            headers: _headers(token),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final titleList = data['title'] as List?;
        final title = titleList?.isNotEmpty == true
            ? (titleList!.first as Map<String, dynamic>)['plain_text'] ?? 'Untitled'
            : 'Untitled';
        return {'success': true, 'message': 'Connected to "$title"'};
      } else {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': data['message'] ?? 'Failed (${response.statusCode})',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'Error: $e'};
    }
  }

  // ─── Utility ────────────────────────────────────────────────────────────────

  String _truncate(String text, int max) =>
      text.length > max ? '${text.substring(0, max - 3)}...' : text;
}
