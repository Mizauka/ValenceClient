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

  bool get isRunning => false;
  bool get isDisposed => _disposed;

  Future<PkpdRecomputeResponse> compute(PkpdRecomputeRequest request) {
    if (_disposed) {
      return Future<PkpdRecomputeResponse>.error(
        const PkpdWorkerCancelledException(),
      );
    }
    return Future<PkpdRecomputeResponse>.value(
      runPkpdRecomputePipeline(request),
    );
  }

  void dispose() {
    _disposed = true;
  }
}
