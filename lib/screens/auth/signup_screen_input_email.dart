import 'dart:async';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:frontend/services/api_service.dart'; // [확인] ApiService 임포트
import 'login_choice_screen.dart';

const Color kPink = Color(0xFFFE4B80);

class SignUpScreen_input_email extends StatefulWidget {
  const SignUpScreen_input_email({super.key});

  @override
  State<SignUpScreen_input_email> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen_input_email> {
  int _step = 1; // 1단계 / 2단계
  Timer? _verifyTimer;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  // 1단계 입력값
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _pwController = TextEditingController();
  final TextEditingController _pwCheckController = TextEditingController();

  // 2단계 입력값
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _nicknameController = TextEditingController();

  // username 중복 확인 상태
  bool _usernameChecked = false;
  bool _usernameAvailable = false;

  // 중복 제출 방지 / 인증 메일 재발송
  bool _submitting = false;
  bool _mailSent = false;
  DateTime? _lastMailAt;
  static const Duration _resendInterval = Duration(seconds: 30);

  @override
  void dispose() {
    _emailController.dispose();
    _pwController.dispose();
    _pwCheckController.dispose();
    _idController.dispose();
    _nicknameController.dispose();
    _verifyTimer?.cancel();
    super.dispose();
  }

  // ----------------------------------------------------
  // 1단계: Firebase 계정 생성 + 인증 메일 발송
  // ----------------------------------------------------
  Future<void> _createFirebaseAccount() async {
    if (_submitting) return; // 더블 탭으로 인한 중복 호출 방지

    final email = _emailController.text.trim();
    final pw = _pwController.text.trim();
    final pwCheck = _pwCheckController.text.trim();

    if (email.isEmpty || pw.isEmpty || pwCheck.isEmpty) {
      _showDialog("오류", "모든 칸을 입력해주세요.");
      return;
    }

    if (pw != pwCheck) {
      _showDialog("오류", "비밀번호가 일치하지 않습니다.");
      return;
    }

    setState(() => _submitting = true);
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: pw,
      );

      await cred.user?.sendEmailVerification();
      _lastMailAt = DateTime.now();
      if (mounted) setState(() => _mailSent = true);

      _showDialog(
        "인증 메일 발송",
        "입력하신 이메일로 인증 메일을 보냈습니다.\n메일을 확인하고 인증을 완료해주세요.",
      );

      _startVerifyPolling();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        // 가입을 중간에 멈춘 계정일 수 있으므로 상태를 보고 이어서 진행
        await _resumeExistingAccount(email, pw);
      } else {
        _showDialog("오류", "회원가입 실패: ${e.message}");
      }
    } catch (e) {
      _showDialog("오류", "회원가입 실패: $e");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ----------------------------------------------------
  // 이미 Firebase 계정이 있는 이메일: 가입 진행 상태에 따라 이어서 처리
  //  - 이메일 미인증        → 인증 메일 재발송 + 인증 대기
  //  - 인증됨 + DB 미등록   → 2단계(아이디·닉네임)
  //  - 인증됨 + DB 등록됨   → 이미 가입됨 안내
  // ----------------------------------------------------
  Future<void> _resumeExistingAccount(String email, String pw) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: pw,
      );
      final user = cred.user;
      if (user == null) {
        _showDialog("오류", "계정 정보를 불러오지 못했습니다.");
        return;
      }
      await user.reload();
      final fresh = _auth.currentUser ?? user;

      if (!fresh.emailVerified) {
        final sent = await _sendVerificationMail(fresh);
        _showDialog(
          "인증 대기 중",
          sent
              ? "이미 가입을 시작한 이메일입니다.\n인증 메일을 다시 보냈으니 메일함을 확인해주세요."
              : "이미 가입을 시작한 이메일입니다.\n방금 보낸 인증 메일을 확인해주세요.",
        );
        _startVerifyPolling();
        return;
      }

      // 인증은 끝났으니 DB 등록 여부 확인 (/auth/me: 미등록이면 401)
      try {
        await ApiService.get("/auth/me");
        _showDialog("이미 가입된 계정", "이미 가입이 완료된 이메일입니다.\n로그인 화면에서 로그인해주세요.");
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) {
          if (mounted) setState(() => _step = 2);
          _showDialog("이어서 가입", "이메일 인증은 완료됐어요.\n아이디와 닉네임을 입력해주세요.");
        } else {
          _showDialog("오류", "계정 상태 확인 실패: ${e.message}");
        }
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        _showDialog(
          "이미 사용 중인 이메일",
          "이미 가입된 이메일이고 비밀번호가 다릅니다.\n비밀번호를 확인하거나 로그인 화면에서 비밀번호 재설정을 해주세요.",
        );
      } else {
        _showDialog("오류", "회원가입 실패: ${e.message}");
      }
    }
  }

  // 인증 메일 발송 (너무 자주 보내지 않도록 간격 제한)
  Future<bool> _sendVerificationMail(User user) async {
    final last = _lastMailAt;
    if (last != null && DateTime.now().difference(last) < _resendInterval) {
      return false;
    }
    await user.sendEmailVerification();
    _lastMailAt = DateTime.now();
    if (mounted) setState(() => _mailSent = true);
    return true;
  }

  // "인증 메일 다시 보내기" 버튼
  Future<void> _resendVerification() async {
    final user = _auth.currentUser;
    if (user == null) {
      _showDialog("오류", "로그인 정보가 없습니다. 이메일과 비밀번호를 입력하고 다음을 눌러주세요.");
      return;
    }
    try {
      final sent = await _sendVerificationMail(user);
      if (sent) {
        _showDialog("인증 메일 재발송", "인증 메일을 다시 보냈습니다.\n스팸함도 확인해주세요.");
      } else {
        _showDialog("잠시만요", "방금 메일을 보냈어요. 30초 뒤에 다시 시도해주세요.");
      }
    } on FirebaseAuthException catch (e) {
      _showDialog("오류", "재발송 실패: ${e.message}");
    }
  }

  // 이메일 인증 완료 여부 폴링
  void _startVerifyPolling() {
    _verifyTimer?.cancel();

    _verifyTimer =
        Timer.periodic(const Duration(seconds: 3), (Timer timer) async {
      final user = _auth.currentUser;
      if (user == null) return;
      await user.reload();

      if (user.emailVerified) {
        timer.cancel();
        setState(() {
          _step = 2;
        });
        _showDialog("이메일 인증 완료", "아이디와 닉네임을 입력해주세요.");
      }
    });
  }

  // ----------------------------------------------------
  // username 중복 확인: /api/auth/check-username/:username
  // ----------------------------------------------------
  Future<void> _checkUsernameDuplicate() async {
    final username = _idController.text.trim();

    if (username.length < 4) {
      _showDialog("오류", "아이디는 최소 4자 이상이어야 합니다.");
      return;
    }

    try {
      // [수정] ApiService.dio.get -> ApiService.get (토큰 자동 처리)
      // 응답(res)은 이미 jsonDecode가 된 Map<String, dynamic>입니다. (response.data)
      final res = await ApiService.get("/auth/check-username/$username");
      
      // [수정] Dio Response 객체가 아니라 바로 Map 데이터입니다.
      final available = res.data["available"] == true;

      setState(() {
        _usernameChecked = true;
        _usernameAvailable = available;
      });

      if (available) {
        _showDialog("사용 가능", "사용할 수 있는 아이디입니다.");
      } else {
        _showDialog("사용 불가", "이미 사용 중인 아이디입니다.");
      }
    } catch (e) {
      _showDialog("오류", "중복 확인 실패: $e");
    }
  }

  // ----------------------------------------------------
  // 2단계: 백엔드 DB 등록 (/auth/register-db)
  // ----------------------------------------------------
  Future<void> _registerToBackend() async {
    final user = _auth.currentUser;

    if (user == null) {
      _showDialog("오류", "로그인 정보가 없습니다. 다시 시도해주세요.");
      return;
    }

    if (!user.emailVerified) {
      _showDialog("오류", "이메일 인증이 완료되지 않았습니다.");
      return;
    }

    final username = _idController.text.trim();
    final nickname = _nicknameController.text.trim();

    if (username.isEmpty || nickname.isEmpty) {
      _showDialog("오류", "아이디와 닉네임을 모두 입력해주세요.");
      return;
    }

    if (!_usernameChecked || !_usernameAvailable) {
      _showDialog("오류", "아이디 중복확인을 먼저 진행해주세요.");
      return;
    }

    final body = {
      "firebaseUid": user.uid,
      "email": user.email,
      "username": username,
      "nickname": nickname,
    };

    try {
      // [수정] ApiService.dio.post -> ApiService.post
      await ApiService.post("/auth/register-db", data: body);

      _showDialog("가입 완료", "회원가입이 완료되었습니다.");

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginChoiceScreen()),
      );
    } catch (e) {
      _showDialog("오류", "DB 등록 실패: $e");
    }
  }

  void _showDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            child: const Text("확인"),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // UI (변경 없음)
  // ----------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                iconSize: 20,
                color: Colors.black,
                onPressed: () {
                  if (_step == 1) {
                    Navigator.pop(context);
                  } else {
                    setState(() {
                      _step = 1;
                    });
                  }
                },
              ),
              const SizedBox(height: 60),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'zeus on',
                      style: TextStyle(
                        fontFamily: 'Modulus',
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.04,
                        height: 37 / 36,
                        color: kPink,
                      ),
                    ),
                    Text(
                      '회원가입',
                      style: TextStyle(
                        fontFamily: 'Modulus',
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.04,
                        height: 37 / 36,
                        color: Colors.black,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 100),
              if (_step == 1) _buildStep1() else _buildStep2(),
              const SizedBox(height: 80),
              SizedBox(
                width: double.infinity,
                height: 49,
                child: ElevatedButton(
                  onPressed: _submitting
                      ? null
                      : () {
                          if (_step == 1) {
                            _createFirebaseAccount();
                          } else {
                            _registerToBackend();
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPink,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    _step == 1 ? '다음' : '회원가입',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// 1단계 UI
  Widget _buildStep1() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '이메일 입력',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: Color(0xFF666666),
          ),
        ),
        _underlineTextField(_emailController),
        const SizedBox(height: 30),
        const Text(
          '비밀번호 입력',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: Color(0xFF666666),
          ),
        ),
        _underlineTextField(_pwController, obscure: true),
        const SizedBox(height: 30),
        const Text(
          '비밀번호 확인',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: Color(0xFF666666),
          ),
        ),
        _underlineTextField(_pwCheckController, obscure: true),
        if (_mailSent) ...[
          const SizedBox(height: 16),
          const Text(
            '인증 메일을 보냈어요. 메일함에서 인증을 완료하면 다음 단계로 넘어갑니다.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: Color(0xFF666666),
            ),
          ),
          TextButton(
            onPressed: _resendVerification,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text(
              '인증 메일 다시 보내기',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: kPink,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// 2단계 UI
  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '아이디 입력',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w400,
                color: Color(0xFF666666),
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: _checkUsernameDuplicate,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                '중복확인',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF666666),
                ),
              ),
            ),
          ],
        ),
        _underlineTextField(_idController),
        const SizedBox(height: 32),
        const Text(
          '닉네임 입력',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: Color(0xFF666666),
          ),
        ),
        _underlineTextField(_nicknameController),
      ],
    );
  }

  Widget _underlineTextField(TextEditingController c, {bool obscure = false}) {
    return TextField(
      controller: c,
      obscureText: obscure,
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.only(top: 8, bottom: 4),
        border: UnderlineInputBorder(
          borderSide: BorderSide(color: Color(0xFFD9D9D9)),
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: Color(0xFFD9D9D9)),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: kPink),
        ),
      ),
    );
  }
}
