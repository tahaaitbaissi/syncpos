// ignore_for_file: prefer_initializing_formals

import 'dart:math';

import '../../../core/api/api_exception.dart';
import '../../../core/config/app_config.dart';
import '../../../data/local/app_database.dart';
import '../data/sync_api.dart';

/// Outcome of one sync run.
class SyncRunResult {
  const SyncRunResult({
    this.accepted = 0,
    this.duplicate = 0,
    this.rejected = 0,
    this.retry = 0,
    this.paused = false,
    this.message,
  });

  final int accepted;
  final int duplicate;
  final int rejected;
  final int retry;
  final bool paused;
  final String? message;

  int get sent => accepted + duplicate + rejected + retry;

  bool get hasWork => sent > 0;
}

/// Builds batches from the local queue, sends them and applies per-item results.
class BatchSyncService {
  BatchSyncService({
    required LocalSaleDao local,
    required SyncApi api,
    DateTime Function()? now,
    Random? random,
    this.maxBatchSize = 100,
    this.maxAttempts = 10,
    this.initialBackoff = const Duration(seconds: 2),
    this.maxBackoff = const Duration(minutes: 5),
  })  : _local = local,
        _api = api,
        _now = now ?? DateTime.now,
        _random = random ?? Random();

  final LocalSaleDao _local;
  final SyncApi _api;
  final DateTime Function() _now;
  final Random _random;
  final int maxBatchSize;
  final int maxAttempts;
  final Duration initialBackoff;
  final Duration maxBackoff;

  /// Sends at most [maxBatchSize] due sales. A 401/403 pauses without dropping the queue.
  Future<SyncRunResult> syncPending() async {
    final now = _now();
    final transactions = await _local.pendingTransactions(
      limit: maxBatchSize,
      now: now,
    );
    if (transactions.isEmpty) {
      return const SyncRunResult();
    }

    final payload = SyncBatchPayload(
      deviceId: AppConfig.deviceId,
      syncTimestamp: now.toUtc(),
      transactions: await _buildPayload(transactions),
    );

    SyncBatchOutcome outcome;
    try {
      outcome = await _api.send(payload);
    } on ApiException catch (exception) {
      if (exception.statusCode == 401 || exception.statusCode == 403) {
        return const SyncRunResult(
          paused: true,
          message: 'Session expirée. La file locale est conservée.',
        );
      }
      if (exception.statusCode == 429 || exception.statusCode >= 500) {
        final count = await _retryAll(
          transactions,
          'Le serveur est indisponible. Nouvelle tentative planifiée.',
          now,
        );
        return SyncRunResult(
          retry: count,
          message: 'Synchronisation reportée.',
        );
      }
      for (final transaction in transactions) {
        await _local.markFailed(
          transaction.uuid,
          'La synchronisation a été refusée par le serveur.',
        );
      }
      return SyncRunResult(
        rejected: transactions.length,
        message: 'La synchronisation a été refusée.',
      );
    } catch (_) {
      final count = await _retryAll(
        transactions,
        'Réseau indisponible. Nouvelle tentative planifiée.',
        now,
      );
      return SyncRunResult(
        retry: count,
        message: 'Réseau indisponible.',
      );
    }

    return _applyResults(transactions, outcome, now);
  }

  Future<List<SyncTransactionPayload>> _buildPayload(
    List<LocalTransaction> transactions,
  ) async {
    final payloads = <SyncTransactionPayload>[];
    for (final transaction in transactions) {
      final lines = await _local.linesFor(transaction.uuid);
      payloads.add(
        SyncTransactionPayload(
          uuid: transaction.uuid,
          clientCreatedAt: transaction.clientCreatedAt,
          reportedTotalCents: transaction.reportedTotalCents,
          globalDiscountCents: transaction.globalDiscountCents,
          paymentMethod: transaction.paymentMethod,
          lines: lines
              .map(
                (line) => SyncLinePayload(
                  productId: line.productId,
                  quantity: line.quantity,
                  unitPriceCents: line.unitPriceCents,
                  discountCents: line.discountCents,
                ),
              )
              .toList(),
        ),
      );
    }
    return payloads;
  }

  Future<SyncRunResult> _applyResults(
    List<LocalTransaction> transactions,
    SyncBatchOutcome outcome,
    DateTime now,
  ) async {
    final byUuid = {for (final result in outcome.results) result.uuid: result};
    var accepted = 0;
    var duplicate = 0;
    var rejected = 0;
    var retry = 0;

    for (final transaction in transactions) {
      final result = byUuid[transaction.uuid];
      if (result == null) {
        if (await _retryOne(transaction, 'Réponse de synchronisation incomplète.', now)) {
          retry++;
        }
        continue;
      }
      if (result.status == 'ACCEPTED') {
        await _local.markSynced(transaction.uuid, now);
        accepted++;
      } else if (result.status == 'DUPLICATE') {
        await _local.markSynced(transaction.uuid, now);
        duplicate++;
      } else if (result.rejected || !result.retryable) {
        await _local.markFailed(
          transaction.uuid,
          result.message ?? 'Vente refusée par le serveur.',
        );
        rejected++;
      } else {
        if (await _retryOne(
          transaction,
          result.message ?? 'Nouvelle tentative planifiée.',
          now,
        )) {
          retry++;
        }
      }
    }

    return SyncRunResult(
      accepted: accepted,
      duplicate: duplicate,
      rejected: rejected,
      retry: retry,
      message: accepted + duplicate > 0 ? 'Synchronisation terminée.' : null,
    );
  }

  Future<int> _retryAll(
    List<LocalTransaction> transactions,
    String message,
    DateTime now,
  ) async {
    var count = 0;
    for (final transaction in transactions) {
      if (await _retryOne(transaction, message, now)) {
        count++;
      }
    }
    return count;
  }

  Future<bool> _retryOne(
    LocalTransaction transaction,
    String message,
    DateTime now,
  ) async {
    if (transaction.attemptCount + 1 >= maxAttempts) {
      await _local.markFailed(
        transaction.uuid,
        'Nombre maximal de tentatives atteint.',
      );
      return false;
    }
    final next = now.add(_backoff(transaction.attemptCount));
    await _local.markRetry(transaction.uuid, message, next, now);
    return true;
  }

  /// 2 s, doubling, capped at 5 min, with ±20% jitter.
  Duration _backoff(int attempt) {
    final exponent = attempt.clamp(0, 8);
    final seconds = min(
      maxBackoff.inSeconds,
      initialBackoff.inSeconds * pow(2, exponent).toInt(),
    );
    final factor = 0.8 + _random.nextDouble() * 0.4;
    // Drift stores DateTime with second precision; round up so jitter cannot
    // shorten a retry below the intended window.
    return Duration(seconds: max(1, (seconds * factor).ceil()));
  }
}
