import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Thrown when a serialized backup snapshot fails structural, domain,
/// referential, or checksum verification.
final class BackupValidationException implements Exception {
  const BackupValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

final class BackupCategoryRecord extends Equatable {
  const BackupCategoryRecord({
    required this.id,
    required this.name,
    required this.type,
    required this.iconName,
    required this.colorHex,
    required this.monthlyBudgetMinor,
    required this.updatedAtEpochMs,
  });

  final String id;
  final String name;
  final String type;
  final String iconName;
  final int colorHex;
  final int monthlyBudgetMinor;
  final int updatedAtEpochMs;

  Map<String, Object?> toCanonicalMap() => <String, Object?>{
        'color_hex': colorHex,
        'icon_name': iconName,
        'id': id,
        'monthly_budget_minor': monthlyBudgetMinor,
        'name': name,
        'type': type,
        'updated_at_epoch_ms': updatedAtEpochMs,
      };

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'type': type,
        'icon_name': iconName,
        'color_hex': colorHex,
        'monthly_budget_minor': monthlyBudgetMinor,
        'updated_at_epoch_ms': updatedAtEpochMs,
      };

  @override
  List<Object?> get props => [
        id,
        name,
        type,
        iconName,
        colorHex,
        monthlyBudgetMinor,
        updatedAtEpochMs,
      ];
}

final class BackupWalletRecord extends Equatable {
  const BackupWalletRecord({
    required this.id,
    required this.name,
    required this.currency,
    required this.initialBalanceMinor,
    required this.isShared,
    required this.updatedAtEpochMs,
    this.deletedAtEpochMs,
  });

  final String id;
  final String name;
  final String currency;
  final int initialBalanceMinor;
  final bool isShared;
  final int updatedAtEpochMs;
  final int? deletedAtEpochMs;

  Map<String, Object?> toCanonicalMap() => <String, Object?>{
        'currency': currency,
        'deleted_at_epoch_ms': deletedAtEpochMs,
        'id': id,
        'initial_balance_minor': initialBalanceMinor,
        'is_shared': isShared,
        'name': name,
        'updated_at_epoch_ms': updatedAtEpochMs,
      };

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'currency': currency,
        'initial_balance_minor': initialBalanceMinor,
        'is_shared': isShared,
        'updated_at_epoch_ms': updatedAtEpochMs,
        'deleted_at_epoch_ms': deletedAtEpochMs,
      };

  @override
  List<Object?> get props => [
        id,
        name,
        currency,
        initialBalanceMinor,
        isShared,
        updatedAtEpochMs,
        deletedAtEpochMs,
      ];
}

final class BackupTransactionRecord extends Equatable {
  const BackupTransactionRecord({
    required this.id,
    required this.walletId,
    required this.categoryId,
    required this.type,
    required this.amountMinor,
    required this.note,
    required this.occurredAtEpochMs,
    required this.updatedAtEpochMs,
    this.deletedAtEpochMs,
  });

  final String id;
  final String walletId;
  final String categoryId;
  final String type;
  final int amountMinor;
  final String note;
  final int occurredAtEpochMs;
  final int updatedAtEpochMs;
  final int? deletedAtEpochMs;

  Map<String, Object?> toCanonicalMap() => <String, Object?>{
        'amount_minor': amountMinor,
        'category_id': categoryId,
        'deleted_at_epoch_ms': deletedAtEpochMs,
        'id': id,
        'note': note,
        'occurred_at_epoch_ms': occurredAtEpochMs,
        'type': type,
        'updated_at_epoch_ms': updatedAtEpochMs,
        'wallet_id': walletId,
      };

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'wallet_id': walletId,
        'category_id': categoryId,
        'type': type,
        'amount_minor': amountMinor,
        'note': note,
        'occurred_at_epoch_ms': occurredAtEpochMs,
        'updated_at_epoch_ms': updatedAtEpochMs,
        'deleted_at_epoch_ms': deletedAtEpochMs,
      };

  @override
  List<Object?> get props => [
        id,
        walletId,
        categoryId,
        type,
        amountMinor,
        note,
        occurredAtEpochMs,
        updatedAtEpochMs,
        deletedAtEpochMs,
      ];
}

