import 'pkpd_recompute_pipeline.dart';

/// Thrown when an in-flight worker request is aborted because the worker was
/// disposed.
class PkpdWorkerCancelledException implements Exception {
  const PkpdWorkerCancelledException();

  @override
  String toString() => 'PkpdWorkerCancelledException';
}

/// Web fallback worker executing [runPkpdRecomputePipeline] synchronously on
/// the browser event loop (avoids unsupported `dart:isolate` imports on Web).
class PkpdRecomputeWorker {
  bool _disposed = false;
  int _dispatchedCount = 0;

  bool get isRunning => false;
  bool get isDisposed => _disposed;
  int get dispatchedCount => _dispatchedCount;

  Future<PkpdRecomputeResponse> compute(PkpdRecomputeRequest request) {
    if (_disposed) {
      return Future<PkpdRecomputeResponse>.error(
        const PkpdWorkerCancelledException(),
      );
    }
    _dispatchedCount += 1;
    return Future<PkpdRecomputeResponse>.value(
      runPkpdRecomputePipeline(request),
    );
  }

  void dispose() {
    _disposed = true;
  }
}
