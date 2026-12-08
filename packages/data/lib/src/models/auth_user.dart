/// 로그인한 사용자. `id`는 Neon Auth의 사용자 ID(= JWT의 `sub`)이며
/// 백엔드 DB의 모든 `user_id` 컬럼이 이 값을 가리킨다.
class AuthUser {
  const AuthUser({required this.id, required this.email});

  factory AuthUser.fromJson(Map<String, dynamic> json) =>
      AuthUser(id: json['id'] as String, email: json['email'] as String);

  final String id;
  final String email;

  Map<String, dynamic> toJson() => {'id': id, 'email': email};

  @override
  bool operator ==(Object other) =>
      other is AuthUser && other.id == id && other.email == email;

  @override
  int get hashCode => Object.hash(id, email);
}
