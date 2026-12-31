import 'dart:async';
import 'dart:isolate';

import 'pkpd_recompute_pipeline.dart';

/// Thrown when an in-flight worker request is aborted because the worker was
/// disposed.
class PkpdWorkerCancelledException implements Exception {
  const PkpdWorkerCancelledException();

  @override
  String toString() => 'PkpdWorkerCancelledException';
}

class _WorkerErrorPayload {
  const _WorkerErrorPayload({
    required this.generation,
    required this.message,
  });

  final int generation;
  final String message;
}

void _pkpdWorkerEntrypoint(SendPort mainSendPort) {
  final receivePort = ReceivePort();
  mainSendPort.send(receivePort.sendPort);
  receivePort.listen((message) {
    if (message == null) {
      receivePort.close();
      return;
    }
    if (message is PkpdRecomputeRequest) {
      try {
        final response = runPkpdRecomputePipeline(message);
        mainSendPort.send(response);
      } on Object catch (e) {
        mainSendPort.send(
          _WorkerErrorPayload(
            generation: message.generation,
            message: e.toString(),
          ),
        );
      }
    }
  });
}

/// Persistent native background [Isolate] executing [runPkpdRecomputePipeline]
/// off the Flutter UI thread.
///
/// Lazily spawns one long-lived worker isolate on first [compute] call, routes
/// tagged responses back by monotonic `generation`, recovers automatically if
/// the isolate exits unexpectedly, and terminates cleanly on [dispose].
class PkpdRecomputeWorker {
  Isolate? _isolate;
  ReceivePort? _receivePort;
  ReceivePort? _exitPort;
  ReceivePort? _errorPort;
  SendPort? _workerSendPort;
  Future<SendPort>? _starting;
  bool _disposed = false;
  final Map<int, Completer<PkpdRecomputeResponse>> _pending = {};

  bool get isRunning => _isolate != null && !_disposed;
  bool get isDisposed => _disposed;

  Future<SendPort> _ensureStarted() {
    if (_disposed) {
      return Future<SendPort>.error(const PkpdWorkerCancelledException());
    }
    final existing = _workerSendPort;
    if (existing != null) {
      return Future<SendPort>.value(existing);
    }
    final inFlight = _starting;
    if (inFlight != null) {
      return inFlight;
    }

    final readyCompleter = Completer<SendPort>();
    final startFuture = readyCompleter.future;
    _starting = startFuture;

    final receivePort = ReceivePort();
    final exitPort = ReceivePort();
    final errorPort = ReceivePort();
    _receivePort = receivePort;
    _exitPort = exitPort;
    _errorPort = errorPort;

    receivePort.listen((message) {
      if (message is SendPort) {
        _workerSendPort = message;
        if (!readyCompleter.isCompleted) {
          readyCompleter.complete(message);
        }
        return;
      }
      if (message is PkpdRecomputeResponse) {
        final completer = _pending.remove(message.generation);
        if (completer != null && !completer.isCompleted) {
          completer.complete(message);
        }
        return;
      }
      if (message is _WorkerErrorPayload) {
        final completer = _pending.remove(message.generation);
        if (completer != null && !completer.isCompleted) {
          completer.completeError(StateError(message.message));
        }
      }
    });

    errorPort.listen((rawErr) {
      final err = StateError('PK/PD worker isolate error: $rawErr');
      if (!readyCompleter.isCompleted) {
        readyCompleter.completeError(err);
      }
      _resetAfterCrash(err);
    });

    exitPort.listen((_) {
      if (_disposed) return;
      final err = StateError('PK/PD worker isolate exited unexpectedly');
      if (!readyCompleter.isCompleted) {
        readyCompleter.completeError(err);
      }
      _resetAfterCrash(err);
    });

    Isolate.spawn<SendPort>(
      _pkpdWorkerEntrypoint,
      receivePort.sendPort,
      debugName: 'ValencePkpdWorker',
      onError: errorPort.sendPort,
      onExit: exitPort.sendPort,
    ).then(
      (isolate) {
        if (_disposed) {
          isolate.kill(priority: Isolate.immediate);
          return;
        }
        _isolate = isolate;
      },
      onError: (Object error, StackTrace st) {
        if (!readyCompleter.isCompleted) {
          readyCompleter.completeError(error, st);
        }
        _resetAfterCrash(error);
      },
    );

    return startFuture;
  }

  void _resetAfterCrash(Object error) {
    _isolate = null;
    _workerSendPort = null;
    _starting = null;
    _receivePort?.close();
    _receivePort = null;
    _exitPort?.close();
    _exitPort = null;
    _errorPort?.close();
    _errorPort = null;

    if (_pending.isNotEmpty) {
      final snapshot = List<Completer<PkpdRecomputeResponse>>.of(
        _pending.values,
      );
      _pending.clear();
      for (final c in snapshot) {
        if (!c.isCompleted) {
          c.completeError(error);
        }
      }
    }
  }

  Future<PkpdRecomputeResponse> compute(PkpdRecomputeRequest request) async {
    if (_disposed) {
      throw const PkpdWorkerCancelledException();
    }
    final sendPort = await _ensureStarted();
    if (_disposed) {
      throw const PkpdWorkerCancelledException();
    }
    final completer = Completer<PkpdRecomputeResponse>();
    _pending[request.generation] = completer;
    sendPort.send(request);
    return completer.future;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _workerSendPort?.send(null);
    } on Object catch (_) {}
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _workerSendPort = null;
    _starting = null;
    _receivePort?.close();
    _receivePort = null;
    _exitPort?.close();
    _exitPort = null;
    _errorPort?.close();
    _errorPort = null;

    if (_pending.isNotEmpty) {
      final snapshot = List<Completer<PkpdRecomputeResponse>>.of(
        _pending.values,
      );
      _pending.clear();
      for (final c in snapshot) {
        if (!c.isCompleted) {
          c.completeError(const PkpdWorkerCancelledException());
        }
      }
    }
  }
}