final class BackupEnvelope extends Equatable {
  const BackupEnvelope({
    required this.format,
    required this.schemaVersion,
    required this.exportedAtUtc,
    required this.checksum,
    required this.categories,
    required this.wallets,
    required this.transactions,
  });

  factory BackupEnvelope.create({
    required DateTime exportedAtUtc,
    required List<BackupCategoryRecord> categories,
    required List<BackupWalletRecord> wallets,
    required List<BackupTransactionRecord> transactions,
  }) {
    final sortedCategories = List<BackupCategoryRecord>.of(categories)
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedWallets = List<BackupWalletRecord>.of(wallets)
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedTransactions = List<BackupTransactionRecord>.of(transactions)
      ..sort((a, b) => a.id.compareTo(b.id));

    final checksum = LedgerBackupCodec.computeChecksum(
      categories: sortedCategories,
      wallets: sortedWallets,
      transactions: sortedTransactions,
    );

    return BackupEnvelope(
      format: LedgerBackupCodec.formatId,
      schemaVersion: LedgerBackupCodec.supportedSchemaVersion,
      exportedAtUtc: exportedAtUtc.toUtc(),
      checksum: checksum,
      categories: List<BackupCategoryRecord>.unmodifiable(sortedCategories),
      wallets: List<BackupWalletRecord>.unmodifiable(sortedWallets),
      transactions:
          List<BackupTransactionRecord>.unmodifiable(sortedTransactions),
    );
  }

  final String format;
  final int schemaVersion;
  final DateTime exportedAtUtc;
  final String checksum;
  final List<BackupCategoryRecord> categories;
  final List<BackupWalletRecord> wallets;
  final List<BackupTransactionRecord> transactions;

  Map<String, Object?> toJson() => <String, Object?>{
        'format': format,
        'schemaVersion': schemaVersion,
        'exportedAtUtc': exportedAtUtc.toUtc().toIso8601String(),
        'checksum': checksum,
        'categories': categories.map((c) => c.toJson()).toList(growable: false),
        'wallets': wallets.map((w) => w.toJson()).toList(growable: false),
        'transactions':
            transactions.map((t) => t.toJson()).toList(growable: false),
      };

  String toPrettyJson() => LedgerBackupCodec.encode(this, pretty: true);

  String toCompactJson() => LedgerBackupCodec.encode(this, pretty: false);

  @override
  List<Object?> get props => [
        format,
        schemaVersion,
        exportedAtUtc,
        checksum,
        categories,
        wallets,
        transactions,
      ];
}

final class BackupImportResult extends Equatable {
  const BackupImportResult({
    required this.categoriesApplied,
    required this.walletsApplied,
    required this.transactionsApplied,
    required this.skippedOlder,
  });

  final int categoriesApplied;
  final int walletsApplied;
  final int transactionsApplied;
  final int skippedOlder;

  int get totalApplied =>
      categoriesApplied + walletsApplied + transactionsApplied;

  @override
  List<Object?> get props => [
        categoriesApplied,
        walletsApplied,
        transactionsApplied,
        skippedOlder,
      ];
}

/// Pure-Dart encoder, validator, and 64-bit FNV-1a integrity checker for
/// portable offline LedgerFlow snapshots (`ledgerflow_backup_v1`).
final class LedgerBackupCodec {
  LedgerBackupCodec._();

  static const String formatId = 'ledgerflow_backup_v1';
  static const int supportedSchemaVersion = 1;

  static final BigInt _fnv64OffsetBasis =
      BigInt.parse('cbf29ce484222325', radix: 16);
  static final BigInt _fnv64Prime = BigInt.parse('100000001b3', radix: 16);
  static final BigInt _mask64 = BigInt.parse('ffffffffffffffff', radix: 16);
  static final RegExp _hex16Pattern = RegExp(r'^[0-9a-fA-F]{16}$');

