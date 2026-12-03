import 'package:ledgerflow_flutter/core/result/result.dart';
import 'package:ledgerflow_flutter/features/wallets/domain/ledger_backup_codec.dart';
import 'package:ledgerflow_flutter/features/wallets/domain/wallet.dart';

abstract interface class WalletRepository {
  Stream<List<Wallet>> watchWallets();

  Future<Result<Wallet>> createWallet({
    required String name,
    String currency = 'VND',
    int initialBalanceMinor = 0,
    bool isShared = false,
  });

  Future<Result<void>> transferBetweenWallets({
    required String sourceWalletId,
    required String destinationWalletId,
    required int amountMinor,
    String note = '',
  });

  Future<Result<BackupEnvelope>> exportBackupSnapshot();

  Future<Result<BackupImportResult>> importBackupJson(String rawJson);
}
