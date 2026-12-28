enum SourceFailure { unreachable, refused, badCredentials, invalidContent }

/// A source error that is safe to show: it never carries a URL, because
/// source URLs may contain credentials.
class SourceException implements Exception {
  const SourceException(this.failure, {this.statusCode});

  final SourceFailure failure;
  final int? statusCode;

  @override
  String toString() =>
      'SourceException(${failure.name}${statusCode == null ? '' : ', $statusCode'})';
}
