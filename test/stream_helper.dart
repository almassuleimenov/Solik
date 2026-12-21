import 'dart:async';

/// Последовательное чтение потока с условием.
class StreamIteratorHelper<T> {
  StreamIteratorHelper(Stream<T> stream) : _iterator = StreamIterator(stream);

  final StreamIterator<T> _iterator;

  Future<T> next() async {
    if (!await _iterator.moveNext()) throw StateError('Поток закрыт');
    return _iterator.current;
  }

  Future<T> until(bool Function(T value) test) async {
    while (true) {
      final value = await next();
      if (test(value)) return value;
    }
  }

  Future<void> cancel() => _iterator.cancel();
}