  /// Computes a deterministic 16-char lowercase hex 64-bit FNV-1a digest over
  /// canonical sorted JSON of [categories], [wallets], and [transactions].
  ///
  /// Uses [BigInt] arithmetic so digests are bit-identical across 64-bit native
  /// builds (Android/Desktop) and JavaScript/WebAssembly web targets.
  static String computeChecksum({
    required List<BackupCategoryRecord> categories,
    required List<BackupWalletRecord> wallets,
    required List<BackupTransactionRecord> transactions,
  }) {
    final sortedCategories = List<BackupCategoryRecord>.of(categories)
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedWallets = List<BackupWalletRecord>.of(wallets)
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedTransactions = List<BackupTransactionRecord>.of(transactions)
      ..sort((a, b) => a.id.compareTo(b.id));

    final canonicalPayload = jsonEncode(<String, Object?>{
      'categories':
          sortedCategories.map((c) => c.toCanonicalMap()).toList(growable: false),
      'transactions': sortedTransactions
          .map((t) => t.toCanonicalMap())
          .toList(growable: false),
      'wallets':
          sortedWallets.map((w) => w.toCanonicalMap()).toList(growable: false),
    });

    final bytes = utf8.encode(canonicalPayload);
    var hash = _fnv64OffsetBasis;
    for (final byte in bytes) {
      hash = hash ^ BigInt.from(byte);
      hash = (hash * _fnv64Prime) & _mask64;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  static String encode(BackupEnvelope envelope, {bool pretty = true}) {
    final map = envelope.toJson();
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(map);
    }
    return jsonEncode(map);
  }

  /// Parses [rawJson] into a typed [BackupEnvelope] and validates schema
  /// compatibility, field invariants, foreign-key references, and FNV-1a checksum.
  static BackupEnvelope parseAndValidate(
    String rawJson, {
    Set<String> existingWalletIds = const {},
    Set<String> existingCategoryIds = const {},
  }) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      throw const BackupValidationException('Backup JSON cannot be empty.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (error) {
      throw BackupValidationException(
        'Malformed JSON snapshot: ${error.message}',
      );
    }

    if (decoded is! Map<String, Object?>) {
      throw const BackupValidationException(
        'Backup root must be a JSON object.',
      );
    }

    final format = decoded['format'];
    if (format is! String || format != formatId) {
      throw BackupValidationException(
        'Unsupported backup format "${format ?? 'null'}". Expected "$formatId".',
      );
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != supportedSchemaVersion) {
      throw BackupValidationException(
        'Unsupported schemaVersion "${schemaVersion ?? 'null'}". Expected $supportedSchemaVersion.',
      );
    }

    final exportedRaw = decoded['exportedAtUtc'];
    if (exportedRaw is! String || exportedRaw.trim().isEmpty) {
      throw const BackupValidationException(
        'Missing or invalid "exportedAtUtc" timestamp.',
      );
    }
    final exportedAt = DateTime.tryParse(exportedRaw);
    if (exportedAt == null) {
      throw BackupValidationException(
        'Invalid ISO-8601 "exportedAtUtc" timestamp: "$exportedRaw".',
      );
    }

    final checksum = decoded['checksum'];
    if (checksum is! String || !_hex16Pattern.hasMatch(checksum)) {
      throw const BackupValidationException(
        'Missing or malformed 64-bit hex "checksum".',
      );
    }

    final rawCategories = _requireList(decoded, 'categories');
    final rawWallets = _requireList(decoded, 'wallets');
    final rawTransactions = _requireList(decoded, 'transactions');

    final categories = <BackupCategoryRecord>[];
    final seenCategories = <String>{};
    for (var i = 0; i < rawCategories.length; i++) {
      final map = _requireMap(rawCategories[i], 'categories[$i]');
      final id = _requireNonEmptyString(map, 'id', 'categories[$i]');
      if (!seenCategories.add(id)) {
        throw BackupValidationException('Duplicate category id "$id".');
      }
      final name = _requireNonEmptyString(
        map,
        'name',
        'categories[$i]',
        maxLength: 60,
      );
      final type = _requireNonEmptyString(map, 'type', 'categories[$i]');
      _validateEntryType(type, 'Category "$id"');
      final iconName =
          _requireNonEmptyString(map, 'icon_name', 'categories[$i]');
      final colorHex = _requireInt(map, 'color_hex', 'categories[$i]');
      final budget =
          _requireInt(map, 'monthly_budget_minor', 'categories[$i]');
      if (budget < 0) {
        throw BackupValidationException(
          'Category "$id" cannot have negative monthly_budget_minor ($budget).',
        );
      }
      final updatedAt =
          _requireInt(map, 'updated_at_epoch_ms', 'categories[$i]');
      if (updatedAt < 0) {
        throw BackupValidationException(
          'Category "$id" has negative updated_at_epoch_ms.',
        );
      }

      categories.add(
        BackupCategoryRecord(
          id: id,
          name: name,
          type: type,
          iconName: iconName,
          colorHex: colorHex,
          monthlyBudgetMinor: budget,
          updatedAtEpochMs: updatedAt,
        ),
      );
    }

    final wallets = <BackupWalletRecord>[];
    final seenWallets = <String>{};
    for (var i = 0; i < rawWallets.length; i++) {
      final map = _requireMap(rawWallets[i], 'wallets[$i]');
      final id = _requireNonEmptyString(map, 'id', 'wallets[$i]');
      if (!seenWallets.add(id)) {
        throw BackupValidationException('Duplicate wallet id "$id".');
      }
      final name = _requireNonEmptyString(
        map,
        'name',
        'wallets[$i]',
        maxLength: 80,
      );
      final currency =
          _requireNonEmptyString(map, 'currency', 'wallets[$i]').toUpperCase();
      final initialBalance =
          _requireInt(map, 'initial_balance_minor', 'wallets[$i]');
      final isShared = _requireBool(map, 'is_shared', 'wallets[$i]');
      final updatedAt = _requireInt(map, 'updated_at_epoch_ms', 'wallets[$i]');
      final deletedAt =
          _optionalNullableInt(map, 'deleted_at_epoch_ms', 'wallets[$i]');
      if (updatedAt < 0 || (deletedAt != null && deletedAt < 0)) {
        throw BackupValidationException(
          'Wallet "$id" has negative timestamp.',
        );
      }

      wallets.add(
        BackupWalletRecord(
          id: id,
          name: name,
          currency: currency,
          initialBalanceMinor: initialBalance,
          isShared: isShared,
          updatedAtEpochMs: updatedAt,
          deletedAtEpochMs: deletedAt,
        ),
      );
    }

    final transactions = <BackupTransactionRecord>[];
    final seenTransactions = <String>{};
    for (var i = 0; i < rawTransactions.length; i++) {
      final map = _requireMap(rawTransactions[i], 'transactions[$i]');
      final id = _requireNonEmptyString(map, 'id', 'transactions[$i]');
      if (!seenTransactions.add(id)) {
        throw BackupValidationException('Duplicate transaction id "$id".');
      }
      final walletId =
          _requireNonEmptyString(map, 'wallet_id', 'transactions[$i]');
      final categoryId =
          _requireNonEmptyString(map, 'category_id', 'transactions[$i]');
      final type = _requireNonEmptyString(map, 'type', 'transactions[$i]');
      _validateEntryType(type, 'Transaction "$id"');

      final amountMinor =
          _requireInt(map, 'amount_minor', 'transactions[$i]');
      final deletedAt =
          _optionalNullableInt(map, 'deleted_at_epoch_ms', 'transactions[$i]');
      if (deletedAt == null && amountMinor <= 0) {
        throw BackupValidationException(
          'Active transaction "$id" must have amount_minor > 0 (got $amountMinor).',
        );
      }
      if (amountMinor < 0) {
        throw BackupValidationException(
          'Transaction "$id" cannot have negative amount_minor ($amountMinor).',
        );
      }

      final rawNote = map['note'];
      if (rawNote != null && rawNote is! String) {
        throw BackupValidationException(
          'Field "note" in transactions[$i] must be a string.',
        );
      }
      final occurredAt =
          _requireInt(map, 'occurred_at_epoch_ms', 'transactions[$i]');
      final updatedAt =
          _requireInt(map, 'updated_at_epoch_ms', 'transactions[$i]');
      if (occurredAt < 0 ||
          updatedAt < 0 ||
          (deletedAt != null && deletedAt < 0)) {
        throw BackupValidationException(
          'Transaction "$id" has negative timestamp.',
        );
      }

      transactions.add(
        BackupTransactionRecord(
          id: id,
          walletId: walletId,
          categoryId: categoryId,
          type: type,
          amountMinor: amountMinor,
          note: (rawNote as String?) ?? '',
          occurredAtEpochMs: occurredAt,
          updatedAtEpochMs: updatedAt,
          deletedAtEpochMs: deletedAt,
        ),
      );
    }

    final envelope = BackupEnvelope(
      format: format,
      schemaVersion: schemaVersion,
      exportedAtUtc: exportedAt.toUtc(),
      checksum: checksum.toLowerCase(),
      categories: List<BackupCategoryRecord>.unmodifiable(categories),
      wallets: List<BackupWalletRecord>.unmodifiable(wallets),
      transactions: List<BackupTransactionRecord>.unmodifiable(transactions),
    );

    validateEnvelope(
      envelope,
      existingWalletIds: existingWalletIds,
      existingCategoryIds: existingCategoryIds,
    );

    return envelope;
  }

