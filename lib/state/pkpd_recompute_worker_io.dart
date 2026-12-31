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
/// Lazily spawns one long-lived worker isolate on first [compute] call, uses
/// single-in-flight + 1-slot latest-waiting conflation so burst updates never
/// pile up stale work inside the isolate mailbox, recovers automatically if
/// the isolate exits unexpectedly, and terminates cleanly on [dispose].
class PkpdRecomputeWorker {
  Isolate? _isolate;
  ReceivePort? _receivePort;
  ReceivePort? _exitPort;
  ReceivePort? _errorPort;
  SendPort? _workerSendPort;
  Future<SendPort>? _starting;
  bool _pumpWaitingForStart = false;
  bool _disposed = false;

  int? _inFlightGeneration;
  Completer<PkpdRecomputeResponse>? _inFlightCompleter;
  PkpdRecomputeRequest? _queuedRequest;
  Completer<PkpdRecomputeResponse>? _queuedCompleter;
  int _dispatchedCount = 0;

  bool get isRunning => _isolate != null && !_disposed;
  bool get isDisposed => _disposed;
  int get dispatchedCount => _dispatchedCount;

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
        if (message.generation == _inFlightGeneration) {
          final completer = _inFlightCompleter;
          _inFlightGeneration = null;
          _inFlightCompleter = null;
          if (completer != null && !completer.isCompleted) {
            completer.complete(message);
          }
          _pumpQueue();
        }
        return;
      }
      if (message is _WorkerErrorPayload) {
        if (message.generation == _inFlightGeneration) {
          final completer = _inFlightCompleter;
          _inFlightGeneration = null;
          _inFlightCompleter = null;
          if (completer != null && !completer.isCompleted) {
            completer.completeError(StateError(message.message));
          }
          _pumpQueue();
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

  void _pumpQueue() {
    if (_disposed || _inFlightGeneration != null || _queuedRequest == null) {
      return;
    }
    final sendPort = _workerSendPort;
    if (sendPort == null) {
      if (_pumpWaitingForStart) return;
      _pumpWaitingForStart = true;
      _ensureStarted().then(
        (_) {
          _pumpWaitingForStart = false;
          _pumpQueue();
        },
        onError: (Object error, StackTrace st) {
          _pumpWaitingForStart = false;
          _failQueued(error, st);
        },
      );
      return;
    }

    final req = _queuedRequest!;
    final completer = _queuedCompleter!;
    _queuedRequest = null;
    _queuedCompleter = null;
    _inFlightGeneration = req.generation;
    _inFlightCompleter = completer;
    _dispatchedCount += 1;
    sendPort.send(req);
  }

  void _failQueued(Object error, [StackTrace? st]) {
    final queued = _queuedCompleter;
    _queuedRequest = null;
    _queuedCompleter = null;
    if (queued != null && !queued.isCompleted) {
      queued.completeError(error, st);
    }
  }

  void _resetAfterCrash(Object error) {
    _isolate = null;
    _workerSendPort = null;
    _starting = null;
    _pumpWaitingForStart = false;
    _receivePort?.close();
    _receivePort = null;
    _exitPort?.close();
    _exitPort = null;
    _errorPort?.close();
    _errorPort = null;

    final inFlight = _inFlightCompleter;
    _inFlightGeneration = null;
    _inFlightCompleter = null;
    if (inFlight != null && !inFlight.isCompleted) {
      inFlight.completeError(error);
    }
    _failQueued(error);
  }

  Future<PkpdRecomputeResponse> compute(PkpdRecomputeRequest request) {
    if (_disposed) {
      return Future<PkpdRecomputeResponse>.error(
        const PkpdWorkerCancelledException(),
      );
    }
    final completer = Completer<PkpdRecomputeResponse>();
    final superseded = _queuedCompleter;
    _queuedRequest = request;
    _queuedCompleter = completer;
    if (superseded != null && !superseded.isCompleted) {
      superseded.completeError(const PkpdWorkerCancelledException());
    }
    _pumpQueue();
    return completer.future;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pumpWaitingForStart = false;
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

    final inFlight = _inFlightCompleter;
    _inFlightGeneration = null;
    _inFlightCompleter = null;
    if (inFlight != null && !inFlight.isCompleted) {
      inFlight.completeError(const PkpdWorkerCancelledException());
    }
    _failQueued(const PkpdWorkerCancelledException());
  }
}
