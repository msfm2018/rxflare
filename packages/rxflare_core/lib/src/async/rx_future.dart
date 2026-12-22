import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/rx_state.dart';

/// =======================================================
/// RxFuture
/// =======================================================
///
/// Support:
///
///  Automatic dependency linkage
///  CancelToken
///  debounce
///  throttle
///  retry
///  polling
///  cache
///  stale-while-revalidate
///  background refresh
///  force refresh
///  soft error
///  request dedupe
///  keep previous data
///  concurrent control
///  global error handler
///
///
/// =======================================================

class RxFuture<T> extends RxState<AsyncSnapshot<T>> {
  // =======================================================
  // constructor
  // =======================================================

  RxFuture(
    this._loader, {
    this.debounce,
    this.throttle,
    this.maxRetries = 0,
    this.retryDelay = const Duration(seconds: 1),
    this.pollInterval,
    this.enableCache = false,
    this.cacheMaxAge = const Duration(minutes: 5),
    this.staleTime = Duration.zero,
    this.maxConcurrentRequests = 1,
    this.dependencies = const [],
    this.keepPreviousData = true,
    this.skipInitialRequest = false,
  }) : super(const AsyncSnapshot.nothing()) {
    if (maxConcurrentRequests <= 0) {
      throw ArgumentError.value(
        maxConcurrentRequests,
        'maxConcurrentRequests',
        'must be greater than zero',
      );
    }
    if (pollInterval != null && pollInterval!.compareTo(Duration.zero) <= 0) {
      throw ArgumentError.value(
        pollInterval,
        'pollInterval',
        'must be greater than zero',
      );
    }
    _init();
  }

  factory RxFuture.search(
    Future<T> Function(CancelToken? token) loader, {
    List<RxState> dependencies = const [],
  }) {
    return RxFuture(
      loader,
      debounce: const Duration(milliseconds: 400),
      keepPreviousData: true,
      dependencies: dependencies,
    );
  }

  factory RxFuture.poll(
    Future<T> Function(CancelToken? token) loader, {
    Duration interval = const Duration(seconds: 5),
  }) {
    return RxFuture(
      loader,
      pollInterval: interval,
      enableCache: false,
      keepPreviousData: true,
    );
  }

  // =======================================================
  // loader
  // =======================================================

  final Future<T> Function(CancelToken? token) _loader;

  // =======================================================
  // configs
  // =======================================================

  final Duration? debounce;
  final Duration? throttle;

  final int maxRetries;
  final Duration retryDelay;

  final Duration? pollInterval;

  final bool enableCache;
  final Duration cacheMaxAge;

  ///How long is the data considered as fresh?
  final Duration staleTime;

  final int maxConcurrentRequests;

  final bool keepPreviousData;

  final bool skipInitialRequest;

  // =======================================================
  // dependencies
  // =======================================================

  final List<RxState> dependencies;

  final List<VoidCallback> _depDisposers = [];

  // =======================================================
  // request state
  // =======================================================

  int _requestId = 0;

  int _runningRequests = 0;

  // Coalesce refreshes that arrive while the concurrency limit is reached.
  bool _requestPending = false;

  bool _forceRefresh = false;

  CancelToken? _cancelToken;

  // =======================================================
  // ui state
  // =======================================================

  bool _isRefreshing = false;

  bool _isRetrying = false;

  bool _isPolling = false;

  Object? _lastSoftError;

  // =======================================================
  // cache
  // =======================================================

  T? _cache;

  bool _hasCache = false;

  DateTime? _cacheTime;

  // =======================================================
  // timers
  // =======================================================

  Timer? _debounceTimer;

  Timer? _throttleTimer;

  Timer? _pollTimer;

  // =======================================================
  // global error
  // =======================================================

  static void Function(Object error, StackTrace stack)? globalOnError;

  // =======================================================
  // init
  // =======================================================

  void _init() {
    _listenDependencies();

    if (pollInterval != null) {
      _startPolling();
    }

    if (!skipInitialRequest) {
      _execute();
    }
  }

  void _listenDependencies() {
    for (final dep in dependencies) {
      // bind() registers without an immediate initial emission. This keeps
      // dependency wiring from bypassing skipInitialRequest or duplicating the
      // constructor's own initial request.
      final disposer = dep.bind((_) {
        refresh(force: true);
      });

      _depDisposers.add(disposer);
    }
  }

  // =======================================================
  // execute
  // =======================================================

  void _execute({bool polling = false, bool retrying = false}) {
    if (isDisposed) return;

    _isPolling = polling;

    _isRetrying = retrying;

    _debounceTimer?.cancel();

    if (debounce != null) {
      _debounceTimer = Timer(debounce!, _startRequest);
    } else {
      _startRequest();
    }
  }

  // =======================================================
  // request
  // =======================================================