  /// Verifies domain invariants, checksum integrity, and referential integrity
  /// of an in-memory [BackupEnvelope] against [existingWalletIds] and
  /// [existingCategoryIds] before any database writes occur.
  static void validateEnvelope(
    BackupEnvelope envelope, {
    Set<String> existingWalletIds = const {},
    Set<String> existingCategoryIds = const {},
  }) {
    if (envelope.format != formatId) {
      throw BackupValidationException(
        'Unsupported backup format "${envelope.format}". Expected "$formatId".',
      );
    }
    if (envelope.schemaVersion != supportedSchemaVersion) {
      throw BackupValidationException(
        'Unsupported schemaVersion "${envelope.schemaVersion}". Expected $supportedSchemaVersion.',
      );
    }
    if (!_hex16Pattern.hasMatch(envelope.checksum)) {
      throw const BackupValidationException(
        'Missing or malformed 64-bit hex "checksum".',
      );
    }

    final seenCategories = <String>{};
    for (final cat in envelope.categories) {
      if (cat.id.trim().isEmpty ||
          cat.name.trim().isEmpty ||
          cat.name.length > 60) {
        throw BackupValidationException(
          'Invalid id or name on category "${cat.id}".',
        );
      }
      if (!seenCategories.add(cat.id)) {
        throw BackupValidationException('Duplicate category id "${cat.id}".');
      }
      _validateEntryType(cat.type, 'Category "${cat.id}"');
      if (cat.monthlyBudgetMinor < 0) {
        throw BackupValidationException(
          'Category "${cat.id}" cannot have negative monthly_budget_minor.',
        );
      }
    }

    final seenWallets = <String>{};
    for (final wallet in envelope.wallets) {
      if (wallet.id.trim().isEmpty ||
          wallet.name.trim().isEmpty ||
          wallet.name.length > 80 ||
          wallet.currency.trim().isEmpty) {
        throw BackupValidationException(
          'Invalid id, name, or currency on wallet "${wallet.id}".',
        );
      }
      if (!seenWallets.add(wallet.id)) {
        throw BackupValidationException('Duplicate wallet id "${wallet.id}".');
      }
    }

    final knownWallets = <String>{...existingWalletIds, ...seenWallets};
    final knownCategories = <String>{...existingCategoryIds, ...seenCategories};
    final seenTransactions = <String>{};

    for (final tx in envelope.transactions) {
      if (tx.id.trim().isEmpty) {
        throw const BackupValidationException(
          'Transaction id cannot be empty.',
        );
      }
      if (!seenTransactions.add(tx.id)) {
        throw BackupValidationException(
          'Duplicate transaction id "${tx.id}".',
        );
      }
      _validateEntryType(tx.type, 'Transaction "${tx.id}"');
      if (tx.deletedAtEpochMs == null && tx.amountMinor <= 0) {
        throw BackupValidationException(
          'Active transaction "${tx.id}" must have amount_minor > 0 (got ${tx.amountMinor}).',
        );
      }
      if (tx.amountMinor < 0) {
        throw BackupValidationException(
          'Transaction "${tx.id}" cannot have negative amount_minor.',
        );
      }
      if (!knownWallets.contains(tx.walletId)) {
        throw BackupValidationException(
          'Transaction "${tx.id}" references unknown wallet_id "${tx.walletId}".',
        );
      }
      if (!knownCategories.contains(tx.categoryId)) {
        throw BackupValidationException(
          'Transaction "${tx.id}" references unknown category_id "${tx.categoryId}".',
        );
      }
    }

    final expectedChecksum = computeChecksum(
      categories: envelope.categories,
      wallets: envelope.wallets,
      transactions: envelope.transactions,
    );
    if (expectedChecksum != envelope.checksum.toLowerCase()) {
      throw const BackupValidationException(
        'Checksum mismatch: backup snapshot appears corrupted or modified.',
      );
    }
  }

