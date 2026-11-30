import 'api_service.dart';

/// 그룹 타이머(벼락치기) 생성·초대 관련 API
class GroupService {
  /// 그룹 타이머 생성 + 친구 초대 (POST /timers/group)
  static Future<Map<String, dynamic>> createGroup({
    required String todo,
    required DateTime deadline,
    required List<int> invitedUserIds,
  }) async {
    final res = await ApiService.post(
      '/timers/group',
      data: {
        'todo': todo,
        // 시간대 혼선을 막기 위해 UTC(Z)로 보냄
        'deadline': deadline.toUtc().toIso8601String(),
        'invitedUserIds': invitedUserIds,
      },
    );
    return Map<String, dynamic>.from(res.data);
  }

  /// 내가 받은 그룹 초대 목록 (GET /timers/group/invites)
  /// 웹은 FCM 푸시를 받을 수 없어서 화면 진입 시 이 API로 확인한다.
  static Future<List<Map<String, dynamic>>> getInvites() async {
    try {
      final res = await ApiService.get('/timers/group/invites');
      return (res.data as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (e) {
      print('GroupService.getInvites error: $e');
      return [];
    }
  }

  /// 초대 수락 (POST /timers/group/:groupId/accept)
  static Future<void> acceptInvite(int groupId) async {
    await ApiService.post('/timers/group/$groupId/accept');
  }

  /// 초대 거절 (POST /timers/group/:groupId/decline)
  static Future<void> declineInvite(int groupId) async {
    await ApiService.post('/timers/group/$groupId/decline');
  }
}