  Future<void> _startRequest({bool fromQueue = false}) async {
    if (isDisposed) return;

    // A queued request already passed the throttle check when it was
    // requested; do not discard it merely because its slot became free later.
    if (!fromQueue && throttle != null && _throttleTimer != null) {
      // The throttled request is intentionally dropped; do not leave public
      // activity flags set as though a request were still pending.
      _isRefreshing = false;
      _isRetrying = false;
      _isPolling = false;
      return;
    }

    if (!fromQueue && throttle != null) {
      _throttleTimer = Timer(throttle!, () => _throttleTimer = null);
    }

    // Do not silently drop a refresh when all request slots are occupied.
    // Cancel the latest request and start the newest pending refresh as soon
    // as a slot is released. The loader may ignore cancellation, so its slot
    // remains occupied until its Future actually completes.
    if (_runningRequests >= maxConcurrentRequests) {
      _requestPending = true;
      _cancelCurrentRequest();
      return;
    }

    // Cache restoration does not allocate a request slot.
    if (!_forceRefresh && _cacheValid()) {
      _restoreCache();
      return;
    }

    // The cache decision has consumed the force-refresh flag.
    _forceRefresh = false;

    // Cancel the previous request, if any, before allocating this slot.
    _cancelCurrentRequest();

    _runningRequests++;

    final currentRequestId = ++_requestId;
    final token = CancelToken();
    _cancelToken = token;

    try {
      T result;

      try {
        // Loading notifications can invoke user listeners synchronously.
        // Keep this inside the request lifecycle so a throwing listener
        // cannot leak the concurrency slot.
        _setLoadingState();
        result = await _runWithRetry(token);
      } catch (error, stack) {
        if (_isRequestValid(currentRequestId, token)) {
          _onError(error, stack);
        }
        return;
      }

      if (!_isRequestValid(currentRequestId, token)) {
        return;
      }

      // Publish outside the loader error handler. RxState notifies listeners
      // synchronously, so a subscriber exception here must not be mistaken
      // for a loader failure or overwrite a successful result with a soft error.
      try {
        _onSuccess(result);
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'rxflare_core',
            context: ErrorDescription(
              'while notifying RxFuture success listeners',
            ),
          ),
        );
      }
    } finally {
      // Every allocated slot is released on success, loader failure,
      // cancellation, disposal, and synchronous listener failure.
      _runningRequests--;

      if (_cancelToken == token) {
        _cancelToken = null;
      }

      // A newer refresh may have been coalesced while this request occupied
      // the last slot. Start it now rather than losing that refresh.
      if (_requestPending &&
          !isDisposed &&
          _runningRequests < maxConcurrentRequests) {
        _requestPending = false;
        _startRequest(fromQueue: true);
      }
    }
  }

  // =======================================================
  // retry
  // =======================================================

  Future<T> _runWithRetry(CancelToken token) async {
    int attempt = 0;

    while (true) {
      try {
        return await _loader(token);
      } catch (e) {
        if (token.isCanceled) {
          rethrow;
        }

        attempt++;

        if (attempt > maxRetries) {
          rethrow;
        }

        await Future.delayed(retryDelay * attempt);

        // Cancellation cannot interrupt Future.delayed, so check again before
        // starting another loader attempt. Otherwise a canceled request may
        // issue additional network work after its retry backoff expires.
        if (token.isCanceled || isDisposed) {
          rethrow;
        }
      }
    }
  }

  // =======================================================
  // state
  // =======================================================

  void _setLoadingState() {
    if (keepPreviousData && hasData) {
      value = AsyncSnapshot.withData(ConnectionState.waiting, data as T);
    } else {
      value = const AsyncSnapshot.waiting();
    }
  }

  void _onSuccess(T result) {
    _lastSoftError = null;

    _isRefreshing = false;

    _isRetrying = false;

    _isPolling = false;

    if (enableCache) {
      _cache = result;
      _hasCache = true;
      _cacheTime = DateTime.now();
    }

    value = AsyncSnapshot.withData(ConnectionState.done, result);
  }

  void _onError(Object error, StackTrace stack) {
    _lastSoftError = error;

    _isRefreshing = false;

    _isRetrying = false;

    _isPolling = false;

    try {
      globalOnError?.call(error, stack);
    } catch (handlerError, handlerStack) {
      // A user-provided error handler must not prevent the failed request
      // from publishing its terminal snapshot.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: handlerError,
          stack: handlerStack,
          library: 'rxflare_core',
          context: ErrorDescription('while reporting an RxFuture error'),
        ),
      );
    }

    // soft error
    try {
      if (hasData) {
        value = AsyncSnapshot.withData(ConnectionState.done, data as T);
      } else {
        value = AsyncSnapshot.withError(ConnectionState.done, error, stack);
      }
    } catch (listenerError, listenerStack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: listenerError,
          stack: listenerStack,
          library: 'rxflare_core',
          context: ErrorDescription('while notifying RxFuture error listeners'),
        ),
      );
    }
  }

  // =======================================================
  // cache
  // =======================================================

  bool _cacheValid() {
    if (!enableCache) return false;

    if (!_hasCache) return false;

    if (_cacheTime == null) return false;

    return DateTime.now().difference(_cacheTime!) < cacheMaxAge;
  }

  void _restoreCache() {
    _isRefreshing = false;

    _isRetrying = false;

    _isPolling = false;

    Object? listenerError;
    StackTrace? listenerStack;
    try {
      value = AsyncSnapshot.withData(ConnectionState.done, _cache as T);
    } catch (error, stack) {
      listenerError = error;
      listenerStack = stack;
    }

    // stale-while-revalidate
    // Force the revalidation to bypass this still-valid cache entry; otherwise
    // refresh() would restore the same stale cache and recursively refresh it.
    // Run this even when a cache listener throws, so notification failures
    // cannot silently suppress the required network revalidation.
    if (_isCacheStale()) {
      refresh(force: true);
    }

    if (listenerError != null) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: listenerError,
          stack: listenerStack,
          library: 'rxflare_core',
          context: ErrorDescription('while notifying RxFuture cache listeners'),
        ),
      );
    }
  }

  bool _isCacheStale() {
    if (_cacheTime == null) return true;

    // A zero staleTime means the cache is immediately stale. Using a
    // strict comparison makes this dependent on clock tick resolution: when
    // both timestamps fall in the same tick, stale-while-revalidate is skipped.
    return DateTime.now().difference(_cacheTime!) >= staleTime;
  }

  void clearCache() {
    _cache = null;
    _hasCache = false;
    _cacheTime = null;
  }

  // =======================================================
  // polling
  // =======================================================

  void _startPolling() {
    _pollTimer?.cancel();

    _pollTimer = Timer.periodic(pollInterval!, (_) {
      if (isRequesting) return;

      _forceRefresh = true;
      _isRefreshing = true;
      _execute(polling: true);
    });
  }

  // =======================================================
  // public api
  // =======================================================

  @override
  void refresh({bool force = false}) {
    if (isRequesting && !force) {
      return;
    }

    _forceRefresh = force;

    _isRefreshing = true;

    _execute();
  }

  void retry() {
    if (isRequesting) return;

    _isRetrying = true;

    _execute(retrying: true);
  }

  void cancel() {
    _requestPending = false;
    _forceRefresh = false;
    _isRefreshing = false;
    _isRetrying = false;
    _isPolling = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _throttleTimer?.cancel();
    _throttleTimer = null;
    _cancelCurrentRequest();
  }

  void reset() {
    cancel();

    clearCache();

    _lastSoftError = null;

    _isRefreshing = false;

    _isRetrying = false;

    _isPolling = false;

    value = const AsyncSnapshot.nothing();
  }

  // =======================================================
  // internal
  // =======================================================

  void _cancelCurrentRequest() {
    final token = _cancelToken;
    _cancelToken = null;

    try {
      token?.cancel();
    } catch (error, stack) {
      // Cancellation hooks are user code. A throwing hook must not interrupt
      // request replacement or prevent dispose() from releasing resources.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'rxflare_core',
          context: ErrorDescription('while canceling an RxFuture request'),
        ),
      );
    }
  }

  bool _isRequestValid(int requestId, CancelToken token) {
    if (isDisposed) return false;

    if (token.isCanceled) return false;

    return requestId == _requestId;
  }

  // =======================================================
  // getters
  // =======================================================

  bool get hasData => value.hasData;

  bool get hasError => value.hasError;

  T? get data => value.data;

  Object? get error => value.error;

  bool get isLoading => value.connectionState == ConnectionState.waiting;

  bool get isInitialLoading => isLoading && !hasData;

  bool get isRefreshing => _isRefreshing;

  bool get isRetrying => _isRetrying;

  bool get isPolling => _isPolling;

  bool get isRequesting => _runningRequests > 0;

  bool get isStale =>
      hasData && value.connectionState == ConnectionState.waiting;

  bool get hasSoftError => _lastSoftError != null;

  Object? get lastSoftError => _lastSoftError;

  DateTime? get cacheTime => _cacheTime;

  // =======================================================
  // listener helper
  // =======================================================

  VoidCallback listenState(VoidCallback listener) {
    return listen((_) {
      listener();
    });
  }

  // =======================================================
  // dispose
  // =======================================================

  @override
  void dispose() {
    if (isDisposed) return;

    _requestPending = false;
    _cancelCurrentRequest();

    _debounceTimer?.cancel();
    _throttleTimer?.cancel();
    _pollTimer?.cancel();

    for (final disposer in _depDisposers) {
      disposer();
    }
    _depDisposers.clear();

    _cache = null;
    _hasCache = false;
    _cacheTime = null;
    _lastSoftError = null;

    super.dispose();
  }
}

// =======================================================
// CancelToken
// =======================================================

class CancelToken {
  bool isCanceled = false;

  VoidCallback? onCancel;

  void cancel() {
    if (isCanceled) return;

    isCanceled = true;

    onCancel?.call();
  }
}