  static void _validateEntryType(String type, String context) {
    if (type != 'income' && type != 'expense') {
      throw BackupValidationException(
        '$context has invalid type "$type". Must be "income" or "expense".',
      );
    }
  }

  static List<Object?> _requireList(Map<String, Object?> map, String key) {
    final value = map[key];
    if (value is! List<Object?>) {
      throw BackupValidationException(
        'Missing or invalid array field "$key".',
      );
    }
    return value;
  }

  static Map<String, Object?> _requireMap(Object? raw, String context) {
    if (raw is! Map<String, Object?>) {
      throw BackupValidationException('$context must be a JSON object.');
    }
    return raw;
  }

  static String _requireNonEmptyString(
    Map<String, Object?> map,
    String key,
    String context, {
    int? maxLength,
  }) {
    final value = map[key];
    if (value is! String || value.trim().isEmpty) {
      throw BackupValidationException(
        'Missing or empty string field "$key" in $context.',
      );
    }
    if (maxLength != null && value.length > maxLength) {
      throw BackupValidationException(
        'Field "$key" in $context exceeds maximum length of $maxLength.',
      );
    }
    return value;
  }

  static int _requireInt(
    Map<String, Object?> map,
    String key,
    String context,
  ) {
    final value = map[key];
    if (value is! int) {
      throw BackupValidationException(
        'Missing or non-integer field "$key" in $context.',
      );
    }
    return value;
  }

  static int? _optionalNullableInt(
    Map<String, Object?> map,
    String key,
    String context,
  ) {
    if (!map.containsKey(key) || map[key] == null) {
      return null;
    }
    final value = map[key];
    if (value is! int) {
      throw BackupValidationException(
        'Field "$key" in $context must be an integer or null.',
      );
    }
    return value;
  }

  static bool _requireBool(
    Map<String, Object?> map,
    String key,
    String context,
  ) {
    final value = map[key];
    if (value is! bool) {
      throw BackupValidationException(
        'Missing or non-boolean field "$key" in $context.',
      );
    }
    return value;
  }
}
