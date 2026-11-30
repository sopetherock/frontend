import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../services/group_service.dart';

// Figma "친구 - 그룹 생성" (30:545) 기준
const _pink = Color(0xFFFE4B80);
const _lightPink = Color(0xFFFFCCCC);
const _selectedYellow = Color(0xFFFFF5BC);
const _border = Color(0xFFB8B8B8);

/// 그룹 벼락치기 만들기
/// 1) 친구 목록에서 오른쪽 동그라미로 초대할 친구를 고르고
/// 2) 아래에서 올라오는 "마감일 설정" 시트에서 할 일 + 마감 일시를 정해 생성한다.
/// 생성에 성공하면 true 를 반환하며 닫힌다.
class CreateGroupScreen extends StatefulWidget {
  final List<dynamic> friends; // /social/friends 응답 (requester/addressee 관계 목록)
  final int? myId;

  const CreateGroupScreen(this.friends, {this.myId, super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final Set<int> _selected = {};
  bool _submitting = false;

  // 친구 관계(requester/addressee) 중 "내가 아닌 쪽"이 친구
  Map<String, dynamic> _friendOf(dynamic relation) {
    final requester = relation['requester'];
    final addressee = relation['addressee'];
    final friend = requester['id'] == widget.myId ? addressee : requester;
    return Map<String, dynamic>.from(friend);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openDeadlineSheet() async {
    if (_selected.isEmpty || _submitting) return;

    final result = await showModalBottomSheet<_GroupDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.2),
      builder: (_) => const _DeadlineSheet(),
    );
    if (result == null || !mounted) return;
    await _create(result);
  }

  Future<void> _create(_GroupDraft draft) async {
    setState(() => _submitting = true);
    try {
      await GroupService.createGroup(
        todo: draft.todo,
        deadline: draft.deadline,
        invitedUserIds: _selected.toList(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = (data is Map && data['message'] != null)
          ? data['message'].toString()
          : '그룹 생성에 실패했어요.';
      if (mounted) _snack(msg);
    } catch (e) {
      if (mounted) _snack('그룹 생성에 실패했어요: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // --- 헤더: < 친구 목록 ---
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios, size: 20, color: Colors.black),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Expanded(
                    child: Text(
                      '친구 목록',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w400,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48), // 타이틀 중앙 정렬용
                ],
              ),
            ),
            const SizedBox(height: 24),

            // --- 친구 목록 + 선택 동그라미 ---
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(28, 0, 39, 16),
                itemCount: widget.friends.length,
                separatorBuilder: (_, __) => const SizedBox(height: 17),
                itemBuilder: (context, index) {
                  final friend = _friendOf(widget.friends[index]);
                  final id = friend['id'] as int;
                  final checked = _selected.contains(id);

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() {
                      if (checked) {
                        _selected.remove(id);
                      } else {
                        _selected.add(id);
                      }
                    }),
                    child: SizedBox(
                      height: 40,
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: index == 0 ? _pink : _lightPink,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person_outline, size: 20, color: Colors.black),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${friend['nickname']}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w400,
                                color: Colors.black,
                              ),
                            ),
                          ),
                          // 선택 동그라미 (21x22, 선택 시 노란색)
                          Container(
                            width: 21,
                            height: 22,
                            decoration: BoxDecoration(
                              color: checked ? _selectedYellow : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // --- 다음: 마감일 설정 ---
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: SizedBox(
                width: double.infinity,
                height: 49,
                child: ElevatedButton(
                  onPressed: (_selected.isEmpty || _submitting) ? null : _openDeadlineSheet,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _pink,
                    disabledBackgroundColor: _lightPink,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          _selected.isEmpty ? '초대할 친구를 선택해주세요' : '마감일 설정 (${_selected.length}명)',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupDraft {
  final String todo;
  final DateTime deadline;
  const _GroupDraft(this.todo, this.deadline);
}

/// "마감일 설정" 바텀시트: 할 일 이름과 마감 일시를 한 번에 정한다. (Figma 30:542)
class _DeadlineSheet extends StatefulWidget {
  const _DeadlineSheet();

  @override
  State<_DeadlineSheet> createState() => _DeadlineSheetState();
}

class _DeadlineSheetState extends State<_DeadlineSheet> {
  final TextEditingController _todoController = TextEditingController();
  DateTime? _deadline;

  @override
  void dispose() {
    _todoController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 2),
      initialDate: _deadline ?? now,
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deadline ?? now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;

    setState(() {
      _deadline = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String _formatDeadline(DateTime d) {
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.month}월 ${d.day}일 ${d.hour}시 $mm분';
  }

  void _submit() {
    final todo = _todoController.text.trim();
    if (todo.isEmpty) {
      _toast('할 일을 입력해주세요.');
      return;
    }
    final deadline = _deadline;
    if (deadline == null) {
      _toast('마감 일시를 선택해주세요.');
      return;
    }
    if (!deadline.isAfter(DateTime.now())) {
      _toast('마감 일시는 현재 시각 이후여야 해요.');
      return;
    }
    Navigator.pop(context, _GroupDraft(todo, deadline));
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    // 키보드가 올라오면 시트도 같이 올라오도록
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 34 + bottomInset),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(
              child: Text(
                '마감일 설정',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  color: Colors.black,
                ),
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              '같이 벼락치기할 일',
              style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: Color(0xFF666666)),
            ),
            TextField(
              controller: _todoController,
              maxLength: 50,
              decoration: const InputDecoration(
                hintText: '예) 팀플 자료조사',
                counterText: '',
                isDense: true,
                contentPadding: EdgeInsets.only(top: 8, bottom: 4),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFD9D9D9))),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: _pink)),
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              '마감 일시',
              style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: Color(0xFF666666)),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 49,
              child: OutlinedButton(
                onPressed: _pickDeadline,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF666666)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                ),
                child: Text(
                  _deadline == null ? '날짜와 시간 선택' : _formatDeadline(_deadline!),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 49,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _lightPink,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                ),
                child: const Text(
                  '그룹 만들고 초대하기',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
