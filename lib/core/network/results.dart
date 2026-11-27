/// Result of an API / repository call: either [Success] with a model
/// or [Failure] with a message. `sealed` = only these two subclasses exist,
/// so a `switch` over APIResult must handle both (checked by the compiler).
sealed class APIResult<T> {
  const APIResult();
}

class Success<T> extends APIResult<T> {
  final T model;
  final int statusCode;
  const Success(this.model, {this.statusCode = 200});
}

class Failure<T> extends APIResult<T> {
  final String errorMessage;
  final String errorCode;
  const Failure({required this.errorMessage, this.errorCode = ''});
}
