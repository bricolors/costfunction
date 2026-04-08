// lib/service/payment_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../model/payment_session.dart';

class PaymentService {
  // TODO: 실제 백엔드 API 서버 주소로 변경 필요
  static const String _baseUrl = 'https://api.example.com'; 

  /// 결제 세션 생성 (POST /payment-sessions)
  Future<PaymentSession> createPaymentSession({String deviceId = 'tablet_01'}) async {
    final url = Uri.parse('$_baseUrl/payment-sessions');
    
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'client_device_id': deviceId}),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        return PaymentSession.fromJson(json.decode(response.body));
      } else {
        throw Exception('세션 생성 실패: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('네트워크 오류: $e');
    }
  }

  /// 세션 상태 조회 (GET /payment-sessions/{id})
  Future<PaymentSession> getSessionStatus(String sessionId) async {
    final url = Uri.parse('$_baseUrl/payment-sessions/$sessionId');

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        return PaymentSession.fromJson(json.decode(response.body));
      } else {
        throw Exception('상태 조회 실패: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('네트워크 오류: $e');
    }
  }
}
