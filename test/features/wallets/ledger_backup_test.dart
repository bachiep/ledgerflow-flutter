import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerflow_flutter/app.dart';
import 'package:ledgerflow_flutter/core/config/app_config.dart';
import 'package:ledgerflow_flutter/core/database/app_database.dart';
import 'package:ledgerflow_flutter/core/database/sample_data_seeder.dart';
import 'package:ledgerflow_flutter/core/di/service_locator.dart';
import 'package:ledgerflow_flutter/core/time/clock.dart';
import 'package:ledgerflow_flutter/features/auth/domain/app_session.dart';
import 'package:ledgerflow_flutter/features/sync/data/connectivity_plus_network_connectivity.dart';
import 'package:ledgerflow_flutter/features/sync/data/simulated_remote_sync_data_source.dart';
import 'package:ledgerflow_flutter/features/wallets/data/drift_wallet_repository.dart';
import 'package:ledgerflow_flutter/features/wallets/domain/ledger_backup_codec.dart';
import 'package:ledgerflow_flutter/features/wallets/presentation/cubit/wallets_cubit.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('LedgerBackupCodec & AppDatabase Atomic Backup/Restore', () {
    late AppDatabase sourceDb;
    late FixedClock clock;

    setUp(() async {
      sourceDb = AppDatabase.forTesting(NativeDatabase.memory());
      clock = FixedClock(DateTime.utc(2026, 11, 20, 9, 0));
      await SampleDataSeeder(sourceDb, clock).seedDefaultCategories();

      final t0 = clock.nowUtc().millisecondsSinceEpoch;
      await sourceDb.updateCategoryBudget(
        categoryId: SampleDataSeeder.catCoffeeId,
        monthlyBudgetMinor: 950000,
        updatedAtEpochMs: t0 + 100,
      );

      await sourceDb.upsertWalletAtomic(
        id: 'w-main',
        name: 'Daily Checking',
        currency: 'VND',
        initialBalanceMinor: 2000000,
        isShared: false,
        updatedAtEpochMs: t0,
        outboxId: 'o-w-main',
      );
      await sourceDb.upsertWalletAtomic(
        id: 'w-group',
        name: 'Housemates Pool',
        currency: 'VND',
        initialBalanceMinor: 1500000,
        isShared: true,
        updatedAtEpochMs: t0,
        outboxId: 'o-w-group',
      );

      await sourceDb.upsertTransactionAtomic(
        id: 'tx-income-1',
        walletId: 'w-main',
        categoryId: SampleDataSeeder.catSalaryId,
        type: 'income',
        amountMinor: 5000000,
        note: 'Freelance milestone',
        occurredAtEpochMs: t0 + 200,
        updatedAtEpochMs: t0 + 200,
        outboxId: 'o-tx-1',
      );
      await sourceDb.upsertTransactionAtomic(
        id: 'tx-expense-1',
        walletId: 'w-main',
        categoryId: SampleDataSeeder.catCoffeeId,
        type: 'expense',
        amountMinor: 85000,
        note: 'Pour-over coffee',
        occurredAtEpochMs: t0 + 300,
        updatedAtEpochMs: t0 + 300,
        outboxId: 'o-tx-2',
      );
      await sourceDb.upsertTransactionAtomic(
        id: 'tx-tombstone-1',
        walletId: 'w-group',
        categoryId: SampleDataSeeder.catFoodId,
        type: 'expense',
        amountMinor: 320000,
        note: 'Accidental duplicate bill',
        occurredAtEpochMs: t0 + 400,
        updatedAtEpochMs: t0 + 400,
        outboxId: 'o-tx-3',
      );
      await sourceDb.softDeleteTransactionAtomic(
        transactionId: 'tx-tombstone-1',
        deletedAtEpochMs: t0 + 500,
        outboxId: 'o-tx-3-del',
      );

      await sourceDb.markOutboxProcessed(
        items: await sourceDb.getPendingOutboxItems(),
        processedAtEpochMs: t0 + 600,
      );
    });

    tearDown(() async {
      await sourceDb.close();
    });

    test(
      'exportBackupSnapshot -> JSON round-trip -> importBackupSnapshotAtomic restores exact balances, budgets, tombstones, and sync_outbox on fresh DB',
      () async {
        final exported = await sourceDb.exportBackupSnapshot(
          nowUtc: DateTime.utc(2026, 11, 20, 10, 0),
        );
        final rawJson = exported.toPrettyJson();

        final parsed = LedgerBackupCodec.parseAndValidate(rawJson);
        expect(parsed.format, LedgerBackupCodec.formatId);
        expect(parsed.schemaVersion, 1);
        expect(parsed.wallets, hasLength(2));
        expect(parsed.transactions, hasLength(3));

        final freshDb = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(freshDb.close);

        final importAtMs =
            DateTime.utc(2026, 11, 20, 11, 0).millisecondsSinceEpoch;
        final result = await freshDb.importBackupSnapshotAtomic(
          parsed,
          importedAtEpochMs: importAtMs,
        );

        expect(result.categoriesApplied, exported.categories.length);
        expect(result.walletsApplied, 2);
        expect(result.transactionsApplied, 3);
        expect(result.skippedOlder, 0);

        // Exact wallet balances: 2,000,000 + 5,000,000 - 85,000 = 6,915,000; group = 1,500,000 (tombstone excluded)
        expect(await freshDb.getWalletBalance('w-main'), 6915000);
        expect(await freshDb.getWalletBalance('w-group'), 1500000);

        // Category custom budget restored
        final categories = await freshDb.watchCategories().first;
        final coffee = categories
            .firstWhere((c) => c.id == SampleDataSeeder.catCoffeeId);
        expect(coffee.monthlyBudgetMinor, 950000);

        // Active vs tombstoned transactions preserved
        final activeTxs = await freshDb.watchActiveTransactions().first;
        expect(activeTxs, hasLength(2));
        final allTxs = await freshDb.select(freshDb.transactions).get();
        expect(allTxs, hasLength(3));
        final tombstone =
            allTxs.firstWhere((t) => t.id == 'tx-tombstone-1');
        expect(tombstone.deletedAtEpochMs, isNotNull);
        expect(tombstone.syncStatus, 'pending');

        // Matching pending sync_outbox entries created for all wallets + transactions, wallets ordered first
        final outbox = await freshDb.getPendingOutboxItems();
        expect(outbox, hasLength(5));
        expect(outbox.take(2).every((o) => o.entityType == 'wallet'), isTrue);
        expect(
          outbox.skip(2).every((o) => o.entityType == 'transaction'),
          isTrue,
        );
        final tombstoneOutbox =
            outbox.firstWhere((o) => o.entityId == 'tx-tombstone-1');
        expect(tombstoneOutbox.operation, 'delete');
      },
    );

    test(
      're-importing an identical backup is idempotent with 0 applied, N skippedOlder, and zero duplicate outbox entries',
      () async {
        final exported = await sourceDb.exportBackupSnapshot(
          nowUtc: DateTime.utc(2026, 11, 20, 10, 0),
        );
        final targetDb = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(targetDb.close);

        final firstImport = await targetDb.importBackupSnapshotAtomic(
          exported,
          importedAtEpochMs: 1700000000000,
        );
        expect(firstImport.walletsApplied, 2);
        expect(firstImport.transactionsApplied, 3);
        expect(firstImport.skippedOlder, 0);

        final outboxAfterFirst = await targetDb.getPendingOutboxItems();
        expect(outboxAfterFirst, hasLength(5));

        final secondImport = await targetDb.importBackupSnapshotAtomic(
          exported,
          importedAtEpochMs: 1700000060000,
        );
        expect(secondImport.categoriesApplied, 0);
        expect(secondImport.walletsApplied, 0);
        expect(secondImport.transactionsApplied, 0);
        expect(
          secondImport.skippedOlder,
          exported.categories.length +
              exported.wallets.length +
              exported.transactions.length,
        );

        final outboxAfterSecond = await targetDb.getPendingOutboxItems();
        expect(outboxAfterSecond, hasLength(5));
        expect(await targetDb.select(targetDb.wallets).get(), hasLength(2));
        expect(
          await targetDb.select(targetDb.transactions).get(),
          hasLength(3),
        );
      },
    );

    test(
      'newer local edits survive an older backup import via strict Last-Write-Wins',
      () async {
        final olderBackup = await sourceDb.exportBackupSnapshot(
          nowUtc: DateTime.utc(2026, 11, 20, 10, 0),
        );

        // Advance clock and make newer local mutations in sourceDb
        clock.advance(const Duration(hours: 2));
        final newerEpoch = clock.nowUtc().millisecondsSinceEpoch;

        await sourceDb.updateCategoryBudget(
          categoryId: SampleDataSeeder.catCoffeeId,
          monthlyBudgetMinor: 1400000,
          updatedAtEpochMs: newerEpoch,
        );
        await sourceDb.upsertWalletAtomic(
          id: 'w-main',
          name: 'Daily Checking Renamed',
          currency: 'VND',
          initialBalanceMinor: 2500000,
          isShared: false,
          updatedAtEpochMs: newerEpoch,
          outboxId: 'o-newer-wallet',
        );
        await sourceDb.upsertTransactionAtomic(
          id: 'tx-expense-1',
          walletId: 'w-main',
          categoryId: SampleDataSeeder.catCoffeeId,
          type: 'expense',
          amountMinor: 120000,
          note: 'Updated specialty beans',
          occurredAtEpochMs: newerEpoch,
          updatedAtEpochMs: newerEpoch,
          outboxId: 'o-newer-tx',
        );

        final outboxCountBefore =
            (await sourceDb.getPendingOutboxItems()).length;

        final result = await sourceDb.importBackupSnapshotAtomic(
          olderBackup,
          importedAtEpochMs: newerEpoch + 1000,
        );

        expect(result.categoriesApplied, 0);
        expect(result.walletsApplied, 0);
        expect(result.transactionsApplied, 0);
        expect(
          result.skippedOlder,
          olderBackup.categories.length +
              olderBackup.wallets.length +
              olderBackup.transactions.length,
        );

        // Verify newer local edits were NOT overwritten
        final wallets = await sourceDb.select(sourceDb.wallets).get();
        final mainWallet = wallets.firstWhere((w) => w.id == 'w-main');
        expect(mainWallet.name, 'Daily Checking Renamed');
        expect(mainWallet.initialBalanceMinor, 2500000);

        final txs = await sourceDb.watchActiveTransactions().first;
        final editedTx =
            txs.firstWhere((t) => t.transaction.id == 'tx-expense-1');
        expect(editedTx.transaction.amountMinor, 120000);
        expect(editedTx.transaction.note, 'Updated specialty beans');

        final cats = await sourceDb.watchCategories().first;
        final coffee =
            cats.firstWhere((c) => c.id == SampleDataSeeder.catCoffeeId);
        expect(coffee.monthlyBudgetMinor, 1400000);

        expect(
          (await sourceDb.getPendingOutboxItems()).length,
          outboxCountBefore,
        );
      },
    );

    test(
      'rejects empty JSON, malformed JSON, and unsupported format or schemaVersion',
      () {
        expect(
          () => LedgerBackupCodec.parseAndValidate('   '),
          throwsA(isA<BackupValidationException>()),
        );
        expect(
          () => LedgerBackupCodec.parseAndValidate('{not-valid-json'),
          throwsA(isA<BackupValidationException>()),
        );
        expect(
          () => LedgerBackupCodec.parseAndValidate(
            jsonEncode({
              'format': 'other_app_v9',
              'schemaVersion': 1,
              'exportedAtUtc': '2026-11-20T10:00:00.000Z',
              'checksum': '0123456789abcdef',
              'categories': const <Object>[],
              'wallets': const <Object>[],
              'transactions': const <Object>[],
            }),
          ),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.message,
              'message',
              contains('Unsupported backup format'),
            ),
          ),
        );
        expect(
          () => LedgerBackupCodec.parseAndValidate(
            jsonEncode({
              'format': LedgerBackupCodec.formatId,
              'schemaVersion': 99,
              'exportedAtUtc': '2026-11-20T10:00:00.000Z',
              'checksum': '0123456789abcdef',
              'categories': const <Object>[],
              'wallets': const <Object>[],
              'transactions': const <Object>[],
            }),
          ),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.message,
              'message',
              contains('Unsupported schemaVersion'),
            ),
          ),
        );
      },
    );

    test(
      'rejects corrupted checksum when payload or checksum hex is tampered with zero DB mutations',
      () async {
        final exported = await sourceDb.exportBackupSnapshot(
          nowUtc: DateTime.utc(2026, 11, 20, 10, 0),
        );
        final tamperedJson = exported
            .toPrettyJson()
            .replaceFirst('Pour-over coffee', 'Tampered coffee');

        final targetDb = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(targetDb.close);
        final repo = DriftWalletRepository(database: targetDb, clock: clock);

        final res = await repo.importBackupJson(tamperedJson);
        expect(res.isFailure, isTrue);
        expect(res.failureOrNull!.message, contains('Checksum mismatch'));

        expect(await targetDb.select(targetDb.wallets).get(), isEmpty);
        expect(await targetDb.select(targetDb.transactions).get(), isEmpty);
        expect(await targetDb.getPendingOutboxItems(), isEmpty);
      },
    );

    test(
      'rejects amountMinor <= 0 on active transactions and invalid entry types with zero DB mutations',
      () async {
        const validCat = BackupCategoryRecord(
          id: 'c-food',
          name: 'Food',
          type: 'expense',
          iconName: 'restaurant',
          colorHex: 0xFFEA580C,
          monthlyBudgetMinor: 0,
          updatedAtEpochMs: 1000,
        );
        const validWallet = BackupWalletRecord(
          id: 'w-1',
          name: 'Cash',
          currency: 'VND',
          initialBalanceMinor: 100000,
          isShared: false,
          updatedAtEpochMs: 1000,
        );
        const zeroAmountTx = BackupTransactionRecord(
          id: 'tx-zero',
          walletId: 'w-1',
          categoryId: 'c-food',
          type: 'expense',
          amountMinor: 0,
          note: 'Zero invalid',
          occurredAtEpochMs: 1000,
          updatedAtEpochMs: 1000,
        );

        final badAmountEnvelope = BackupEnvelope.create(
          exportedAtUtc: DateTime.utc(2026, 11, 20),
          categories: const [validCat],
          wallets: const [validWallet],
          transactions: const [zeroAmountTx],
        );

        expect(
          () => LedgerBackupCodec.parseAndValidate(
            badAmountEnvelope.toPrettyJson(),
          ),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.message,
              'message',
              contains('amount_minor > 0'),
            ),
          ),
        );

        const badTypeTx = BackupTransactionRecord(
          id: 'tx-bad-type',
          walletId: 'w-1',
          categoryId: 'c-food',
          type: 'transfer',
          amountMinor: 50000,
          note: 'Invalid type',
          occurredAtEpochMs: 1000,
          updatedAtEpochMs: 1000,
        );
        final badTypeEnvelope = BackupEnvelope.create(
          exportedAtUtc: DateTime.utc(2026, 11, 20),
          categories: const [validCat],
          wallets: const [validWallet],
          transactions: const [badTypeTx],
        );

        final targetDb = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(targetDb.close);

        await expectLater(
          () => targetDb.importBackupSnapshotAtomic(
            badTypeEnvelope,
            importedAtEpochMs: 2000,
          ),
          throwsA(
            isA<BackupValidationException>().having(
              (e) => e.message,
              'message',
              contains('invalid type'),
            ),
          ),
        );

        expect(await targetDb.select(targetDb.categories).get(), isEmpty);
        expect(await targetDb.select(targetDb.wallets).get(), isEmpty);
        expect(await targetDb.select(targetDb.transactions).get(), isEmpty);
      },
    );

    test(
      'rejects dangling walletId missing from both backup envelope and target DB with zero partial DB mutations',
      () async {
        const validCat = BackupCategoryRecord(
          id: 'c-food',
          name: 'Food',
          type: 'expense',
          iconName: 'restaurant',
          colorHex: 0xFFEA580C,
          monthlyBudgetMinor: 0,
          updatedAtEpochMs: 1000,
        );
        const validWallet = BackupWalletRecord(
          id: 'w-present',
          name: 'Cash',
          currency: 'VND',
          initialBalanceMinor: 100000,
          isShared: false,
          updatedAtEpochMs: 1000,
        );
        const danglingTx = BackupTransactionRecord(
          id: 'tx-dangling',
          walletId: 'w-ghost-missing',
          categoryId: 'c-food',
          type: 'expense',
          amountMinor: 50000,
          note: 'Orphaned wallet reference',
          occurredAtEpochMs: 1000,
          updatedAtEpochMs: 1000,
        );

        final danglingEnvelope = BackupEnvelope.create(
          exportedAtUtc: DateTime.utc(2026, 11, 20),
          categories: const [validCat],
          wallets: const [validWallet],
          transactions: const [danglingTx],
        );

        final targetDb = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(targetDb.close);
        final repo = DriftWalletRepository(database: targetDb, clock: clock);

        final res = await repo.importBackupJson(danglingEnvelope.toPrettyJson());
        expect(res.isFailure, isTrue);
        expect(res.failureOrNull!.message, contains('w-ghost-missing'));

        // Zero partial mutations: neither validCat nor validWallet was committed
        expect(await targetDb.select(targetDb.categories).get(), isEmpty);
        expect(await targetDb.select(targetDb.wallets).get(), isEmpty);
        expect(await targetDb.select(targetDb.transactions).get(), isEmpty);
        expect(await targetDb.getPendingOutboxItems(), isEmpty);
      },
    );
  });

  group('WalletsPage & BackupRestoreSheet Responsive Widget Tests', () {
    String? lastClipboardText;

    setUp(() async {
      lastClipboardText = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          lastClipboardText = args['text'] as String?;
        } else if (call.method == 'Clipboard.getData') {
          return <String, dynamic>{'text': lastClipboardText};
        }
        return null;
      });

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final clock = FixedClock(DateTime.utc(2026, 11, 20, 10, 0));
      await SampleDataSeeder(db, clock).seedGuestSampleIfEmpty();

      await configureDependencies(
        config: const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
        clock: clock,
        database: db,
        connectivity: const AlwaysOnlineNetworkConnectivity(),
        simulatedDataSource: SimulatedRemoteSyncDataSource(
          clock: clock,
          simulatedLatency: Duration.zero,
        ),
        initialSession: const SessionGuest(),
      );
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      await disposeDependencies();
    });

    testWidgets(
      'renders cleanly at 320x640 and 393x852 with zero overflow, copies export JSON, displays inline error on invalid JSON, and restores valid backup',
      (WidgetTester tester) async {
        for (final viewport in const [Size(320, 640), Size(393, 852)]) {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(const LedgerFlowApp());
          await tester.runAsync(() async {
            for (var i = 0; i < 30; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
              if (sl<WalletsCubit>().state is WalletsLoaded) {
                break;
              }
            }
          });
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('Wallets'));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          expect(find.byKey(const Key('quick_transfer_button')), findsOneWidget);
          expect(find.byKey(const Key('backup_restore_button')), findsOneWidget);

          await tester.ensureVisible(
            find.byKey(const Key('backup_restore_button')),
          );
          await tester.pumpAndSettle();

          // Open Backup / Restore sheet
          await tester.tap(find.byKey(const Key('backup_restore_button')));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Verify Export summary & preview
          expect(find.text('Offline JSON Backup'), findsOneWidget);
          expect(
            find.byKey(const Key('backup_export_summary_banner')),
            findsOneWidget,
          );
          expect(
            find.textContaining('2 wallets • 9 categories • 16 transactions'),
            findsOneWidget,
          );
          expect(find.byKey(const Key('backup_json_preview')), findsOneWidget);
          expect(find.textContaining('"ledgerflow_backup_v1"'), findsOneWidget);

          // Copy JSON on first viewport
          if (viewport.width == 320) {
            await tester.tap(find.byKey(const Key('copy_backup_json_button')));
            await tester.pumpAndSettle();
            expect(lastClipboardText, isNotNull);
            expect(lastClipboardText, contains('"ledgerflow_backup_v1"'));
          }

          // Switch to Restore mode and test invalid JSON error inline
          await tester.tap(find.byKey(const Key('backup_mode_restore_tab')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.enterText(
            find.byKey(const Key('restore_json_field')),
            '{"format": "ledgerflow_backup_v1", "corrupted',
          );
          await tester.tap(find.byKey(const Key('validate_restore_button')));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          expect(find.byKey(const Key('restore_error_banner')), findsOneWidget);
          expect(find.textContaining('Malformed JSON snapshot'), findsOneWidget);

          if (viewport.width == 320) {
            await tester.tap(find.byTooltip('Close'));
            await tester.pumpAndSettle();
            ScaffoldMessenger.of(
              tester.element(find.byType(Scaffold).first),
            ).clearSnackBars();
            await tester.pumpAndSettle();
          } else {
            // On 393x852, also test restoring valid JSON containing a new wallet + transaction
            final validNewSnapshot = BackupEnvelope.create(
              exportedAtUtc: DateTime.utc(2026, 11, 21, 12, 0),
              categories: const [],
              wallets: const [
                BackupWalletRecord(
                  id: 'w-restored-vault',
                  name: 'Restored Emergency Vault',
                  currency: 'VND',
                  initialBalanceMinor: 3000000,
                  isShared: false,
                  updatedAtEpochMs: 1795262400000,
                ),
              ],
              transactions: const [
                BackupTransactionRecord(
                  id: 'tx-restored-1',
                  walletId: 'w-restored-vault',
                  categoryId: SampleDataSeeder.catSalaryId,
                  type: 'income',
                  amountMinor: 500000,
                  note: 'Restored stipend',
                  occurredAtEpochMs: 1795262400000,
                  updatedAtEpochMs: 1795262400000,
                ),
              ],
            );

            await tester.enterText(
              find.byKey(const Key('restore_json_field')),
              validNewSnapshot.toPrettyJson(),
            );
            await tester.tap(find.byKey(const Key('validate_restore_button')));
            await tester.pump();
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 80)),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            expect(
              find.textContaining(
                'Restored 1 wallets, 1 transactions (0 unchanged)',
              ),
              findsOneWidget,
            );
            await tester.scrollUntilVisible(
              find.text('Restored Emergency Vault'),
              120,
              scrollable: find.byType(Scrollable).last,
            );
            expect(find.text('Restored Emergency Vault'), findsOneWidget);
          }
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });
}
