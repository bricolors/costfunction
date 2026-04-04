// lib/model/payment_session.dart

enum PaymentStatus { waiting, paid, expired, error }

class PaymentSession {
  final String sessionId;
  final PaymentStatus status;
  final String? qrValue;
  final int expiresInSec;
  final DateTime startedAt;
  final DateTime? paidAt;

  PaymentSession({
    required this.sessionId,
    required this.status,
    this.qrValue,
    required this.expiresInSec,
    required this.startedAt,
    this.paidAt,
  });

  factory PaymentSession.fromJson(Map<String, dynamic> json) {
    return PaymentSession(
      sessionId: json['session_id'] as String,
      status: _parseStatus(json['status'] as String),
      qrValue: json['qr_value'] as String?,
      expiresInSec: json['expires_in_sec'] as int? ?? 180,
      startedAt: DateTime.parse(json['started_at'] as String),
      paidAt: json['paid_at'] != null ? DateTime.parse(json['paid_at'] as String) : null,
    );
  }

  static PaymentStatus _parseStatus(String status) {
    switch (status.toUpperCase()) {
      case 'WAITING':
        return PaymentStatus.waiting;
      case 'PAID':
        return PaymentStatus.paid;
      case 'EXPIRED':
        return PaymentStatus.expired;
      case 'ERROR':
      default:
        return PaymentStatus.error;
    }
  }
}
