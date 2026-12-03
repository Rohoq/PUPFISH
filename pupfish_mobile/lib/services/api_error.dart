import 'dart:convert';
import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  factory ApiException.fromResponse(Response<dynamic> response) {
    final status = response.statusCode ?? 0;
    Map<String, dynamic>? data;
    try {
      final decoded = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {}
    final code = data?['code'] is String ? data!['code'] as String : null;
    String message;
    if (code == 'already_in_library') {
      message = 'Ta gra jest już w Twojej bibliotece.';
    } else if (status == 401) {
      message = 'Sesja wygasła. Zaloguj się ponownie.';
    } else if (status == 403) {
      message = 'Nie masz uprawnień do tej operacji.';
    } else if (status == 404) {
      message = 'Nie znaleziono żądanych danych. Odśwież widok.';
    } else if (status == 429) {
      final seconds = int.tryParse(response.headers.value('retry-after') ?? '');
      message = seconds == null
          ? 'Zbyt wiele prób. Spróbuj ponownie później.'
          : 'Zbyt wiele prób. Spróbuj ponownie za $seconds s.';
    } else if (status >= 500) {
      message = 'Serwer jest chwilowo niedostępny. Spróbuj ponownie później.';
    } else {
      final errors = data?.entries
          .where((entry) => entry.key != 'code')
          .expand(
            (entry) =>
                entry.value is List ? entry.value as List : [entry.value],
          )
          .whereType<String>()
          .toList();
      message = errors != null && errors.isNotEmpty
          ? errors.join(' ')
          : 'Nie udało się wykonać operacji. Spróbuj ponownie.';
    }
    return ApiException(message, statusCode: status, code: code);
  }

  factory ApiException.fromDio(DioException error) {
    if (error.error is FormatException) {
      return const ApiException(
        'Serwer zwrócił nieprawidłowe dane. Spróbuj ponownie później.',
        code: 'invalid_response',
      );
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const ApiException(
        'Przekroczono czas oczekiwania. Spróbuj ponownie.',
        code: 'timeout',
      );
    }
    if (error.type == DioExceptionType.cancel) {
      return const ApiException(
        'Żądanie zostało anulowane.',
        code: 'cancelled',
      );
    }
    if (error.response != null) {
      return ApiException.fromResponse(error.response!);
    }
    return const ApiException(
      'Brak połączenia z serwerem. Sprawdź internet i spróbuj ponownie.',
      code: 'network',
    );
  }

  @override
  String toString() => message;
}

String apiErrorMessage(Object error) {
  if (error is ApiException) return error.message;
  if (error is DioException) return ApiException.fromDio(error).message;
  if (error is FormatException) {
    return 'Serwer zwrócił nieprawidłowe dane. Spróbuj ponownie później.';
  }
  return 'Nie udało się wykonać operacji. Spróbuj ponownie.';
}
