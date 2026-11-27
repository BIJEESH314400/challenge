import 'apiService.dart';
import 'results.dart';

/// Checks the business status code inside the response body and parses
/// the model. Same rule as the reference project:
///   StatusCode == successCode (0)  -> Success<T>(fromJson(...))
///   anything else                  -> Failure(EXMessage)
class APIServiceHandlerImpl implements APIServiceHandler {
  @override
  APIResult<T> getSuccessErrorHandler<T>(
    APIResult<ApiResponse> result, {
    required T Function(Map<String, dynamic>) fromJson,
    String modelKey = '',
    int successCode = 0,
  }) {
    switch (result) {
      // Network / HTTP level failure: pass it on.
      case Failure(:final errorMessage, :final errorCode):
        return Failure<T>(errorMessage: errorMessage, errorCode: errorCode);

      case Success(model: final data):
        final int statusCode =
            int.tryParse(data['StatusCode']?.toString() ?? '') ?? -1;

        // Business level failure (e.g. wrong password).
        if (statusCode != successCode) {
          return Failure<T>(
            errorMessage: data['EXMessage']?.toString() ?? 'Request failed',
            errorCode: '$statusCode',
          );
        }

        try {
          final Map<String, dynamic> modelData = modelKey.isEmpty
              ? data
              : (data[modelKey] as Map<String, dynamic>? ?? {});
          return Success<T>(fromJson(modelData));
        } catch (_) {
          return Failure<T>(
            errorMessage: 'Unexpected response from server',
            errorCode: '-2',
          );
        }
    }
  }
}
