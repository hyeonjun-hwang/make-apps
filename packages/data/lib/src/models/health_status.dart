/// 백엔드 `GET /health` 응답.
class HealthStatus {
  const HealthStatus({required this.status, required this.environment});

  factory HealthStatus.fromJson(Map<String, dynamic> json) => HealthStatus(
    status: json['status'] as String,
    environment: json['env'] as String? ?? 'unknown',
  );

  final String status;
  final String environment;

  bool get isOk => status == 'ok';
}
